
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AIChatHistoryService {
  AIChatHistoryService._();

  static final AIChatHistoryService instance =
  AIChatHistoryService._();

  final FirebaseFirestore _firestore =
      FirebaseFirestore.instance;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get _uid {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Bạn cần đăng nhập để sử dụng Chat AI.');
    }

    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> get _chats =>
      _firestore.collection('ai_chats');

  DocumentReference<Map<String, dynamic>> _chatRef(
      String chatId,
      ) {
    return _chats.doc(chatId);
  }

  CollectionReference<Map<String, dynamic>> _messagesRef(
      String chatId,
      ) {
    return _chatRef(chatId).collection('messages');
  }

  // Tạo cuộc trò chuyện mới.
  Future<String> createChat() async {
    final doc = _chats.doc();

    await doc.set({
      'uid': _uid,
      'title': 'Cuộc trò chuyện mới',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return doc.id;
  }

  // Lưu tin nhắn.
  Future<void> addMessage({
    required String chatId,
    required String role,
    required String content,
  }) async {
    if (role != 'user' && role != 'assistant') {
      throw Exception('Vai trò tin nhắn không hợp lệ.');
    }

    await _chatRef(chatId).collection('messages').add({
      'role': role,
      'content': content,
      'createdAt': FieldValue.serverTimestamp(),
    });

    final chat = await _chatRef(chatId).get();

    if (!chat.exists || chat.data()?['uid'] != _uid) {
      throw Exception('Không tìm thấy cuộc trò chuyện.');
    }

    final data = chat.data() ?? {};

    final updateData = <String, dynamic>{
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (role == 'user' &&
        data['title'] == 'Cuộc trò chuyện mới') {
      updateData['title'] = content.length > 40
          ? '${content.substring(0, 40)}...'
          : content;
    }

    await _chatRef(chatId).update(updateData);
  }

  // Lấy tin nhắn theo thời gian thực.
  Stream<QuerySnapshot<Map<String, dynamic>>> streamMessages(
      String chatId,
      ) {
    return _messagesRef(chatId)
        .orderBy('createdAt')
        .snapshots();
  }

  // Lấy danh sách cuộc trò chuyện.
  Stream<QuerySnapshot<Map<String, dynamic>>> streamChats() {
    return _chats
        .where('uid', isEqualTo: _uid)
        .snapshots();
  }

  // Kiểm tra quyền sở hữu cuộc trò chuyện.
  Future<bool> ownsChat(String chatId) async {
    final doc = await _chatRef(chatId).get();

    return doc.exists && doc.data()?['uid'] == _uid;
  }

  // Xóa cuộc trò chuyện và toàn bộ tin nhắn.
  Future<void> deleteChat(String chatId) async {
    if (!await ownsChat(chatId)) {
      throw Exception('Bạn không có quyền xóa cuộc trò chuyện này.');
    }

    final messages = await _messagesRef(chatId).get();

    final batch = _firestore.batch();

    for (final message in messages.docs) {
      batch.delete(message.reference);
    }

    batch.delete(_chatRef(chatId));

    await batch.commit();
  }
}
