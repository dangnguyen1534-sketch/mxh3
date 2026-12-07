
import 'package:flutter/material.dart';

import 'home_screen.dart';
import 'profile_screen.dart';
import 'chat_ai_screen.dart';
import 'chat_screen.dart';

import '../widgets/connectai_bottom_bar.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() =>
      _MainNavigationScreenState();
}

class _MainNavigationScreenState
    extends State<MainNavigationScreen> {
  // HOME được chọn mặc định.
  int _selectedIndex = 2;

  // Thứ tự phải khớp với ConnectAIBottomBar.
  late final List<Widget> _screens = [
    const ChatScreen(), // 0 - CHAT
    const ChatAIScreen(), // 1 - CHAT AI
    const HomeScreen(), // 2 - HOME
    const ProfileScreen(), // 3 - PROFILE
  ];

  void _onItemSelected(int index) {
    if (index < 0 || index >= _screens.length) {
      return;
    }

    if (_selectedIndex == index) {
      return;
    }

    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _screens,
      ),
      bottomNavigationBar: ConnectAIBottomBar(
        selectedIndex: _selectedIndex,
        onItemSelected: _onItemSelected,
      ),
    );
  }
}
