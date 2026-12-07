
import 'package:flutter/material.dart';

class ConnectAIBottomBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemSelected;

  const ConnectAIBottomBar({
    super.key,
    this.selectedIndex = 2,
    required this.onItemSelected,
  });

  static const Color primaryColor = Color(0xFF6558F5);

  static const List<NavItem> items = [
    NavItem(
      label: 'CHAT',
      icon: Icons.chat_bubble_outline_rounded,
    ),
    NavItem(
      label: 'CHAT AI',
      icon: Icons.smart_toy_outlined,
    ),
    NavItem(
      label: 'HOME',
      icon: Icons.home_rounded,
    ),
    NavItem(
      label: 'PROFILE',
      icon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        height: 78,
        padding: const EdgeInsets.symmetric(
          horizontal: 6,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: Colors.grey.withValues(alpha: 0.18),
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 14,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Row(
          children: List.generate(items.length, (index) {
            final item = items[index];
            final isSelected = selectedIndex == index;

            // PROFILE hiện ở vị trí index 3.
            final isProfile = index == 3;

            return Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => onItemSelected(index),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  margin: EdgeInsets.symmetric(
                    horizontal: isProfile ? 2 : 1,
                    vertical: isProfile ? 0 : 5,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? primaryColor.withValues(alpha: 0.09)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isProfile)
                        Container(
                          width: 43,
                          height: 43,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? primaryColor
                                : primaryColor.withValues(alpha: 0.13),
                            boxShadow: isSelected
                                ? [
                              BoxShadow(
                                color: primaryColor.withValues(
                                  alpha: 0.28,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ]
                                : null,
                          ),
                          child: Icon(
                            item.icon,
                            size: 23,
                            color: isSelected
                                ? Colors.white
                                : primaryColor,
                          ),
                        )
                      else
                        Icon(
                          item.icon,
                          size: 23,
                          color: isSelected
                              ? primaryColor
                              : Colors.grey.shade600,
                        ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          item.label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: isSelected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            letterSpacing: 0.1,
                            color: isSelected
                                ? primaryColor
                                : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class NavItem {
  final String label;
  final IconData icon;

  const NavItem({
    required this.label,
    required this.icon,
  });
}
