
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/connectai_theme.dart';
import 'notification_screen.dart';

class HomeScreen extends StatefulWidget {
  final String? userIdFilter;
  final bool embedded;
  final bool showHeader;
  final bool showWelcome;
  final bool showComposer;
  final String feedTitle;

  const HomeScreen({
    super.key,
    this.userIdFilter,
    this.embedded = false,
    this.showHeader = true,
    this.showWelcome = true,
    this.showComposer = true,
    this.feedTitle = 'Bài viết mới nhất',
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color primaryColor = Color(0xFF6558F5);
  static const int previewLength = 100;

  final TextEditingController _postController =
  TextEditingController();

  final Set<String> _expandedPosts = {};

  User? get _user => FirebaseAuth.instance.currentUser;

  bool _isPosting = false;

  @override
  void dispose() {
    _postController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // LẤY THÔNG TIN NGƯỜI DÙNG
  Future<Map<String, dynamic>> _getCurrentUserData(
      User user,
      ) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    final data = snapshot.data() ?? {};

    return {
      'uid': user.uid,
      'displayName': data['displayName'] ??
          user.displayName ??
          'Người dùng ConnectAI',
      'photoUrl': data['photoUrl'] ?? user.photoURL,
    };
  }

  // ĐĂNG BÀI VIẾT
  Future<void> _createPost() async {
    final user = _user;
    final content = _postController.text.trim();

    if (user == null) {
      _showMessage('Vui lòng đăng nhập lại.');
      return;
    }

    if (content.isEmpty) {
      _showMessage('Bạn chưa nhập nội dung bài viết.');
      return;
    }

    if (content.length > 2000) {
      _showMessage('Bài viết không được vượt quá 2000 ký tự.');
      return;
    }

    if (_isPosting) return;

    setState(() => _isPosting = true);

    try {
      final userData = await _getCurrentUserData(user);

      await FirebaseFirestore.instance.collection('posts').add({
        ...userData,
        'content': content,
        'createdAt': FieldValue.serverTimestamp(),
        'likes': <String>[],
        'isSharedPost': false,
        'isSharedComment': false,
      });

      if (!mounted) return;

      _postController.clear();
      _showMessage('Đăng bài thành công!');
    } catch (e, stackTrace) {
      debugPrint('CREATE POST ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);
      _showMessage('Không thể đăng bài. Lỗi: $e');
    } finally {
      if (mounted) {
        setState(() => _isPosting = false);
      }
    }
  }

  // THÍCH / BỎ THÍCH BÀI VIẾT, BÌNH LUẬN HOẶC CÂU TRẢ LỜI
  Future<void> _toggleDocumentLike(
      DocumentReference<Map<String, dynamic>> reference,
      ) async {
    final user = _user;

    if (user == null) {
      _showMessage('Vui lòng đăng nhập lại.');
      return;
    }

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(reference);

        if (!snapshot.exists) return;

        final data = snapshot.data() ?? {};
        final rawLikes = data['likes'];
        final likes = rawLikes is List
            ? List<String>.from(rawLikes.whereType<String>())
            : <String>[];

        if (likes.contains(user.uid)) {
          transaction.update(reference, {
            'likes': FieldValue.arrayRemove([user.uid]),
          });
        } else {
          transaction.update(reference, {
            'likes': FieldValue.arrayUnion([user.uid]),
          });
        }
      });
    } catch (e) {
      debugPrint('TOGGLE LIKE ERROR: $e');
      _showMessage('Không thể cập nhật lượt thích.');
    }
  }

  Future<void> _togglePostLike(
      String postId,
      ) async {
    await _toggleDocumentLike(
      FirebaseFirestore.instance.collection('posts').doc(postId),
    );
  }

  // XÓA BÀI VIẾT
  Future<void> _deletePost(String postId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Xóa bài viết?'),
          content: const Text(
            'Bạn có chắc chắn muốn xóa bài viết này không?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Xóa bài viết',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) return;

    try {
      await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .delete();

      _showMessage('Đã xóa bài viết.');
    } catch (e) {
      debugPrint('DELETE POST ERROR: $e');
      _showMessage('Không thể xóa bài viết.');
    }
  }

  // CHIA SẺ BÀI VIẾT RA ỨNG DỤNG BÊN NGOÀI
  Future<void> _sharePostExternally(
      Map<String, dynamic> data,
      ) async {
    final shared = data['sharedPost'];
    final original = shared is Map
        ? Map<String, dynamic>.from(shared)
        : data;

    final author = original['displayName'] ?? 'Người dùng';
    final content = original['content'] ?? '';

    try {
      await SharePlus.instance.share(
        ShareParams(
          text: 'Bài viết của $author trên ConnectAI:\n\n$content',
          subject: 'Chia sẻ bài viết ConnectAI',
        ),
      );
    } catch (e) {
      debugPrint('SHARE POST ERROR: $e');
      _showMessage('Không thể chia sẻ bài viết.');
    }
  }

  // CHIA SẺ BÀI VIẾT LÊN CONNECTAI
  Future<void> _sharePostInternally(
      Map<String, dynamic> data,
      ) async {
    final user = _user;

    if (user == null) {
      _showMessage('Vui lòng đăng nhập lại.');
      return;
    }

    try {
      final currentUserData = await _getCurrentUserData(user);

      final shared = data['sharedPost'];
      final original = shared is Map
          ? Map<String, dynamic>.from(shared)
          : data;

      await FirebaseFirestore.instance.collection('posts').add({
        ...currentUserData,
        'content': '',
        'createdAt': FieldValue.serverTimestamp(),
        'likes': <String>[],
        'isSharedPost': true,
        'isSharedComment': false,
        'sharedPost': {
          'postId': original['postId'] ?? '',
          'uid': original['uid'] ?? data['uid'] ?? '',
          'displayName':
          original['displayName'] ?? 'Người dùng',
          'photoUrl': original['photoUrl'],
          'content': original['content'] ?? '',
        },
      });

      _showMessage('Đã chia sẻ bài viết lên ConnectAI!');
    } catch (e) {
      debugPrint('INTERNAL SHARE POST ERROR: $e');
      _showMessage('Không thể chia sẻ bài viết.');
    }
  }

  // CHỌN CÁCH CHIA SẺ BÀI VIẾT
  void _showPostShareOptions(
      Map<String, dynamic> data,
      ) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.share_outlined,
                    color: primaryColor,
                  ),
                  title: const Text('Chia sẻ bên ngoài'),
                  subtitle: const Text(
                    'Zalo, Messenger và ứng dụng khác',
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _sharePostExternally(data);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.repeat_rounded,
                    color: primaryColor,
                  ),
                  title: const Text('Chia sẻ lên ConnectAI'),
                  subtitle: const Text(
                    'Đăng lại bài viết lên bảng tin',
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _sharePostInternally(data);
                  },
                ),
                const SizedBox(height: 5),
                Text(
                  'Chia sẻ nội dung văn bản của bài viết.',
                  style: Theme.of(sheetContext)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // MỞ BÌNH LUẬN
  void _showComments({
    required String postId,
    required String postOwnerUid,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CommentSheet(
        postId: postId,
        postOwnerUid: postOwnerUid,
        user: _user,
      ),
    );
  }

  // ĐỊNH DẠNG THỜI GIAN
  String _formatTime(dynamic timestamp) {
    if (timestamp is! Timestamp) {
      return 'Vừa đăng';
    }

    final date = timestamp.toDate();
    final difference = DateTime.now().difference(date);

    if (difference.inSeconds < 60) return 'Vừa xong';

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes} phút trước';
    }

    if (difference.inHours < 24) {
      return '${difference.inHours} giờ trước';
    }

    if (difference.inDays < 7) {
      return '${difference.inDays} ngày trước';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  // AVATAR
  Widget _avatar(String? photoUrl, {double size = 44}) {
    final hasPhoto =
        photoUrl != null && photoUrl.trim().isNotEmpty;

    return CircleAvatar(
      radius: size / 2,
      backgroundColor: primaryColor.withValues(alpha: 0.12),
      backgroundImage: hasPhoto ? NetworkImage(photoUrl) : null,
      child: hasPhoto
          ? null
          : Icon(
        Icons.person_rounded,
        color: primaryColor,
        size: size * 0.58,
      ),
    );
  }

  // HEADER
  Widget _buildHeader() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 12, 8),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.hub_rounded,
              color: primaryColor,
              size: 25,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ConnectAI',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: primaryColor,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                Text(
                  'Kết nối không giới hạn',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: isDark
                ? 'Chuyển sang Light Mode'
                : 'Chuyển sang Dark Mode',
            onPressed: ConnectAIThemeController.toggle,
            icon: Icon(
              isDark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
              color: colors.onSurface,
            ),
          ),
          IconButton(
            tooltip: 'Thông báo',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NotificationScreen(),
                ),
              );
            },
            icon: Icon(
              Icons.notifications_none_rounded,
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  // TIÊU ĐỀ BẢNG TIN
  Widget _buildWelcome() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bảng tin',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Khám phá và chia sẻ những điều thú vị hôm nay.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurface.withValues(alpha: 0.62),
            ),
          ),
        ],
      ),
    );
  }

  // KHUNG ĐĂNG BÀI
  Widget _buildComposer() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final user = _user;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.outline.withValues(alpha: 0.10),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatar(user?.photoURL, size: 46),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.displayName ??
                          user?.email ??
                          'Người dùng ConnectAI',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Chia sẻ suy nghĩ của bạn',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _postController,
            minLines: 3,
            maxLines: 6,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Bạn đang nghĩ gì?',
              counterText: '',
              filled: true,
              fillColor: colors.surfaceContainerHighest,
              contentPadding: const EdgeInsets.all(15),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.text_fields_rounded,
                color: primaryColor,
                size: 21,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Chỉ hỗ trợ bài đăng văn bản',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _isPosting ? null : _createPost,
                icon: _isPosting
                    ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.send_rounded, size: 17),
                label: Text(_isPosting ? 'Đang đăng' : 'Đăng bài'),
                style: FilledButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // TIÊU ĐỀ DANH SÁCH BÀI VIẾT
  Widget _buildSectionTitle() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 21,
            decoration: BoxDecoration(
              color: primaryColor,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(width: 9),
          Text(
            widget.feedTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          Icon(
            Icons.auto_awesome_rounded,
            size: 18,
            color: colors.onSurface.withValues(alpha: 0.45),
          ),
        ],
      ),
    );
  }

  // NỘI DUNG BÀI VIẾT CÓ XEM THÊM / THU GỌN
  Widget _buildExpandableContent(
      String content,
      String postId,
      ) {
    final theme = Theme.of(context);
    final isExpanded = _expandedPosts.contains(postId);
    final shouldCollapse = content.length > previewLength;

    final displayedContent = !shouldCollapse || isExpanded
        ? content
        : '${content.substring(0, previewLength).trimRight()}...';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          displayedContent,
          style: theme.textTheme.bodyLarge?.copyWith(
            height: 1.55,
            fontSize: 15,
          ),
        ),
        if (shouldCollapse)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: InkWell(
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedPosts.remove(postId);
                  } else {
                    _expandedPosts.add(postId);
                  }
                });
              },
              child: Text(
                isExpanded ? 'Thu gọn' : 'Xem thêm',
                style: const TextStyle(
                  color: primaryColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // KHUNG BÀI VIẾT ĐƯỢC CHIA SẺ
  Widget _buildSharedPost(Map<String, dynamic> sharedPost) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final name = sharedPost['displayName'] is String
        ? sharedPost['displayName'] as String
        : 'Người dùng';

    final photoUrl = sharedPost['photoUrl'] is String
        ? sharedPost['photoUrl'] as String
        : null;

    final content = sharedPost['content'] is String
        ? sharedPost['content'] as String
        : '';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 13),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        border: Border.all(
          color: colors.outline.withValues(alpha: 0.22),
        ),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatar(photoUrl, size: 33),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Icon(
                Icons.repeat_rounded,
                size: 17,
                color: primaryColor,
              ),
            ],
          ),
          const SizedBox(height: 11),
          SelectableText(
            content,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }

  // KHUNG BÌNH LUẬN ĐƯỢC CHIA SẺ
  Widget _buildSharedComment(Map<String, dynamic> sharedComment) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 13),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bình luận của ${sharedComment['displayName'] ?? 'Người dùng'}',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            sharedComment['content']?.toString() ?? '',
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }

  // THẺ BÀI VIẾT
  Widget _buildPost(
      QueryDocumentSnapshot<Map<String, dynamic>> document,
      ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final data = document.data();

    final uid = data['uid'] is String
        ? data['uid'] as String
        : '';

    final name = data['displayName'] is String
        ? data['displayName'] as String
        : 'Người dùng';

    final photoUrl = data['photoUrl'] is String
        ? data['photoUrl'] as String
        : null;

    final content = data['content'] is String
        ? data['content'] as String
        : '';

    final rawLikes = data['likes'];
    final likes = rawLikes is List ? rawLikes : <dynamic>[];

    final user = _user;
    final isLiked = user != null && likes.contains(user.uid);
    final isOwner = user != null && uid == user.uid;

    final isSharedPost = data['isSharedPost'] == true;
    final isSharedComment = data['isSharedComment'] == true;

    final sharedPostRaw = data['sharedPost'];
    final sharedCommentRaw = data['sharedComment'];

    final sharedPost = sharedPostRaw is Map
        ? Map<String, dynamic>.from(sharedPostRaw)
        : null;

    final sharedComment = sharedCommentRaw is Map
        ? Map<String, dynamic>.from(sharedCommentRaw)
        : null;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 13),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: colors.outline.withValues(alpha: 0.10),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatar(photoUrl, size: 45),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.public_rounded,
                          size: 12,
                          color: colors.onSurface.withValues(alpha: 0.48),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatTime(data['createdAt']),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurface.withValues(alpha: 0.52),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Tùy chọn bài viết',
                onSelected: (value) {
                  if (value == 'delete' && isOwner) {
                    _deletePost(document.id);
                  } else if (value == 'share') {
                    _showPostShareOptions(data);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'share',
                    child: Row(
                      children: [
                        Icon(Icons.share_outlined),
                        SizedBox(width: 9),
                        Text('Chia sẻ bài viết'),
                      ],
                    ),
                  ),
                  if (isOwner)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.red,
                          ),
                          SizedBox(width: 9),
                          Text('Xóa bài viết'),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),

          if (content.isNotEmpty) ...[
            const SizedBox(height: 15),
            _buildExpandableContent(content, document.id),
          ],

          if (isSharedPost && sharedPost != null)
            _buildSharedPost(sharedPost),

          if (isSharedComment && sharedComment != null)
            _buildSharedComment(sharedComment),

          const SizedBox(height: 16),

          Row(
            children: [
              Icon(
                Icons.favorite_rounded,
                size: 15,
                color: Colors.red.withValues(alpha: 0.8),
              ),
              const SizedBox(width: 5),
              Text(
                '${likes.length} lượt thích',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const Spacer(),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('posts')
                    .doc(document.id)
                    .collection('comments')
                    .snapshots(),
                builder: (context, snapshot) {
                  final count = snapshot.data?.docs.length ?? 0;

                  return Text(
                    '$count bình luận',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurface.withValues(alpha: 0.6),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 12),
          Divider(
            height: 1,
            color: colors.outline.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 5),

          Row(
            children: [
              Expanded(
                child: _PostAction(
                  icon: isLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: 'Thích',
                  color: isLiked
                      ? Colors.red
                      : colors.onSurface.withValues(alpha: 0.65),
                  onTap: () => _togglePostLike(document.id),
                ),
              ),
              Expanded(
                child: _PostAction(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Bình luận',
                  color: colors.onSurface.withValues(alpha: 0.65),
                  onTap: () => _showComments(
                    postId: document.id,
                    postOwnerUid: uid,
                  ),
                ),
              ),
              Expanded(
                child: _PostAction(
                  icon: Icons.share_outlined,
                  label: 'Chia sẻ',
                  color: colors.onSurface.withValues(alpha: 0.65),
                  onTap: () => _showPostShareOptions(data),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // BẢNG TIN TRỐNG
  Widget _buildEmptyFeed() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 28,
        vertical: 35,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 86,
            height: 86,
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(28),
            ),
            child: const Icon(
              Icons.forum_outlined,
              size: 42,
              color: primaryColor,
            ),
          ),
          const SizedBox(height: 19),
          Text(
            'Chưa có bài viết nào',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Bảng tin đang chờ bài viết đầu tiên. '
                'Hãy chia sẻ suy nghĩ của bạn với cộng đồng ConnectAI!',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurface.withValues(alpha: 0.58),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // LỖI TẢI BẢNG TIN
  Widget _buildFeedError(Object error) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(25),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 45,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 12),
          Text(
            'Không thể tải bảng tin',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error.toString(),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.redAccent,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Hãy kiểm tra kết nối Internet và Firestore Rules.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // DANH SÁCH BÀI VIẾT DÙNG CHUNG CHO HOME VÀ PROFILE
  Widget _buildPostsStream() {
    Query<Map<String, dynamic>> query =
    FirebaseFirestore.instance.collection('posts');

    if (widget.userIdFilter == null) {
      query = query.orderBy('createdAt', descending: true);
    } else {
      // Lọc theo uid. Sắp xếp ở client để tránh composite index.
      query = query.where('uid', isEqualTo: widget.userIdFilter);
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: query.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('POST STREAM ERROR: ${snapshot.error}');
          return _buildFeedError(snapshot.error!);
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(35),
            child: Center(
              child: CircularProgressIndicator(color: primaryColor),
            ),
          );
        }

        final posts = snapshot.data?.docs.toList() ??
            <QueryDocumentSnapshot<Map<String, dynamic>>>[];

        if (widget.userIdFilter != null) {
          posts.sort((a, b) {
            final aValue = a.data()['createdAt'];
            final bValue = b.data()['createdAt'];
            final aDate = aValue is Timestamp
                ? aValue.toDate()
                : DateTime.fromMillisecondsSinceEpoch(0);
            final bDate = bValue is Timestamp
                ? bValue.toDate()
                : DateTime.fromMillisecondsSinceEpoch(0);
            return bDate.compareTo(aDate);
          });
        }

        if (posts.isEmpty) return _buildEmptyFeed();
        return Column(children: posts.map(_buildPost).toList());
      },
    );
  }

  // GIAO DIỆN HOME / BẢNG BÀI VIẾT NHÚNG TRONG PROFILE
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final user = _user;

    if (user == null) {
      return const Center(
        child: Text('Vui lòng đăng nhập để sử dụng ConnectAI.'),
      );
    }

    final children = <Widget>[
      if (widget.showHeader) _buildHeader(),
      if (widget.showWelcome) _buildWelcome(),
      if (widget.showComposer) _buildComposer(),
      _buildSectionTitle(),
      _buildPostsStream(),
    ];

    if (widget.embedded) {
      return ListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 20),
        children: children,
      );
    }

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: ListView(
          key: const PageStorageKey<String>('connectai-home-feed'),
          padding: const EdgeInsets.only(bottom: 24),
          children: children,
        ),
      ),
    );
  }
}

// NÚT THÍCH / BÌNH LUẬN / CHIA SẺ
class _PostAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PostAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// MÀN HÌNH BÌNH LUẬN
class _CommentSheet extends StatefulWidget {
  final String postId;
  final String postOwnerUid;
  final User? user;

  const _CommentSheet({
    required this.postId,
    required this.postOwnerUid,
    required this.user,
  });

  @override
  State<_CommentSheet> createState() => _CommentSheetState();
}

class _CommentSheetState extends State<_CommentSheet> {
  static const Color primaryColor = Color(0xFF6558F5);

  final TextEditingController _controller =
  TextEditingController();

  bool _sending = false;

  CollectionReference<Map<String, dynamic>> get _commentsRef =>
      FirebaseFirestore.instance
          .collection('posts')
          .doc(widget.postId)
          .collection('comments');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // GỬI BÌNH LUẬN
  Future<void> _sendComment() async {
    final content = _controller.text.trim();
    final user = widget.user;

    if (user == null) {
      _showMessage('Vui lòng đăng nhập lại.');
      return;
    }

    if (content.isEmpty) {
      _showMessage('Bạn chưa nhập bình luận.');
      return;
    }

    if (content.length > 1000) {
      _showMessage('Bình luận không được vượt quá 1000 ký tự.');
      return;
    }

    if (_sending) return;

    setState(() => _sending = true);

    try {
      final userData = await _getUserData(user);

      await _commentsRef.add({
        ...userData,
        'content': content,
        'createdAt': FieldValue.serverTimestamp(),
        'likes': <String>[],
      });

      if (mounted) _controller.clear();
    } catch (e) {
      debugPrint('COMMENT ERROR: $e');
      _showMessage('Không thể gửi bình luận.');
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  Future<Map<String, dynamic>> _getUserData(User user) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    final data = snapshot.data() ?? {};

    return {
      'uid': user.uid,
      'displayName': data['displayName'] ??
          user.displayName ??
          'Người dùng',
      'photoUrl': data['photoUrl'] ?? user.photoURL,
    };
  }

  // CHIA SẺ BÌNH LUẬN RA NGOÀI
  Future<void> _shareCommentExternally(
      Map<String, dynamic> data,
      ) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: 'Bình luận của ${data['displayName'] ?? 'Người dùng'} '
              'trên ConnectAI:\n\n${data['content'] ?? ''}',
          subject: 'Chia sẻ bình luận ConnectAI',
        ),
      );
    } catch (e) {
      debugPrint('SHARE COMMENT ERROR: $e');
      _showMessage('Không thể chia sẻ bình luận.');
    }
  }

  // CHIA SẺ BÌNH LUẬN LÊN CONNECTAI
  Future<void> _shareCommentInternally(
      Map<String, dynamic> data,
      ) async {
    final user = widget.user;

    if (user == null) {
      _showMessage('Vui lòng đăng nhập lại.');
      return;
    }

    try {
      final currentUserData = await _getUserData(user);

      await FirebaseFirestore.instance.collection('posts').add({
        ...currentUserData,
        'content': '',
        'createdAt': FieldValue.serverTimestamp(),
        'likes': <String>[],
        'isSharedPost': false,
        'isSharedComment': true,
        'sharedComment': {
          'uid': data['uid'] ?? '',
          'displayName': data['displayName'] ?? 'Người dùng',
          'content': data['content'] ?? '',
          'postId': widget.postId,
        },
      });

      _showMessage('Đã chia sẻ bình luận lên ConnectAI!');
    } catch (e) {
      debugPrint('INTERNAL SHARE COMMENT ERROR: $e');
      _showMessage('Không thể chia sẻ bình luận.');
    }
  }

  // CHỌN CÁCH CHIA SẺ BÌNH LUẬN
  void _showCommentShareOptions(
      Map<String, dynamic> data,
      ) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.share_outlined,
                    color: primaryColor,
                  ),
                  title: const Text('Chia sẻ bên ngoài'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _shareCommentExternally(data);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.repeat_rounded,
                    color: primaryColor,
                  ),
                  title: const Text('Chia sẻ lên ConnectAI'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _shareCommentInternally(data);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // GIAO DIỆN BÌNH LUẬN
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.76,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(24),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 13),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(17),
                child: Row(
                  children: [
                    const Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: primaryColor,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Bình luận',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: colors.outline.withValues(alpha: 0.15),
              ),
              Expanded(
                child: StreamBuilder<
                    QuerySnapshot<Map<String, dynamic>>>(
                  stream: _commentsRef
                      .orderBy('createdAt', descending: false)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            'Không thể tải bình luận: ${snapshot.error}',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }

                    if (!snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: primaryColor,
                        ),
                      );
                    }

                    final comments = snapshot.data!.docs;

                    if (comments.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(25),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.forum_outlined,
                                size: 43,
                                color: colors.onSurface
                                    .withValues(alpha: 0.35),
                              ),
                              const SizedBox(height: 10),
                              const Text('Chưa có bình luận nào.'),
                              const SizedBox(height: 4),
                              Text(
                                'Hãy là người đầu tiên bình luận!',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurface
                                      .withValues(alpha: 0.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.all(15),
                      itemCount: comments.length,
                      itemBuilder: (context, index) {
                        final document = comments[index];

                        return _CommentItem(
                          key: ValueKey(document.id),
                          postId: widget.postId,
                          commentId: document.id,
                          data: document.data(),
                          user: widget.user,
                          onShare: _showCommentShareOptions,
                          onShowMessage: _showMessage,
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 8, 13, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        minLines: 1,
                        maxLines: 3,
                        maxLength: 1000,
                        textCapitalization:
                        TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'Viết bình luận...',
                          counterText: '',
                          filled: true,
                          fillColor: colors.surfaceContainerHighest,
                          contentPadding:
                          const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(25),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) {
                          if (!_sending) _sendComment();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _sending ? null : _sendComment,
                      style: IconButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                      ),
                      icon: _sending
                          ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// MỘT BÌNH LUẬN VÀ CÁC CÂU TRẢ LỜI
class _CommentItem extends StatefulWidget {
  final String postId;
  final String commentId;
  final Map<String, dynamic> data;
  final User? user;
  final ValueChanged<Map<String, dynamic>> onShare;
  final ValueChanged<String> onShowMessage;

  const _CommentItem({
    super.key,
    required this.postId,
    required this.commentId,
    required this.data,
    required this.user,
    required this.onShare,
    required this.onShowMessage,
  });

  @override
  State<_CommentItem> createState() => _CommentItemState();
}

class _CommentItemState extends State<_CommentItem> {
  static const Color primaryColor = Color(0xFF6558F5);

  final TextEditingController _replyController =
  TextEditingController();

  bool _showReplies = false;
  bool _replying = false;
  bool _sendingReply = false;

  DocumentReference<Map<String, dynamic>> get _commentRef =>
      FirebaseFirestore.instance
          .collection('posts')
          .doc(widget.postId)
          .collection('comments')
          .doc(widget.commentId);

  CollectionReference<Map<String, dynamic>> get _repliesRef =>
      _commentRef.collection('replies');

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  // THÍCH / BỎ THÍCH BÌNH LUẬN HOẶC CÂU TRẢ LỜI
  Future<void> _toggleLike(
      DocumentReference<Map<String, dynamic>> reference,
      ) async {
    final user = widget.user;

    if (user == null) {
      widget.onShowMessage('Vui lòng đăng nhập lại.');
      return;
    }

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(reference);

        if (!snapshot.exists) return;

        final data = snapshot.data() ?? {};
        final rawLikes = data['likes'];
        final likes = rawLikes is List
            ? List<String>.from(rawLikes.whereType<String>())
            : <String>[];

        if (likes.contains(user.uid)) {
          transaction.update(reference, {
            'likes': FieldValue.arrayRemove([user.uid]),
          });
        } else {
          transaction.update(reference, {
            'likes': FieldValue.arrayUnion([user.uid]),
          });
        }
      });
    } catch (e) {
      debugPrint('COMMENT LIKE ERROR: $e');
      widget.onShowMessage('Không thể cập nhật lượt thích.');
    }
  }

  Future<Map<String, dynamic>> _getUserData(User user) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    final data = snapshot.data() ?? {};

    return {
      'uid': user.uid,
      'displayName': data['displayName'] ??
          user.displayName ??
          'Người dùng',
      'photoUrl': data['photoUrl'] ?? user.photoURL,
    };
  }

  // GỬI CÂU TRẢ LỜI
  Future<void> _sendReply() async {
    final user = widget.user;
    final content = _replyController.text.trim();

    if (user == null) {
      widget.onShowMessage('Vui lòng đăng nhập lại.');
      return;
    }

    if (content.isEmpty) {
      widget.onShowMessage('Bạn chưa nhập câu trả lời.');
      return;
    }

    if (content.length > 1000) {
      widget.onShowMessage(
        'Câu trả lời không được vượt quá 1000 ký tự.',
      );
      return;
    }

    if (_sendingReply) return;

    setState(() => _sendingReply = true);

    try {
      final userData = await _getUserData(user);

      await _repliesRef.add({
        ...userData,
        'content': content,
        'createdAt': FieldValue.serverTimestamp(),
        'likes': <String>[],
      });

      if (mounted) {
        _replyController.clear();
        setState(() {
          _showReplies = true;
          _replying = false;
        });
      }
    } catch (e) {
      debugPrint('SEND REPLY ERROR: $e');
      widget.onShowMessage('Không thể gửi câu trả lời.');
    } finally {
      if (mounted) {
        setState(() => _sendingReply = false);
      }
    }
  }

  Widget _buildAvatar(String? url, {double size = 36}) {
    final hasPhoto = url != null && url.trim().isNotEmpty;

    return CircleAvatar(
      radius: size / 2,
      backgroundColor: primaryColor.withValues(alpha: 0.12),
      backgroundImage: hasPhoto ? NetworkImage(url) : null,
      child: hasPhoto
          ? null
          : Icon(
        Icons.person_rounded,
        color: primaryColor,
        size: size * 0.58,
      ),
    );
  }

  // HIỂN THỊ CÂU TRẢ LỜI
  Widget _buildReply(
      QueryDocumentSnapshot<Map<String, dynamic>> document,
      ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final data = document.data();

    final name = data['displayName'] is String
        ? data['displayName'] as String
        : 'Người dùng';

    final content = data['content'] is String
        ? data['content'] as String
        : '';

    final photoUrl = data['photoUrl'] is String
        ? data['photoUrl'] as String
        : null;

    final rawLikes = data['likes'];
    final likes = rawLikes is List ? rawLikes : <dynamic>[];
    final isLiked =
        widget.user != null && likes.contains(widget.user!.uid);

    return Padding(
      padding: const EdgeInsets.only(top: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAvatar(photoUrl, size: 29),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colors.outline.withValues(alpha: 0.12),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    content,
                    style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 13,
                    children: [
                      InkWell(
                        onTap: () => _toggleLike(
                          _repliesRef.doc(document.id),
                        ),
                        child: Text(
                          isLiked ? 'Đã thích' : 'Thích',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isLiked
                                ? Colors.red
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Text(
                        '${likes.length} lượt thích',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          widget.onShare({
                            ...data,
                            'content': content,
                          });
                        },
                        child: Text(
                          'Chia sẻ',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // GIAO DIỆN MỘT BÌNH LUẬN
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final name = widget.data['displayName'] is String
        ? widget.data['displayName'] as String
        : 'Người dùng';

    final content = widget.data['content'] is String
        ? widget.data['content'] as String
        : '';

    final photoUrl = widget.data['photoUrl'] is String
        ? widget.data['photoUrl'] as String
        : null;

    final rawLikes = widget.data['likes'];
    final likes = rawLikes is List ? rawLikes : <dynamic>[];

    final isLiked =
        widget.user != null && likes.contains(widget.user!.uid);

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _repliesRef
          .orderBy('createdAt', descending: false)
          .snapshots(),
      builder: (context, replySnapshot) {
        final replies = replySnapshot.data?.docs ?? [];
        final replyCount = replies.length;

        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAvatar(photoUrl, size: 38),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            content,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 14,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        InkWell(
                          onTap: () => _toggleLike(_commentRef),
                          child: Text(
                            isLiked ? 'Đã thích' : 'Thích',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isLiked
                                  ? Colors.red
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(
                          '${likes.length} lượt thích',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            setState(() {
                              _replying = !_replying;
                            });
                          },
                          child: const Text(
                            'Trả lời',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: primaryColor,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => widget.onShare(widget.data),
                          child: Text(
                            'Chia sẻ',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),

                    // NÚT XEM / THU GỌN CÂU TRẢ LỜI
                    if (replyCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 9),
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              _showReplies = !_showReplies;
                            });
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _showReplies
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 19,
                                color: primaryColor,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                _showReplies
                                    ? 'Thu gọn câu trả lời'
                                    : 'Xem $replyCount câu trả lời',
                                style: const TextStyle(
                                  color: primaryColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // DANH SÁCH CÂU TRẢ LỜI
                    if (_showReplies)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 3),
                        child: Column(
                          children: replies
                              .map(_buildReply)
                              .toList(),
                        ),
                      ),

                    // KHUNG NHẬP CÂU TRẢ LỜI
                    if (_replying)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _replyController,
                                minLines: 1,
                                maxLines: 3,
                                maxLength: 1000,
                                decoration: InputDecoration(
                                  hintText: 'Viết câu trả lời...',
                                  counterText: '',
                                  isDense: true,
                                  filled: true,
                                  fillColor:
                                  colors.surfaceContainerHighest,
                                  contentPadding:
                                  const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 11,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton.filled(
                              onPressed: _sendingReply
                                  ? null
                                  : _sendReply,
                              style: IconButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.white,
                              ),
                              icon: _sendingReply
                                  ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                                  : const Icon(
                                Icons.send_rounded,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
