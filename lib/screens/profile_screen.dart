
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import 'home_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const Color primaryColor = Color(0xFF6558F5);

  bool _isUploadingAvatar = false;
  bool _isUploadingCover = false;
  bool _isSavingName = false;
  bool _isSavingBio = false;

  final ImagePicker _picker = ImagePicker();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // =====================================================
  // ĐĂNG XUẤT
  // =====================================================

  Future<void> _confirmLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.logout_rounded,
          size: 36,
          color: primaryColor,
        ),
        title: const Text(
          'Xác nhận đăng xuất',
          textAlign: TextAlign.center,
        ),
        content: const Text(
          'Bạn có chắc chắn muốn đăng xuất khỏi ConnectAI không?',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: primaryColor,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (shouldLogout != true || !mounted) return;

    try {
      await AuthService().logout();
    } catch (e) {
      debugPrint('Lỗi đăng xuất: $e');
      _showMessage('Không thể đăng xuất. Hãy thử lại.');
    }
  }

  // =====================================================
  // ĐỔI ẢNH ĐẠI DIỆN
  // =====================================================

  Future<void> _changeAvatar(String uid) async {
    if (_isUploadingAvatar) return;

    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1000,
        maxHeight: 1000,
      );

      if (image == null || !mounted) return;

      setState(() => _isUploadingAvatar = true);

      final storageRef = FirebaseStorage.instance
          .ref()
          .child('avatars')
          .child(uid)
          .child('profile.jpg');

      await storageRef.putFile(
        File(image.path),
        SettableMetadata(contentType: 'image/jpeg'),
      );

      final imageUrl = await storageRef.getDownloadURL();

      await _firestore.collection('users').doc(uid).set({
        'photoUrl': imageUrl,
      }, SetOptions(merge: true));

      final authUser = AuthService().currentUser;

      if (authUser != null && authUser.uid == uid) {
        await authUser.updatePhotoURL(imageUrl);
      }

      if (!mounted) return;

      _showMessage('Đổi ảnh đại diện thành công!');
    } catch (e, stackTrace) {
      debugPrint('Lỗi đổi avatar: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        _showMessage('Không thể đổi ảnh đại diện. Hãy thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingAvatar = false);
      }
    }
  }

  // =====================================================
  // ĐỔI ẢNH BÌA
  // =====================================================

  Future<void> _changeCover(String uid) async {
    if (_isUploadingCover) return;

    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1800,
        maxHeight: 1000,
      );

      if (image == null || !mounted) return;

      setState(() => _isUploadingCover = true);

      final storageRef = FirebaseStorage.instance
          .ref()
          .child('covers')
          .child(uid)
          .child('cover.jpg');

      await storageRef.putFile(
        File(image.path),
        SettableMetadata(contentType: 'image/jpeg'),
      );

      final imageUrl = await storageRef.getDownloadURL();

      await _firestore.collection('users').doc(uid).set({
        'coverPhotoUrl': imageUrl,
      }, SetOptions(merge: true));

      if (!mounted) return;

      _showMessage('Đổi ảnh bìa thành công!');
    } catch (e, stackTrace) {
      debugPrint('Lỗi đổi ảnh bìa: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        _showMessage('Không thể đổi ảnh bìa. Hãy thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingCover = false);
      }
    }
  }

  // =====================================================
  // CẬP NHẬT TÊN TRONG TẤT CẢ BÀI VIẾT CŨ
  // =====================================================

  Future<void> _updateOldPosts({
    required String uid,
    required String newName,
  }) async {
    final postsSnapshot = await _firestore
        .collection('posts')
        .where('uid', isEqualTo: uid)
        .get();

    const int batchLimit = 450;

    for (int i = 0; i < postsSnapshot.docs.length; i += batchLimit) {
      final batch = _firestore.batch();

      final end = (i + batchLimit < postsSnapshot.docs.length)
          ? i + batchLimit
          : postsSnapshot.docs.length;

      for (int j = i; j < end; j++) {
        batch.update(postsSnapshot.docs[j].reference, {
          'displayName': newName,
        });
      }

      await batch.commit();
    }
  }

  // =====================================================
  // ĐỔI TÊN HIỂN THỊ
  // =====================================================

  Future<void> _changeName({
    required String uid,
    required String currentName,
  }) async {
    if (_isSavingName || !mounted) return;

    final newName = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return _EditNameDialog(initialName: currentName);
      },
    );

    if (!mounted || newName == null) return;

    final trimmedName = newName.trim();

    if (trimmedName.isEmpty) {
      _showMessage('Tên không được để trống.');
      return;
    }

    if (trimmedName.length > 40) {
      _showMessage('Tên không được vượt quá 40 ký tự.');
      return;
    }

    if (trimmedName == currentName.trim()) return;

    setState(() => _isSavingName = true);

    try {
      await _firestore.collection('users').doc(uid).set({
        'displayName': trimmedName,
      }, SetOptions(merge: true));

      await _updateOldPosts(
        uid: uid,
        newName: trimmedName,
      );

      final authUser = AuthService().currentUser;

      if (authUser != null && authUser.uid == uid) {
        await authUser.updateDisplayName(trimmedName);
      }

      if (!mounted) return;

      _showMessage('Đổi tên thành công! Tên đã được cập nhật trên bài viết.');
    } on FirebaseException catch (e) {
      debugPrint(
        'Lỗi Firebase khi đổi tên: ${e.code} - ${e.message}',
      );

      if (mounted) {
        _showMessage('Không thể cập nhật tên: ${e.code}');
      }
    } catch (e, stackTrace) {
      debugPrint('Lỗi đổi tên: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        _showMessage('Không thể đổi tên. Hãy thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingName = false);
      }
    }
  }

  // =====================================================
  // CHỈNH SỬA GIỚI THIỆU
  // =====================================================

  Future<void> _changeBio({
    required String uid,
    required String currentBio,
  }) async {
    if (_isSavingBio || !mounted) return;

    final newBio = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return _EditBioDialog(initialBio: currentBio);
      },
    );

    if (!mounted || newBio == null) return;

    final trimmedBio = newBio.trim();

    if (trimmedBio.length > 200) {
      _showMessage('Giới thiệu không được vượt quá 200 ký tự.');
      return;
    }

    if (trimmedBio == currentBio.trim()) return;

    setState(() => _isSavingBio = true);

    try {
      await _firestore.collection('users').doc(uid).set({
        'bio': trimmedBio,
      }, SetOptions(merge: true));

      if (!mounted) return;

      _showMessage('Cập nhật giới thiệu thành công!');
    } on FirebaseException catch (e) {
      debugPrint(
        'Lỗi Firebase khi cập nhật giới thiệu: ${e.code} - ${e.message}',
      );

      if (mounted) {
        _showMessage('Không thể lưu giới thiệu: ${e.code}');
      }
    } catch (e, stackTrace) {
      debugPrint('Lỗi cập nhật giới thiệu: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        _showMessage('Không thể cập nhật giới thiệu. Hãy thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingBio = false);
      }
    }
  }

  // =====================================================
  // CHỈNH SỬA THÔNG TIN CÁ NHÂN
  // =====================================================

  Future<void> _editProfileField({
    required String uid,
    required String field,
    required String label,
    required String currentValue,
    int maxLength = 100,
  }) async {
    if (!mounted) return;

    // Controller được quản lý bên trong StatefulWidget của hộp thoại.
    // Nhờ đó nó chỉ dispose khi route/dialog thực sự bị tháo khỏi widget tree.
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => _EditProfileFieldDialog(
        field: field,
        label: label,
        initialValue: currentValue,
        maxLength: maxLength,
      ),
    );

    if (result == null || !mounted) return;
    if (result.length > maxLength) {
      _showMessage('$label không được vượt quá $maxLength ký tự.');
      return;
    }
    if (result == currentValue) return;

    try {
      await _firestore.collection('users').doc(uid).set(
        {field: result},
        SetOptions(merge: true),
      );
      if (mounted) _showMessage('Đã cập nhật $label.');
    } catch (e, stackTrace) {
      debugPrint('UPDATE PROFILE FIELD ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) _showMessage('Không thể cập nhật $label.');
    }
  }

  Widget _buildPersonalInfo(String uid, Map<String, dynamic> data) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final fields = <Map<String, dynamic>>[
      {'field': 'location', 'label': 'Thành phố hiện tại', 'icon': Icons.location_on_outlined},
      {'field': 'hometown', 'label': 'Quê quán', 'icon': Icons.home_outlined},
      {'field': 'work', 'label': 'Công việc', 'icon': Icons.work_outline_rounded},
      {'field': 'education', 'label': 'Học vấn', 'icon': Icons.school_outlined},
      {'field': 'birthday', 'label': 'Ngày sinh', 'icon': Icons.cake_outlined},
      {'field': 'gender', 'label': 'Giới tính', 'icon': Icons.person_outline_rounded},
      {'field': 'relationshipStatus', 'label': 'Tình trạng quan hệ', 'icon': Icons.favorite_border_rounded},
      {'field': 'website', 'label': 'Trang web', 'icon': Icons.language_rounded},
    ];

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        // Loại bỏ đường kẻ mặc định của ExpansionTile.
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: false,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.menu_rounded,
              color: primaryColor,
            ),
          ),
          title: Text(
            'Thông tin cá nhân',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(
            'Nhấn để xem hoặc chỉnh sửa thông tin',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          children: [
            const Divider(height: 1),
            const SizedBox(height: 6),
            ...fields.map((item) {
              final field = item['field'] as String;
              final label = item['label'] as String;
              final value = (data[field] ?? '').toString();

              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Icon(
                  item['icon'] as IconData,
                  color: primaryColor,
                ),
                title: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                subtitle: Text(
                  value.isEmpty ? 'Chưa cập nhật' : value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                ),
                onTap: () => _editProfileField(
                  uid: uid,
                  field: field,
                  label: label,
                  currentValue: value,
                  maxLength: field == 'website' ? 200 : 100,
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // BUILD PROFILE
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final user = AuthService().currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ConnectAI • Hồ sơ'),
        actions: [
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: _confirmLogout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _firestore
            .collection('users')
            .doc(user.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Không thể tải hồ sơ. Hãy kiểm tra Firestore.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final data = snapshot.data?.data() ?? <String, dynamic>{};

          final name = (data['displayName'] ??
              user.displayName ??
              'Người dùng')
              .toString();

          final email = user.email ?? '';

          final bio = (data['bio'] ?? '').toString();

          final photoUrl =
          (data['photoUrl'] ?? user.photoURL ?? '').toString();

          final coverPhotoUrl =
          (data['coverPhotoUrl'] ?? '').toString();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              // =================================================
              // ẢNH BÌA VÀ ẢNH ĐẠI DIỆN
              // =================================================

              SizedBox(
                height: 245,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // ẢNH BÌA
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 180,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (coverPhotoUrl.isNotEmpty)
                              Image.network(
                                coverPhotoUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return _defaultCover();
                                },
                              )
                            else
                              _defaultCover(),

                            // Lớp phủ nhẹ để ảnh bìa đẹp hơn
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.25),
                                  ],
                                ),
                              ),
                            ),

                            Positioned(
                              right: 12,
                              bottom: 12,
                              child: Material(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _isUploadingCover
                                      ? null
                                      : () => _changeCover(user.uid),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_isUploadingCover)
                                          const SizedBox(
                                            width: 17,
                                            height: 17,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        else
                                          const Icon(
                                            Icons.camera_alt_rounded,
                                            size: 18,
                                            color: Colors.white,
                                          ),
                                        const SizedBox(width: 7),
                                        const Text(
                                          'Đổi ảnh bìa',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // ẢNH ĐẠI DIỆN ĐÈ LÊN ẢNH BÌA
                    Positioned(
                      left: 18,
                      bottom: 0,
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: theme.scaffoldBackgroundColor,
                              shape: BoxShape.circle,
                            ),
                            child: CircleAvatar(
                              radius: 57,
                              backgroundColor:
                              primaryColor.withValues(alpha: 0.12),
                              backgroundImage: photoUrl.isNotEmpty
                                  ? NetworkImage(photoUrl)
                                  : null,
                              child: photoUrl.isEmpty
                                  ? Text(
                                name.trim().isNotEmpty
                                    ? name.trim()[0].toUpperCase()
                                    : 'U',
                                style: const TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.bold,
                                  color: primaryColor,
                                ),
                              )
                                  : null,
                            ),
                          ),
                          Material(
                            color: primaryColor,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _isUploadingAvatar
                                  ? null
                                  : () => _changeAvatar(user.uid),
                              child: Padding(
                                padding: const EdgeInsets.all(9),
                                child: _isUploadingAvatar
                                    ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                                    : const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 18,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // =================================================
              // TÊN HIỂN THỊ
              // =================================================

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Đổi tên',
                    onPressed: _isSavingName
                        ? null
                        : () => _changeName(
                      uid: user.uid,
                      currentName: name,
                    ),
                    icon: _isSavingName
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: primaryColor,
                      ),
                    )
                        : const Icon(
                      Icons.edit_rounded,
                      size: 20,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 4),

              Text(
                email,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurface.withValues(alpha: 0.6),
                ),
              ),

              const SizedBox(height: 24),

              // =================================================
              // GIỚI THIỆU BẢN THÂN
              // =================================================

              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _isSavingBio
                      ? null
                      : () => _changeBio(
                    uid: user.uid,
                    currentBio: bio,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Giới thiệu bản thân',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (_isSavingBio)
                              const SizedBox(
                                width: 19,
                                height: 19,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: primaryColor,
                                ),
                              )
                            else
                              const Icon(
                                Icons.edit_rounded,
                                size: 19,
                                color: primaryColor,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          bio.isEmpty
                              ? 'Thêm một chút thông tin về bản thân...'
                              : bio,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: bio.isEmpty
                                ? colors.onSurface.withValues(alpha: 0.55)
                                : colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Nhấn vào đây để chỉnh sửa',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: primaryColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // THÔNG TIN CÁ NHÂN
              _buildPersonalInfo(user.uid, data),

              const SizedBox(height: 18),

              // SỐ LƯỢNG BÀI VIẾT CỦA TÔI
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _firestore.collection('posts')
                    .where('uid', isEqualTo: user.uid).snapshots(),
                builder: (context, postSnapshot) {
                  final count = postSnapshot.data?.docs.length ?? 0;
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0x1F6558F5),
                        child: Icon(Icons.article_outlined, color: primaryColor),
                      ),
                      title: const Text('Bài viết của tôi', style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('$count bài viết'),
                    ),
                  );
                },
              ),

              // BẢNG BÀI VIẾT DÙNG CHUNG VỚI HOME
              HomeScreen(
                userIdFilter: user.uid,
                embedded: true,
                showHeader: false,
                showWelcome: false,
                showComposer: true,
                feedTitle: 'Bài viết của tôi',
              ),

              const SizedBox(height: 16),

              // =================================================
              // TRẠNG THÁI XÁC MINH EMAIL
              // =================================================

              Card(
                child: ListTile(
                  leading: Icon(
                    user.emailVerified
                        ? Icons.verified_user_rounded
                        : Icons.warning_amber_rounded,
                    color: user.emailVerified ? Colors.green : Colors.orange,
                  ),
                  title: Text(
                    user.emailVerified
                        ? 'Tài khoản đã xác minh'
                        : 'Email chưa xác minh',
                  ),
                  subtitle: Text(
                    user.emailVerified
                        ? 'Email được xác minh bởi Firebase'
                        : 'Vui lòng xác minh địa chỉ email của bạn',
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // =================================================
              // ĐĂNG XUẤT
              // =================================================

              OutlinedButton.icon(
                onPressed: _confirmLogout,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Đăng xuất'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: const BorderSide(color: Colors.red),
                ),
              ),

              const SizedBox(height: 16),
            ],
          );
        },
      ),
    );
  }

  // =====================================================
  // ẢNH BÌA MẶC ĐỊNH
  // =====================================================

  Widget _defaultCover() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF8E83FF),
            Color(0xFF6558F5),
            Color(0xFF4035B8),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -25,
            top: -55,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            left: 35,
            bottom: -75,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          const Center(
            child: Icon(
              Icons.auto_awesome_rounded,
              size: 42,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}

// =======================================================
// HỘP THOẠI ĐỔI TÊN
// =======================================================

class _EditNameDialog extends StatefulWidget {
  final String initialName;

  const _EditNameDialog({
    required this.initialName,
  });

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  static const Color primaryColor = Color(0xFF6558F5);

  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(
      text: widget.initialName,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tên không được để trống.'),
        ),
      );
      return;
    }

    if (name.length > 40) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tên không được vượt quá 40 ký tự.'),
        ),
      );
      return;
    }

    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Đổi tên hiển thị'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Tên mới',
          hintText: 'Nhập tên của bạn',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.person_outline_rounded),
        ),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: primaryColor,
          ),
          onPressed: _save,
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

// =======================================================
// HỘP THOẠI CHỈNH SỬA GIỚI THIỆU
// =======================================================

class _EditBioDialog extends StatefulWidget {
  final String initialBio;

  const _EditBioDialog({
    required this.initialBio,
  });

  @override
  State<_EditBioDialog> createState() => _EditBioDialogState();
}

class _EditBioDialogState extends State<_EditBioDialog> {
  static const Color primaryColor = Color(0xFF6558F5);

  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(
      text: widget.initialBio,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final bio = _controller.text.trim();

    if (bio.length > 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Giới thiệu không được vượt quá 200 ký tự.'),
        ),
      );
      return;
    }

    Navigator.of(context).pop(bio);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Giới thiệu bản thân'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 200,
        maxLines: 5,
        minLines: 3,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Hãy viết một chút về bản thân bạn...',
          border: OutlineInputBorder(),
          alignLabelWithHint: true,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: primaryColor,
          ),
          onPressed: _save,
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

// =======================================================
// HỘP THOẠI CHỈNH SỬA THÔNG TIN CÁ NHÂN
// =======================================================

class _EditProfileFieldDialog extends StatefulWidget {
  final String field;
  final String label;
  final String initialValue;
  final int maxLength;

  const _EditProfileFieldDialog({
    required this.field,
    required this.label,
    required this.initialValue,
    required this.maxLength,
  });

  @override
  State<_EditProfileFieldDialog> createState() =>
      _EditProfileFieldDialogState();
}

class _EditProfileFieldDialogState extends State<_EditProfileFieldDialog> {
  static const Color primaryColor = Color(0xFF6558F5);
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Chỉnh sửa ${widget.label}'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        maxLines: widget.field == 'bio' ? 4 : 2,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: 'Nhập ${widget.label}',
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: primaryColor),
          onPressed: _save,
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

