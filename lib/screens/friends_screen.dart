import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/friend_service.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with SingleTickerProviderStateMixin {
  static const Color primaryColor = Color(0xFF6558F5);

  final FriendService _friendService = FriendService.instance;
  final TextEditingController _searchController =
  TextEditingController();

  late final TabController _tabController;

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _searchResults = [];

  bool _isSearching = false;
  bool _hasSearched = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  // =========================================================
  // TÌM KIẾM
  // =========================================================

  Future<void> _searchUsers() async {
    final keyword = _searchController.text.trim();

    if (keyword.isEmpty) {
      setState(() {
        _searchResults = [];
        _hasSearched = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _hasSearched = true;
    });

    try {
      final results = await _friendService.searchUsers(keyword);

      if (!mounted) return;

      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isSearching = false;
      });

      _showMessage('Không thể tìm kiếm: ${_errorMessage(e)}');
    }
  }

  // =========================================================
  // GỬI LỜI MỜI
  // =========================================================

  Future<void> _sendRequest(String uid) async {
    try {
      await _friendService.sendRequest(uid);

      if (!mounted) return;

      _showMessage('Đã gửi lời mời kết bạn.');
    } catch (e) {
      if (!mounted) return;
      _showMessage(_errorMessage(e));
    }
  }

  // =========================================================
  // CHẤP NHẬN
  // =========================================================

  Future<void> _acceptRequest(String senderUid) async {
    try {
      await _friendService.acceptRequest(senderUid);

      if (!mounted) return;

      _showMessage('Hai bạn đã trở thành bạn bè.');
    } catch (e) {
      if (!mounted) return;
      _showMessage(_errorMessage(e));
    }
  }

  // =========================================================
  // TỪ CHỐI
  // =========================================================

  Future<void> _rejectRequest(String senderUid) async {
    try {
      await _friendService.rejectRequest(senderUid);

      if (!mounted) return;

      _showMessage('Đã từ chối lời mời.');
    } catch (e) {
      if (!mounted) return;
      _showMessage(_errorMessage(e));
    }
  }

  // =========================================================
  // THU HỒI
  // =========================================================

  Future<void> _cancelRequest(String receiverUid) async {
    try {
      await _friendService.cancelRequest(receiverUid);

      if (!mounted) return;

      _showMessage('Đã thu hồi lời mời kết bạn.');
    } catch (e) {
      if (!mounted) return;
      _showMessage(_errorMessage(e));
    }
  }

  // =========================================================
  // HỦY KẾT BẠN
  // =========================================================

  Future<void> _unfriend(String friendUid) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hủy kết bạn'),
          content: const Text(
            'Bạn có chắc chắn muốn hủy kết bạn với người này không?',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: const Text(
                'Xác nhận',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await _friendService.unfriend(friendUid);

      if (!mounted) return;

      _showMessage('Đã hủy kết bạn.');
    } catch (e) {
      if (!mounted) return;
      _showMessage(_errorMessage(e));
    }
  }

  // =========================================================
  // TIỆN ÍCH
  // =========================================================

  String _errorMessage(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // =========================================================
  // GIAO DIỆN CHÍNH
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final isDark =
        Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'Bạn bè',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Tìm bạn bè',
            onPressed: () => _tabController.animateTo(2),
            icon: const Icon(Icons.person_search_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: primaryColor,
          labelColor: primaryColor,
          unselectedLabelColor: Colors.grey,
          indicatorWeight: 3,
          tabs: const [
            Tab(text: 'Bạn bè'),
            Tab(text: 'Lời mời'),
            Tab(text: 'Tìm kiếm'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildFriendsTab(),
          _buildRequestsTab(),
          _buildSearchTab(isDark),
        ],
      ),
    );
  }

  // =========================================================
  // DANH SÁCH BẠN BÈ
  // =========================================================

  Widget _buildFriendsTab() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _friendService.streamFriendsAsA(),
      builder: (context, snapshotA) {
        if (snapshotA.hasError) {
          return _errorView('Không thể tải danh sách bạn bè.');
        }

        if (snapshotA.connectionState == ConnectionState.waiting) {
          return _loadingView();
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _friendService.streamFriendsAsB(),
          builder: (context, snapshotB) {
            if (snapshotB.hasError) {
              return _errorView('Không thể tải danh sách bạn bè.');
            }

            if (snapshotB.connectionState ==
                ConnectionState.waiting) {
              return _loadingView();
            }

            final friendIds = <String>{};

            for (final doc in snapshotA.data!.docs) {
              final uid = doc.data()['uidB']?.toString();

              if (uid != null && uid.isNotEmpty) {
                friendIds.add(uid);
              }
            }

            for (final doc in snapshotB.data!.docs) {
              final uid = doc.data()['uidA']?.toString();

              if (uid != null && uid.isNotEmpty) {
                friendIds.add(uid);
              }
            }

            if (friendIds.isEmpty) {
              return _emptyView(
                icon: Icons.people_outline_rounded,
                title: 'Bạn chưa có bạn bè',
                subtitle:
                'Tìm kiếm người dùng và gửi lời mời kết bạn nhé.',
              );
            }

            final ids = friendIds.toList();

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: ids.length,
              separatorBuilder: (_, _) =>
              const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final uid = ids[index];

                return _FriendTile(
                  uid: uid,
                  onUnfriend: () => _unfriend(uid),
                );
              },
            );
          },
        );
      },
    );
  }

  // =========================================================
  // LỜI MỜI KẾT BẠN
  // =========================================================

  Widget _buildRequestsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Lời mời đã nhận',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),

        StreamBuilder<List<FriendRequest>>(
          stream: _friendService.streamIncomingRequests(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _errorView(
                'Không thể tải lời mời đã nhận.',
              );
            }

            if (snapshot.connectionState ==
                ConnectionState.waiting) {
              return _loadingView();
            }

            final requests = snapshot.data ?? [];

            if (requests.isEmpty) {
              return _smallEmptyView(
                'Bạn chưa có lời mời kết bạn nào.',
              );
            }

            return Column(
              children: requests.map((request) {
                return _IncomingRequestTile(
                  request: request,
                  onAccept: () =>
                      _acceptRequest(request.senderUid),
                  onReject: () =>
                      _rejectRequest(request.senderUid),
                );
              }).toList(),
            );
          },
        ),

        const SizedBox(height: 24),

        const Text(
          'Lời mời đã gửi',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),

        StreamBuilder<List<FriendRequest>>(
          stream: _friendService.streamOutgoingRequests(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _errorView(
                'Không thể tải lời mời đã gửi.',
              );
            }

            if (snapshot.connectionState ==
                ConnectionState.waiting) {
              return _loadingView();
            }

            final requests = snapshot.data ?? [];

            if (requests.isEmpty) {
              return _smallEmptyView(
                'Bạn chưa gửi lời mời nào.',
              );
            }

            return Column(
              children: requests.map((request) {
                return _OutgoingRequestTile(
                  request: request,
                  onCancel: () =>
                      _cancelRequest(request.receiverUid),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  // =========================================================
  // TÌM KIẾM NGƯỜI DÙNG
  // =========================================================

  Widget _buildSearchTab(bool isDark) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _searchUsers(),
            decoration: InputDecoration(
              hintText: 'Tìm kiếm theo tên người dùng...',
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: primaryColor,
              ),
              suffixIcon: IconButton(
                onPressed: () {
                  _searchController.clear();

                  setState(() {
                    _searchResults = [];
                    _hasSearched = false;
                  });
                },
                icon: const Icon(Icons.close_rounded),
              ),
              filled: true,
              fillColor: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.grey.withValues(alpha: 0.08),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSearching ? null : _searchUsers,
              icon: const Icon(Icons.search_rounded),
              label: const Text('Tìm kiếm'),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        Expanded(child: _buildSearchResults()),
      ],
    );
  }

  Widget _buildSearchResults() {
    if (_isSearching) {
      return _loadingView();
    }

    if (!_hasSearched) {
      return _emptyView(
        icon: Icons.person_search_rounded,
        title: 'Tìm kiếm bạn bè',
        subtitle:
        'Nhập tên người dùng để tìm và gửi lời mời kết bạn.',
      );
    }

    if (_searchResults.isEmpty) {
      return _emptyView(
        icon: Icons.search_off_rounded,
        title: 'Không tìm thấy người dùng',
        subtitle: 'Hãy thử tìm kiếm bằng tên khác.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _searchResults.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final doc = _searchResults[index];
        final data = doc.data();

        return _SearchUserTile(
          key: ValueKey(doc.id),
          uid: doc.id,
          name: data['displayName']?.toString() ??
              'Người dùng ConnectAI',
          photoUrl: data['photoUrl']?.toString(),
          onSendRequest: () => _sendRequest(doc.id),
          onAcceptRequest: () => _acceptRequest(doc.id),
        );
      },
    );
  }

  // =========================================================
  // WIDGET DÙNG CHUNG
  // =========================================================

  Widget _loadingView() {
    return const Center(
      child: CircularProgressIndicator(color: primaryColor),
    );
  }

  Widget _errorView(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey),
        ),
      ),
    );
  }

  Widget _smallEmptyView(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        message,
        style: const TextStyle(color: Colors.grey),
      ),
    );
  }

  Widget _emptyView({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 65,
              color: primaryColor.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================
// AVATAR DÙNG CHUNG
// =========================================================

class _UserAvatar extends StatelessWidget {
  final String? photoUrl;
  final String name;

  const _UserAvatar({
    required this.name,
    this.photoUrl,
  });

  @override
  Widget build(BuildContext context) {
    final validUrl =
        photoUrl != null && photoUrl!.trim().isNotEmpty;

    return CircleAvatar(
      radius: 26,
      backgroundColor:
      const Color(0xFF6558F5).withValues(alpha: 0.12),
      backgroundImage: validUrl ? NetworkImage(photoUrl!) : null,
      child: !validUrl
          ? Text(
        name.isNotEmpty ? name.characters.first.toUpperCase() : '?',
        style: const TextStyle(
          color: Color(0xFF6558F5),
          fontWeight: FontWeight.bold,
        ),
      )
          : null,
    );
  }
}

// =========================================================
// ITEM BẠN BÈ
// =========================================================

class _FriendTile extends StatelessWidget {
  final String uid;
  final VoidCallback onUnfriend;

  const _FriendTile({
    required this.uid,
    required this.onUnfriend,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 70,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFF6558F5),
              ),
            ),
          );
        }

        final data = snapshot.data?.data() ?? {};
        final name = data['displayName']?.toString() ??
            'Người dùng ConnectAI';
        final photoUrl = data['photoUrl']?.toString();

        return Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
            side: BorderSide(
              color: Colors.grey.withValues(alpha: 0.12),
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 5,
            ),
            leading: _UserAvatar(
              name: name,
              photoUrl: photoUrl,
            ),
            title: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Bạn bè trên ConnectAI'),
            trailing: PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'unfriend') {
                  onUnfriend();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'unfriend',
                  child: Text(
                    'Hủy kết bạn',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// =========================================================
// ITEM LỜI MỜI ĐÃ NHẬN
// =========================================================

class _IncomingRequestTile extends StatelessWidget {
  final FriendRequest request;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _IncomingRequestTile({
    required this.request,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance
          .collection('users')
          .doc(request.senderUid)
          .get(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};

        final name = data['displayName']?.toString() ??
            request.senderName;

        final photoUrl = data['photoUrl']?.toString() ??
            request.senderPhotoUrl;

        return Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    _UserAvatar(
                      name: name,
                      photoUrl: photoUrl,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: onAccept,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6558F5),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Chấp nhận'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onReject,
                        child: const Text('Từ chối'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// =========================================================
// ITEM LỜI MỜI ĐÃ GỬI
// =========================================================

class _OutgoingRequestTile extends StatelessWidget {
  final FriendRequest request;
  final VoidCallback onCancel;

  const _OutgoingRequestTile({
    required this.request,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance
          .collection('users')
          .doc(request.receiverUid)
          .get(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? {};

        final name = data['displayName']?.toString() ??
            'Người dùng ConnectAI';

        final photoUrl = data['photoUrl']?.toString();

        return Card(
          elevation: 0,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            leading: _UserAvatar(
              name: name,
              photoUrl: photoUrl,
            ),
            title: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text('Đang chờ phản hồi'),
            trailing: TextButton(
              onPressed: onCancel,
              child: const Text(
                'Thu hồi',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ),
        );
      },
    );
  }
}

// =========================================================
// ITEM KẾT QUẢ TÌM KIẾM - TRẠNG THÁI REALTIME
// =========================================================

class _SearchUserTile extends StatelessWidget {
  final String uid;
  final String name;
  final String? photoUrl;
  final VoidCallback onSendRequest;
  final VoidCallback onAcceptRequest;

  const _SearchUserTile({
    super.key,
    required this.uid,
    required this.name,
    this.photoUrl,
    required this.onSendRequest,
    required this.onAcceptRequest,
  });

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == currentUid) {
      return const SizedBox.shrink();
    }

    final friendService = FriendService.instance;

    return StreamBuilder<bool>(
      stream: friendService.friendshipStatus(uid),
      builder: (context, friendshipSnapshot) {
        if (friendshipSnapshot.hasError) {
          return _buildTile(
            buttonText: 'Thử lại',
            enabled: false,
            color: Colors.grey,
          );
        }

        if (friendshipSnapshot.data == true) {
          return _buildTile(
            buttonText: 'Bạn bè',
            enabled: false,
            color: Colors.green,
            icon: Icons.check_circle_outline,
          );
        }

        return StreamBuilder<String>(
          stream: friendService.outgoingRequestStatus(uid),
          builder: (context, outgoingSnapshot) {
            final outgoingStatus = outgoingSnapshot.data ?? 'none';

            if (outgoingStatus == 'pending') {
              return _buildTile(
                buttonText: 'Đã gửi yêu cầu',
                enabled: false,
                color: Colors.grey,
                icon: Icons.schedule_rounded,
              );
            }

            return StreamBuilder<String>(
              stream: friendService.incomingRequestStatus(uid),
              builder: (context, incomingSnapshot) {
                final incomingStatus =
                    incomingSnapshot.data ?? 'none';

                if (incomingStatus == 'pending') {
                  return _buildTile(
                    buttonText: 'Chấp nhận',
                    enabled: true,
                    color: const Color(0xFF6558F5),
                    onPressed: onAcceptRequest,
                    icon: Icons.person_add_alt_1_rounded,
                  );
                }

                return _buildTile(
                  buttonText: 'Kết bạn',
                  enabled: true,
                  color: const Color(0xFF6558F5),
                  onPressed: onSendRequest,
                  icon: Icons.person_add_alt_1_rounded,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildTile({
    required String buttonText,
    required bool enabled,
    required Color color,
    VoidCallback? onPressed,
    IconData? icon,
  }) {
    return Card(
      elevation: 0,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 5,
        ),
        leading: _UserAvatar(
          name: name,
          photoUrl: photoUrl,
        ),
        title: Text(
          name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: const Text('Người dùng ConnectAI'),
        trailing: ElevatedButton.icon(
          onPressed: enabled ? onPressed : null,
          icon: Icon(icon ?? Icons.check, size: 16),
          label: Text(buttonText),
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            disabledBackgroundColor: color.withValues(alpha: 0.12),
            disabledForegroundColor: color,
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 9,
            ),
          ),
        ),
      ),
    );
  }
}