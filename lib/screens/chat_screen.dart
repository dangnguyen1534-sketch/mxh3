
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/chat_service.dart';
import '../services/friend_service.dart';
import 'conversation_screen.dart';
import 'friends_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with SingleTickerProviderStateMixin {
  static const Color primaryColor = Color(0xFF6558F5);

  late final TabController _tabController;

  final TextEditingController _searchController =
  TextEditingController();

  String _searchKeyword = '';

  final FriendService _friendService = FriendService.instance;
  final ChatService _chatService = ChatService.instance;

  // Lưu Future tải danh bạ để không tải lại khi nhập từng ký tự.
  final Map<String, Future<List<_Contact>>> _contactFutures = {};

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 2, vsync: this);

    _searchController.addListener(() {
      if (!mounted) return;

      setState(() {
        _searchKeyword =
            _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _openFriendManagement() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const FriendsScreen(),
      ),
    );
  }

  Future<void> _openConversation({
    required String uid,
    required String name,
    String? photoUrl,
  }) async {
    try {
      if (uid == FirebaseAuth.instance.currentUser?.uid) {
        return;
      }

      final conversationId =
      await _chatService.getOrCreateConversation(uid);

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ConversationScreen(
            conversationId: conversationId,
            otherUid: uid,
            displayName: name,
            photoUrl: photoUrl,
          ),
        ),
      );
    } catch (e) {
      debugPrint('OPEN CONVERSATION ERROR: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể mở cuộc trò chuyện: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmUnfriend(_Contact contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Xác nhận xóa bạn',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'Bạn có chắc chắn muốn xóa ${contact.name} '
                'khỏi danh sách bạn bè không?',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: const Text('Xóa bạn'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await _friendService.unfriend(contact.uid);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã xóa ${contact.name} khỏi danh sách bạn bè.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      debugPrint('UNFRIEND ERROR: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể xóa bạn: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 20,
        title: const Text(
          'CHAT',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 23,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Quản lý bạn bè',
            onPressed: _openFriendManagement,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: primaryColor,
          unselectedLabelColor:
          theme.colorScheme.onSurface.withValues(alpha: 0.55),
          indicatorColor: primaryColor,
          indicatorWeight: 3,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
          tabs: const [
            Tab(
              icon: Icon(Icons.chat_bubble_outline_rounded),
              text: 'Tin nhắn',
            ),
            Tab(
              icon: Icon(Icons.people_alt_outlined),
              text: 'Danh bạ',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildConversationList(),
          _buildContactList(),
        ],
      ),
    );
  }

  // ==================================================
  // DANH SÁCH CUỘC TRÒ CHUYỆN
  // ==================================================

  Widget _buildConversationList() {
    return StreamBuilder<List<ChatConversation>>(
      stream: _chatService.streamConversations(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('CHAT LIST ERROR: ${snapshot.error}');

          return _buildError(
            'Không thể tải danh sách tin nhắn.\n\n'
                'Chi tiết lỗi:\n${snapshot.error}',
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(
              color: primaryColor,
            ),
          );
        }

        final conversations = snapshot.data ?? [];

        if (conversations.isEmpty) {
          return _buildEmpty(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'Chưa có cuộc trò chuyện',
            description:
            'Hãy chọn một người bạn trong danh bạ để bắt đầu trò chuyện.',
            actionText: 'Mở danh bạ',
            onAction: () => _tabController.animateTo(1),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          itemCount: conversations.length,
          separatorBuilder: (context, index) =>
          const SizedBox(height: 4),
          itemBuilder: (context, index) {
            final conversation = conversations[index];

            final otherUid =
            _chatService.getOtherUid(conversation);

            return FutureBuilder<
                DocumentSnapshot<Map<String, dynamic>>>(
              future: FirebaseFirestore.instance
                  .collection('users')
                  .doc(otherUid)
                  .get(),
              builder: (context, userSnapshot) {
                if (userSnapshot.hasError) {
                  return ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: const Text('Không thể tải người dùng'),
                  );
                }

                if (userSnapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const SizedBox(
                    height: 65,
                    child: Center(
                      child: LinearProgressIndicator(
                        color: primaryColor,
                      ),
                    ),
                  );
                }

                final userData = userSnapshot.data?.data();

                if (userData == null) {
                  return const ListTile(
                    leading: CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text('Người dùng không tồn tại'),
                  );
                }

                final name = (userData['displayName'] ??
                    'Người dùng ConnectAI')
                    .toString();

                final photoUrl = userData['photoUrl'] as String?;

                return _ConversationTile(
                  name: name,
                  photoUrl: photoUrl,
                  lastMessage: conversation.lastMessage,
                  lastMessageAt: conversation.lastMessageAt?.toDate(),
                  isMine: conversation.lastSenderUid ==
                      FirebaseAuth.instance.currentUser?.uid,
                  onTap: () {
                    _openConversation(
                      uid: otherUid,
                      name: name,
                      photoUrl: photoUrl,
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  // ==================================================
  // DANH BẠ VÀ THANH TÌM KIẾM
  // ==================================================

  Widget _buildContactList() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Tìm tên hoặc username bạn bè...',
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: primaryColor,
              ),
              suffixIcon: _searchKeyword.isNotEmpty
                  ? IconButton(
                tooltip: 'Xóa tìm kiếm',
                onPressed: _searchController.clear,
                icon: const Icon(Icons.close_rounded),
              )
                  : null,
              filled: true,
              fillColor: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.45),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: primaryColor.withValues(alpha: 0.12),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: primaryColor,
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 14,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Bạn bè của bạn',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _openFriendManagement,
                icon: const Icon(
                  Icons.person_add_alt_1_rounded,
                  size: 18,
                ),
                label: const Text('Thêm bạn'),
                style: TextButton.styleFrom(
                  foregroundColor: primaryColor,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _buildFriendStreams(),
        ),
      ],
    );
  }

  // ==================================================
  // LẤY DANH SÁCH UID BẠN BÈ
  // ==================================================

  Widget _buildFriendStreams() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _friendService.streamFriendsAsA(),
      builder: (context, snapshotA) {
        if (snapshotA.hasError) {
          return _buildError(
            'Không thể tải danh bạ.\n${snapshotA.error}',
          );
        }

        if (!snapshotA.hasData) {
          return const Center(
            child: CircularProgressIndicator(
              color: primaryColor,
            ),
          );
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _friendService.streamFriendsAsB(),
          builder: (context, snapshotB) {
            if (snapshotB.hasError) {
              return _buildError(
                'Không thể tải danh bạ.\n${snapshotB.error}',
              );
            }

            if (!snapshotB.hasData) {
              return const Center(
                child: CircularProgressIndicator(
                  color: primaryColor,
                ),
              );
            }

            final currentUid = _friendService.currentUid;
            final friendIds = <String>{};

            for (final doc in snapshotA.data!.docs) {
              final uid = doc.data()['uidB'] as String?;

              if (uid != null && uid != currentUid) {
                friendIds.add(uid);
              }
            }

            for (final doc in snapshotB.data!.docs) {
              final uid = doc.data()['uidA'] as String?;

              if (uid != null && uid != currentUid) {
                friendIds.add(uid);
              }
            }

            if (friendIds.isEmpty) {
              return _buildEmpty(
                icon: Icons.people_outline_rounded,
                title: 'Danh bạ đang trống',
                description:
                'Kết bạn với mọi người để bắt đầu trò chuyện.',
                actionText: 'Tìm bạn bè',
                onAction: _openFriendManagement,
              );
            }

            final ids = friendIds.toList()..sort();
            final future = _getContactsFuture(ids);

            return FutureBuilder<List<_Contact>>(
              future: future,
              builder: (context, contactsSnapshot) {
                if (contactsSnapshot.hasError) {
                  return _buildError(
                    'Không thể tải thông tin bạn bè.\n'
                        '${contactsSnapshot.error}',
                  );
                }

                if (!contactsSnapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: primaryColor,
                    ),
                  );
                }

                final allContacts = contactsSnapshot.data!;

                // Tìm theo tên hiển thị hoặc username.
                final contacts = allContacts.where((contact) {
                  if (_searchKeyword.isEmpty) return true;

                  return contact.name
                      .toLowerCase()
                      .contains(_searchKeyword) ||
                      contact.username
                          .toLowerCase()
                          .contains(_searchKeyword);
                }).toList();

                contacts.sort(
                      (a, b) => a.name
                      .toLowerCase()
                      .compareTo(b.name.toLowerCase()),
                );

                if (contacts.isEmpty) {
                  return _buildEmpty(
                    icon: Icons.search_off_rounded,
                    title: 'Không tìm thấy bạn bè',
                    description:
                    'Không có người bạn nào khớp với '
                        '"${_searchController.text.trim()}".',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    20,
                  ),
                  itemCount: contacts.length,
                  separatorBuilder: (context, index) =>
                  const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final contact = contacts[index];

                    return _ContactTile(
                      name: contact.name,
                      username: contact.username,
                      photoUrl: contact.photoUrl,
                      onTap: () {
                        _openConversation(
                          uid: contact.uid,
                          name: contact.name,
                          photoUrl: contact.photoUrl,
                        );
                      },
                      onUnfriend: () {
                        _confirmUnfriend(contact);
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  // ==================================================
  // CACHE THÔNG TIN BẠN BÈ
  // ==================================================

  Future<List<_Contact>> _getContactsFuture(
      List<String> friendIds,
      ) {
    final key = friendIds.join('|');

    return _contactFutures.putIfAbsent(
      key,
          () => _loadContacts(friendIds),
    );
  }

  Future<List<_Contact>> _loadContacts(
      List<String> friendIds,
      ) async {
    final results = await Future.wait(
      friendIds.map((uid) async {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();

        if (!doc.exists) return null;

        final data = doc.data() ?? {};

        return _Contact(
          uid: uid,
          name: (data['displayName'] ??
              'Người dùng ConnectAI')
              .toString(),
          username: (data['username'] ??
              data['userName'] ??
              '')
              .toString(),
          photoUrl: data['photoUrl'] as String?,
        );
      }),
    );

    return results.whereType<_Contact>().toList();
  }

  // ==================================================
  // TRẠNG THÁI TRỐNG
  // ==================================================

  Widget _buildEmpty({
    required IconData icon,
    required String title,
    required String description,
    String? actionText,
    VoidCallback? onAction,
  }) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: primaryColor,
                size: 42,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface
                    .withValues(alpha: 0.60),
              ),
            ),
            if (actionText != null && onAction != null) ...[
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                ),
                child: Text(actionText),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ==================================================
  // TRẠNG THÁI LỖI
  // ==================================================

  Widget _buildError(String message) {
    final theme = Theme.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.red,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => setState(() {}),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử tải lại'),
              style: FilledButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================================================
// MODEL BẠN BÈ
// ==================================================

class _Contact {
  final String uid;
  final String name;
  final String username;
  final String? photoUrl;

  const _Contact({
    required this.uid,
    required this.name,
    required this.username,
    this.photoUrl,
  });
}

// ==================================================
// WIDGET CUỘC TRÒ CHUYỆN
// ==================================================

class _ConversationTile extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final String lastMessage;
  final DateTime? lastMessageAt;
  final bool isMine;
  final VoidCallback onTap;

  const _ConversationTile({
    required this.name,
    required this.photoUrl,
    required this.lastMessage,
    required this.lastMessageAt,
    required this.isMine,
    required this.onTap,
  });

  String _formatTime(DateTime? date) {
    if (date == null) return '';

    final now = DateTime.now();

    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return '${date.hour.toString().padLeft(2, '0')}:'
          '${date.minute.toString().padLeft(2, '0')}';
    }

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final preview = lastMessage.isEmpty
        ? 'Bắt đầu cuộc trò chuyện'
        : '${isMine ? 'Bạn: ' : ''}$lastMessage';

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 4,
        vertical: 5,
      ),
      leading: _ChatAvatar(
        name: name,
        photoUrl: photoUrl,
      ),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Text(
          preview,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: theme.colorScheme.onSurface
                .withValues(alpha: 0.60),
            fontSize: 13,
          ),
        ),
      ),
      trailing: Text(
        _formatTime(lastMessageAt),
        style: TextStyle(
          color: theme.colorScheme.onSurface
              .withValues(alpha: 0.50),
          fontSize: 11,
        ),
      ),
    );
  }
}

// ==================================================
// WIDGET BẠN BÈ
// ==================================================

class _ContactTile extends StatelessWidget {
  final String name;
  final String username;
  final String? photoUrl;
  final VoidCallback onTap;
  final VoidCallback onUnfriend;

  const _ContactTile({
    required this.name,
    required this.username,
    required this.photoUrl,
    required this.onTap,
    required this.onUnfriend,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 4,
        vertical: 5,
      ),
      leading: _ChatAvatar(
        name: name,
        photoUrl: photoUrl,
      ),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          username.isNotEmpty
              ? '@$username'
              : 'Bạn bè',
          style: TextStyle(
            fontSize: 12,
            color: theme.colorScheme.onSurface
                .withValues(alpha: 0.55),
          ),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
           Icon(
            Icons.chat_bubble_outline_rounded,
            color: const Color(0xFF6558F5),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            tooltip: 'Tùy chọn',
            icon: Icon(
              Icons.more_vert_rounded,
              color: theme.colorScheme.onSurface
                  .withValues(alpha: 0.65),
            ),
            onSelected: (value) {
              if (value == 'unfriend') {
                onUnfriend();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem<String>(
                value: 'unfriend',
                child: Row(
                  children: [
                    Icon(
                      Icons.person_remove_alt_1_rounded,
                      color: Colors.red,
                      size: 20,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Xóa bạn',
                      style: TextStyle(color: Colors.red),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ==================================================
// AVATAR
// ==================================================

class _ChatAvatar extends StatelessWidget {
  final String name;
  final String? photoUrl;

  const _ChatAvatar({
    required this.name,
    required this.photoUrl,
  });

  @override
  Widget build(BuildContext context) {
    final hasPhoto =
        photoUrl != null && photoUrl!.trim().isNotEmpty;

    return CircleAvatar(
      radius: 25,
      backgroundColor:
      const Color(0xFF6558F5).withValues(alpha: 0.12),
      backgroundImage:
      hasPhoto ? NetworkImage(photoUrl!) : null,
      child: hasPhoto
          ? null
          : Text(
        name.trim().isNotEmpty
            ? name.trim().substring(0, 1).toUpperCase()
            : '?',
        style: const TextStyle(
          color: Color(0xFF6558F5),
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
      ),
    );
  }
}
