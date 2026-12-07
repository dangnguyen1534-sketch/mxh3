
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class NotificationScreen extends StatelessWidget {
  const NotificationScreen({super.key});

  static const Color primaryColor = Color(0xFF6558F5);

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('Vui lòng đăng nhập')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Thông báo',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        foregroundColor: primaryColor,
        actions: [
          TextButton(
            onPressed: () async {
              final snapshot = await FirebaseFirestore.instance
                  .collection('notifications')
                  .where('uid', isEqualTo: user.uid)
                  .where('isRead', isEqualTo: false)
                  .get();

              final batch = FirebaseFirestore.instance.batch();

              for (final doc in snapshot.docs) {
                batch.update(doc.reference, {'isRead': true});
              }

              await batch.commit();
            },
            child: const Text(
              'Đọc tất cả',
              style: TextStyle(color: primaryColor),
            ),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('notifications')
            .where('uid', isEqualTo: user.uid)
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Không thể tải thông báo.'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                color: primaryColor,
              ),
            );
          }

          final notifications = snapshot.data?.docs ?? [];

          if (notifications.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 75,
                    color: Colors.grey,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Bạn chưa có thông báo nào',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            itemCount: notifications.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final doc = notifications[index];
              final data = doc.data();

              final isRead = data['isRead'] == true;
              final title = data['title'] ?? 'Thông báo mới';
              final body = data['body'] ?? '';
              final type = data['type'] ?? 'general';

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: primaryColor.withAlpha(25),
                  child: Icon(
                    type == 'like'
                        ? Icons.favorite
                        : type == 'comment'
                        ? Icons.comment
                        : Icons.notifications,
                    color: primaryColor,
                  ),
                ),
                title: Text(
                  title,
                  style: TextStyle(
                    fontWeight:
                    isRead ? FontWeight.normal : FontWeight.bold,
                  ),
                ),
                subtitle: Text(body),
                trailing: isRead
                    ? null
                    : const Icon(
                  Icons.circle,
                  color: primaryColor,
                  size: 10,
                ),
                tileColor: isRead
                    ? null
                    : primaryColor.withAlpha(12),
                onTap: () async {
                  if (!isRead) {
                    await doc.reference.update({
                      'isRead': true,
                    });
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}
