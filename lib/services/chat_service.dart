
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'friend_service.dart';

class ChatService {
  ChatService._();

  static final ChatService instance = ChatService._();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // ============================================================
  // THÔNG TIN NGƯỜI DÙNG
  // ============================================================

  String get currentUid {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Bạn cần đăng nhập để sử dụng Chat.');
    }

    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> get _conversations =>
      _firestore.collection('conversations');

  // Tạo ID cuộc trò chuyện cố định theo UID.
  String _conversationId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return '${ids[0]}_${ids[1]}';
  }

  // ============================================================
  // 1. TẠO HOẶC LẤY CUỘC TRÒ CHUYỆN
  // ============================================================

  Future<String> getOrCreateConversation(String otherUid) async {
    final uid = currentUid;

    if (uid == otherUid) {
      throw Exception('Bạn không thể trò chuyện với chính mình.');
    }

    final ids = [uid, otherUid]..sort();
    final conversationId = _conversationId(uid, otherUid);

    final conversationRef = _conversations.doc(conversationId);

    final friendshipRef =
    _firestore.collection('friendships').doc(conversationId);

    return _firestore.runTransaction<String>((transaction) async {
      // Đọc trạng thái kết bạn.
      final friendshipDoc = await transaction.get(friendshipRef);

      if (!friendshipDoc.exists) {
        throw Exception(
          'Bạn chỉ có thể nhắn tin với người đã kết bạn.',
        );
      }

      // Đọc cuộc trò chuyện.
      final conversationDoc =
      await transaction.get(conversationRef);

      if (conversationDoc.exists) {
        final data = conversationDoc.data()!;

        final participants = List<String>.from(
          data['participants'] ?? [],
        );

        if (participants.length != 2 ||
            !participants.contains(uid) ||
            !participants.contains(otherUid)) {
          throw Exception(
            'Dữ liệu cuộc trò chuyện không hợp lệ.',
          );
        }

        return conversationId;
      }

      // Chưa có cuộc trò chuyện thì tạo mới.
      transaction.set(conversationRef, {
        'participants': ids,
        'createdAt': FieldValue.serverTimestamp(),
        'lastMessage': '',
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderUid': uid,
      });

      return conversationId;
    });
  }

  // ============================================================
  // 2. GỬI TIN NHẮN
  // ============================================================

  Future<String> sendMessage({
    required String otherUid,
    required String text,
    ChatMessage? replyTo,
  }) async {
    final uid = currentUid;
    final content = text.trim();

    if (content.isEmpty) {
      throw Exception('Tin nhắn không được để trống.');
    }

    if (content.length > 2000) {
      throw Exception('Tin nhắn không được vượt quá 2000 ký tự.');
    }

    // Lấy hoặc tạo cuộc trò chuyện.
    final conversationId =
    await getOrCreateConversation(otherUid);

    final conversationRef =
    _conversations.doc(conversationId);

    final messagesRef =
    conversationRef.collection('messages');

    final messageRef = messagesRef.doc();

    // Kiểm tra tin nhắn gốc khi trả lời.
    if (replyTo != null) {
      final originalRef = messagesRef.doc(replyTo.id);

      final original = await originalRef.get();

      if (!original.exists) {
        throw Exception(
          'Tin nhắn được trả lời không tồn tại.',
        );
      }
    }

    final messageData = <String, dynamic>{
      'senderUid': uid,
      'text': content,
      'type': 'text',
      'createdAt': FieldValue.serverTimestamp(),
      'likedBy': <String>[],
      'isRecalled': false,
    };

    // Thông tin trả lời tin nhắn.
    if (replyTo != null) {
      messageData.addAll({
        'replyToMessageId': replyTo.id,
        'replyToText': replyTo.isRecalled
            ? 'Tin nhắn đã được thu hồi'
            : replyTo.text,
        'replyToSenderUid': replyTo.senderUid,
      });
    }

    final batch = _firestore.batch();

    // Lưu tin nhắn.
    batch.set(messageRef, messageData);

    // Cập nhật tin nhắn cuối cùng của cuộc trò chuyện.
    batch.update(conversationRef, {
      'lastMessage': content,
      'lastMessageAt': FieldValue.serverTimestamp(),
      'lastSenderUid': uid,
    });

    await batch.commit();

    return messageRef.id;
  }

  // ============================================================
  // 3. DANH SÁCH CUỘC TRÒ CHUYỆN
  // ============================================================

  Stream<List<ChatConversation>> streamConversations() {
    return _conversations
        .where(
      'participants',
      arrayContains: currentUid,
    )
        .snapshots()
        .map((snapshot) {
      final conversations = snapshot.docs
          .map((doc) => ChatConversation.fromDoc(doc))
          .toList();

      // Sắp xếp tại Flutter, không dùng orderBy trên Firestore.
      // Nhờ đó không cần composite index cho truy vấn này.
      conversations.sort((a, b) {
        final aTime =
            a.lastMessageAt?.millisecondsSinceEpoch ?? 0;

        final bTime =
            b.lastMessageAt?.millisecondsSinceEpoch ?? 0;

        return bTime.compareTo(aTime);
      });

      return conversations;
    });
  }

  // ============================================================
  // 4. DANH SÁCH TIN NHẮN TRONG CUỘC TRÒ CHUYỆN
  // ============================================================

  Stream<List<ChatMessage>> streamMessages(
      String conversationId,
      ) {
    return _conversations
        .doc(conversationId)
        .collection('messages')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ChatMessage.fromDoc(doc))
          .toList();
    });
  }

  // ============================================================
  // 5. THÍCH / BỎ THÍCH TIN NHẮN
  // ============================================================

  Future<void> toggleLikeMessage({
    required String conversationId,
    required String messageId,
  }) async {
    final uid = currentUid;

    final messageRef = _conversations
        .doc(conversationId)
        .collection('messages')
        .doc(messageId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(messageRef);

      if (!snapshot.exists) {
        throw Exception('Tin nhắn không tồn tại.');
      }

      final data = snapshot.data()!;

      if (data['isRecalled'] == true) {
        throw Exception(
          'Không thể thích tin nhắn đã thu hồi.',
        );
      }

      final likedBy = List<String>.from(
        data['likedBy'] ?? [],
      );

      if (likedBy.contains(uid)) {
        transaction.update(messageRef, {
          'likedBy': FieldValue.arrayRemove([uid]),
        });
      } else {
        transaction.update(messageRef, {
          'likedBy': FieldValue.arrayUnion([uid]),
        });
      }
    });
  }

  // ============================================================
  // 6. THU HỒI TIN NHẮN
  // ============================================================

  Future<void> recallMessage({
    required String conversationId,
    required String messageId,
  }) async {
    final uid = currentUid;

    final messageRef = _conversations
        .doc(conversationId)
        .collection('messages')
        .doc(messageId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(messageRef);

      if (!snapshot.exists) {
        throw Exception('Tin nhắn không tồn tại.');
      }

      final data = snapshot.data()!;

      if (data['senderUid'] != uid) {
        throw Exception(
          'Bạn chỉ có thể thu hồi tin nhắn của mình.',
        );
      }

      if (data['isRecalled'] == true) {
        throw Exception('Tin nhắn này đã được thu hồi.');
      }

      transaction.update(messageRef, {
        'text': 'Tin nhắn đã được thu hồi',
        'isRecalled': true,
        'recalledAt': FieldValue.serverTimestamp(),
        'recalledBy': uid,
      });
    });
  }

  // ============================================================
  // 7. LẤY THÔNG TIN CUỘC TRÒ CHUYỆN
  // ============================================================

  Future<ChatConversation?> getConversation(
      String conversationId,
      ) async {
    final doc = await _conversations.doc(conversationId).get();

    if (!doc.exists) {
      return null;
    }

    return ChatConversation.fromDoc(doc);
  }

  // Lấy UID người còn lại trong cuộc trò chuyện.
  String getOtherUid(ChatConversation conversation) {
    final uid = currentUid;

    if (!conversation.participants.contains(uid)) {
      throw Exception(
        'Bạn không thuộc cuộc trò chuyện này.',
      );
    }

    return conversation.participants.firstWhere(
          (participant) => participant != uid,
    );
  }

  // ============================================================
  // 8. KIỂM TRA TÌNH TRẠNG KẾT BẠN
  // ============================================================

  Future<bool> areFriends(String otherUid) async {
    return FriendService.instance.areFriends(otherUid);
  }

  // ============================================================
  // 9. KIỂM TRA CUỘC TRÒ CHUYỆN CÓ TỒN TẠI KHÔNG
  // ============================================================

  Future<bool> conversationExists(String otherUid) async {
    final id = _conversationId(currentUid, otherUid);

    final doc = await _conversations.doc(id).get();

    return doc.exists;
  }
}

// ================================================================
// MODEL CUỘC TRÒ CHUYỆN
// ================================================================

class ChatConversation {
  final String id;
  final List<String> participants;
  final String lastMessage;
  final String lastSenderUid;
  final Timestamp? lastMessageAt;
  final Timestamp? createdAt;

  const ChatConversation({
    required this.id,
    required this.participants,
    required this.lastMessage,
    required this.lastSenderUid,
    this.lastMessageAt,
    this.createdAt,
  });

  factory ChatConversation.fromDoc(
      DocumentSnapshot<Map<String, dynamic>> doc,
      ) {
    final data = doc.data() ?? {};

    return ChatConversation(
      id: doc.id,
      participants: List<String>.from(
        data['participants'] ?? [],
      ),
      lastMessage: data['lastMessage'] ?? '',
      lastSenderUid: data['lastSenderUid'] ?? '',
      lastMessageAt: data['lastMessageAt'] as Timestamp?,
      createdAt: data['createdAt'] as Timestamp?,
    );
  }
}

// ================================================================
// MODEL TIN NHẮN
// ================================================================

class ChatMessage {
  final String id;
  final String senderUid;
  final String text;
  final String type;
  final Timestamp? createdAt;

  final String? replyToMessageId;
  final String? replyToText;
  final String? replyToSenderUid;

  final List<String> likedBy;

  final bool isRecalled;
  final Timestamp? recalledAt;
  final String? recalledBy;

  const ChatMessage({
    required this.id,
    required this.senderUid,
    required this.text,
    required this.type,
    this.createdAt,
    this.replyToMessageId,
    this.replyToText,
    this.replyToSenderUid,
    this.likedBy = const [],
    this.isRecalled = false,
    this.recalledAt,
    this.recalledBy,
  });

  bool get isReply =>
      replyToMessageId != null &&
          replyToMessageId!.isNotEmpty;

  factory ChatMessage.fromDoc(
      QueryDocumentSnapshot<Map<String, dynamic>> doc,
      ) {
    final data = doc.data();

    return ChatMessage(
      id: doc.id,
      senderUid: data['senderUid'] ?? '',
      text: data['text'] ?? '',
      type: data['type'] ?? 'text',
      createdAt: data['createdAt'] as Timestamp?,
      replyToMessageId: data['replyToMessageId'] as String?,
      replyToText: data['replyToText'] as String?,
      replyToSenderUid: data['replyToSenderUid'] as String?,
      likedBy: List<String>.from(data['likedBy'] ?? []),
      isRecalled: data['isRecalled'] == true,
      recalledAt: data['recalledAt'] as Timestamp?,
      recalledBy: data['recalledBy'] as String?,
    );
  }
}
