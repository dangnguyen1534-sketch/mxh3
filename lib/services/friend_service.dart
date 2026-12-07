
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// =========================================================
// MODEL LỜI MỜI KẾT BẠN
// =========================================================

class FriendRequest {
  final String id;
  final String senderUid;
  final String receiverUid;
  final String senderName;
  final String senderPhotoUrl;
  final String status;
  final DateTime? createdAt;

  const FriendRequest({
    required this.id,
    required this.senderUid,
    required this.receiverUid,
    required this.senderName,
    required this.senderPhotoUrl,
    required this.status,
    this.createdAt,
  });

  factory FriendRequest.fromDocument(
      QueryDocumentSnapshot<Map<String, dynamic>> doc,
      ) {
    final data = doc.data();
    final timestamp = data['createdAt'];

    return FriendRequest(
      id: doc.id,
      senderUid: (data['senderUid'] ?? '').toString(),
      receiverUid: (data['receiverUid'] ?? '').toString(),
      senderName:
      (data['senderName'] ?? 'Người dùng ConnectAI').toString(),
      senderPhotoUrl: (data['senderPhotoUrl'] ?? '').toString(),
      status: (data['status'] ?? 'pending').toString(),
      createdAt:
      timestamp is Timestamp ? timestamp.toDate() : null,
    );
  }
}

// =========================================================
// FRIEND SERVICE
// =========================================================

class FriendService {
  FriendService._();

  static final FriendService instance = FriendService._();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get currentUid {
    final uid = _auth.currentUser?.uid;

    if (uid == null) {
      throw Exception('Bạn chưa đăng nhập.');
    }

    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('friend_requests');

  CollectionReference<Map<String, dynamic>> get _friendships =>
      _firestore.collection('friendships');

  // =========================================================
  // TẠO ID
  // =========================================================

  DocumentReference<Map<String, dynamic>> _requestRef(
      String senderUid,
      String receiverUid,
      ) {
    return _requests.doc('${senderUid}_$receiverUid');
  }

  String _friendshipId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return '${ids[0]}_${ids[1]}';
  }

  // =========================================================
  // TÌM KIẾM NGƯỜI DÙNG
  // =========================================================

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  searchUsers(String keyword) async {
    final uid = currentUid;
    final value = keyword.trim().toLowerCase();

    if (value.isEmpty) return [];

    try {
      final result = await _users
          .orderBy('displayNameLower')
          .startAt([value])
          .endAt(['$value\uf8ff'])
          .limit(30)
          .get();

      final foundUsers =
      result.docs.where((doc) => doc.id != uid).toList();

      if (foundUsers.isNotEmpty) {
        return foundUsers;
      }

      // Tìm dự phòng cho tài khoản cũ chưa có displayNameLower.
      final legacyResult = await _users.limit(500).get();

      final matchedUsers =
      <QueryDocumentSnapshot<Map<String, dynamic>>>[];

      for (final doc in legacyResult.docs) {
        if (doc.id == uid) continue;

        final data = doc.data();

        final name = (data['displayName'] ?? '')
            .toString()
            .trim();

        final nameLower = (data['displayNameLower'] ?? name)
            .toString()
            .trim()
            .toLowerCase();

        if (nameLower.contains(value)) {
          matchedUsers.add(doc);

          if (data['displayNameLower'] == null) {
            await doc.reference.update({
              'displayNameLower': nameLower,
            });
          }
        }
      }

      return matchedUsers;
    } catch (e) {
      throw Exception('Không thể tìm kiếm người dùng: $e');
    }
  }

  // =========================================================
  // GỬI LỜI MỜI KẾT BẠN
  // =========================================================

  Future<void> sendRequest(String receiverUid) async {
    final senderUid = currentUid;

    if (senderUid == receiverUid) {
      throw Exception('Bạn không thể kết bạn với chính mình.');
    }

    final friendship = await _friendships
        .doc(_friendshipId(senderUid, receiverUid))
        .get();

    if (friendship.exists) {
      throw Exception('Hai người đã là bạn bè.');
    }

    final request = _requestRef(senderUid, receiverUid);
    final reverseRequest = _requestRef(receiverUid, senderUid);

    final existingRequest = await request.get();

    if (existingRequest.exists &&
        existingRequest.data()?['status'] == 'pending') {
      throw Exception('Bạn đã gửi lời mời kết bạn trước đó.');
    }

    // Nếu người kia đã gửi lời mời cho mình,
    // tự động chấp nhận lời mời đó.
    final incomingRequest = await reverseRequest.get();

    if (incomingRequest.exists &&
        incomingRequest.data()?['status'] == 'pending') {
      await acceptRequest(receiverUid);
      return;
    }

    final userSnapshot = await _users.doc(senderUid).get();
    final userData = userSnapshot.data() ?? {};

    final requestData = <String, dynamic>{
      'senderUid': senderUid,
      'receiverUid': receiverUid,
      'senderName': userData['displayName'] ?? 'Người dùng',
      'senderPhotoUrl':
      userData['photoUrl'] ?? userData['avatarUrl'] ?? '',
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    };

    await request.set(requestData);
  }

  // =========================================================
  // CHẤP NHẬN LỜI MỜI
  // =========================================================

  Future<void> acceptRequest(String senderUid) async {
    final receiverUid = currentUid;

    final request = _requestRef(senderUid, receiverUid);
    final requestSnapshot = await request.get();

    if (!requestSnapshot.exists) {
      throw Exception('Lời mời kết bạn không tồn tại.');
    }

    if (requestSnapshot.data()?['status'] != 'pending') {
      throw Exception('Lời mời này không còn hiệu lực.');
    }

    final friendshipId = _friendshipId(senderUid, receiverUid);
    final friendship = _friendships.doc(friendshipId);

    // Firestore Rules yêu cầu uidA < uidB.
    final sortedIds = [senderUid, receiverUid]..sort();

    final batch = _firestore.batch();

    batch.set(friendship, {
      'uidA': sortedIds[0],
      'uidB': sortedIds[1],
      'requestId': request.id,
      'createdAt': FieldValue.serverTimestamp(),
    });

    batch.update(request, {
      'status': 'accepted',
      'respondedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  // =========================================================
  // TỪ CHỐI LỜI MỜI
  // =========================================================

  Future<void> rejectRequest(String senderUid) async {
    final receiverUid = currentUid;

    final request = _requestRef(senderUid, receiverUid);
    final snapshot = await request.get();

    if (!snapshot.exists) {
      throw Exception('Lời mời kết bạn không tồn tại.');
    }

    if (snapshot.data()?['status'] != 'pending') {
      throw Exception('Lời mời này không còn hiệu lực.');
    }

    await request.update({
      'status': 'rejected',
      'respondedAt': FieldValue.serverTimestamp(),
    });
  }

  // =========================================================
  // THU HỒI LỜI MỜI ĐÃ GỬI
  // =========================================================

  Future<void> cancelRequest(String receiverUid) async {
    final senderUid = currentUid;

    final request = _requestRef(senderUid, receiverUid);
    final snapshot = await request.get();

    if (!snapshot.exists ||
        snapshot.data()?['status'] != 'pending') {
      throw Exception('Lời mời này không còn hiệu lực.');
    }

    await request.update({
      'status': 'cancelled',
      'respondedAt': FieldValue.serverTimestamp(),
    });
  }

  // =========================================================
  // XÓA BẠN
  // =========================================================

  Future<void> unfriend(String friendUid) async {
    final uid = currentUid;

    if (friendUid.isEmpty || friendUid == uid) {
      throw Exception('Người dùng không hợp lệ.');
    }

    final friendshipRef = _friendships.doc(
      _friendshipId(uid, friendUid),
    );

    final friendshipSnapshot = await friendshipRef.get();

    if (!friendshipSnapshot.exists) {
      throw Exception('Hai người không còn là bạn bè.');
    }

    // Chỉ xóa quan hệ bạn bè.
    // Không xóa cuộc trò chuyện và tin nhắn cũ.
    await friendshipRef.delete();
  }

  // =========================================================
  // DANH SÁCH BẠN BÈ - UID A
  // =========================================================

  Stream<QuerySnapshot<Map<String, dynamic>>> streamFriendsAsA() {
    return _friendships
        .where('uidA', isEqualTo: currentUid)
        .snapshots();
  }

  // =========================================================
  // DANH SÁCH BẠN BÈ - UID B
  // =========================================================

  Stream<QuerySnapshot<Map<String, dynamic>>> streamFriendsAsB() {
    return _friendships
        .where('uidB', isEqualTo: currentUid)
        .snapshots();
  }

  // =========================================================
  // LỜI MỜI ĐÃ NHẬN
  // =========================================================

  Stream<List<FriendRequest>> streamIncomingRequests() {
    return _requests
        .where('receiverUid', isEqualTo: currentUid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => FriendRequest.fromDocument(doc))
          .toList();
    });
  }

  // =========================================================
  // LỜI MỜI ĐÃ GỬI
  // =========================================================

  Stream<List<FriendRequest>> streamOutgoingRequests() {
    return _requests
        .where('senderUid', isEqualTo: currentUid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => FriendRequest.fromDocument(doc))
          .toList();
    });
  }

  // =========================================================
  // KIỂM TRA BẠN BÈ
  // =========================================================

  Future<bool> areFriends(String otherUid) async {
    final uid = currentUid;

    final friendship = await _friendships
        .doc(_friendshipId(uid, otherUid))
        .get();

    return friendship.exists;
  }

  // =========================================================
  // THEO DÕI TRẠNG THÁI BẠN BÈ - DÙNG CHO CHAT
  // =========================================================

  Stream<bool> friendshipStatus(String otherUid) {
    final uid = currentUid;

    if (uid == otherUid) {
      return Stream<bool>.value(false);
    }

    return _friendships
        .doc(_friendshipId(uid, otherUid))
        .snapshots()
        .map((snapshot) => snapshot.exists);
  }

  // =========================================================
  // THEO DÕI LỜI MỜI ĐÃ GỬI
  // =========================================================

  Stream<String> outgoingRequestStatus(String otherUid) {
    final uid = currentUid;

    return _requestRef(uid, otherUid)
        .snapshots()
        .map((snapshot) {
      if (!snapshot.exists) return 'none';

      return (snapshot.data()?['status'] ?? 'none').toString();
    });
  }

  // =========================================================
  // THEO DÕI LỜI MỜI ĐÃ NHẬN
  // =========================================================

  Stream<String> incomingRequestStatus(String otherUid) {
    final uid = currentUid;

    return _requestRef(otherUid, uid)
        .snapshots()
        .map((snapshot) {
      if (!snapshot.exists) return 'none';

      return (snapshot.data()?['status'] ?? 'none').toString();
    });
  }
}