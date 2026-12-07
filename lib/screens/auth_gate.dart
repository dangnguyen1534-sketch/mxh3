
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'login_screen.dart';
import 'main_navigation_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(
              child: Text(
                'Không thể kiểm tra trạng thái đăng nhập.',
              ),
            ),
          );
        }

        final user = snapshot.data;

        // Chưa đăng nhập: hiển thị màn hình đăng nhập.
        if (user == null) {
          return const LoginScreen();
        }

        // Đã đăng nhập: vào thẳng giao diện chính.
        return const MainNavigationScreen();
      },
    );
  }
}
