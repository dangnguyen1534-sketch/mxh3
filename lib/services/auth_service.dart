
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Theo dõi trạng thái đăng nhập.
  Stream<User?> get userChanges => _auth.userChanges();

  // Lấy tài khoản hiện tại.
  User? get currentUser => _auth.currentUser;

  // Đăng ký tài khoản mới.
  Future<UserCredential> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim();

    // Tạo tài khoản Firebase Authentication.
    final credential = await _auth.createUserWithEmailAndPassword(
      email: cleanEmail,
      password: password,
    );

    final user = credential.user!;

    // Cập nhật tên hiển thị.
    await user.updateDisplayName(cleanName);

    // Tạo hồ sơ người dùng trong Firestore.
    await _db.collection('users').doc(user.uid).set({
      'uid': user.uid,
      'displayName': cleanName,
      'displayNameLower': cleanName.toLowerCase(),
      'email': cleanEmail,
      'bio': '',
      'photoUrl': '',
      'avatarUrl': '',
      'createdAt': FieldValue.serverTimestamp(),
    });

    // Không yêu cầu xác minh email.
    return credential;
  }

  // Đăng nhập.
  Future<UserCredential> login({
    required String email,
    required String password,
  }) async {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  // Gửi email đặt lại mật khẩu.
  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(
      email: email.trim(),
    );
  }

  // Đăng xuất.
  Future<void> logout() async {
    await _auth.signOut();
  }
}
