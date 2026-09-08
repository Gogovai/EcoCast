import 'package:flutter/material.dart';

import '../responsive/responsive.dart';
import '../theme/app_theme.dart';

class _NavItem {
  const _NavItem(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

const _items = [
  _NavItem('Home', Icons.home_outlined, Icons.home_rounded),
  _NavItem('Discover', Icons.explore_outlined, Icons.explore_rounded),
  _NavItem('Live', Icons.radio_button_checked_outlined, Icons.radio),
  _NavItem('Library', Icons.library_music_outlined, Icons.library_music_rounded),
  _NavItem('Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

/// EcoCast bottom navigation: 5 items, active item highlighted in accent purple.
class BottomNavBar extends StatelessWidget {
  const BottomNavBar({super.key, required this.currentIndex, required this.onSelect});

  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.navBarBackground,
        border: Border(
          top: BorderSide(color: AppColors.divider, width: 0.5),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.center,
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppResponsive.maxNavWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Expanded(
                      child: InkWell(
                        onTap: () => onSelect(i),
                        borderRadius: BorderRadius.circular(16),
                        // Ensure minimum 44px touch target
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                i == currentIndex
                                    ? _items[i].activeIcon
                                    : _items[i].icon,
                                size: 24,
                                color: i == currentIndex
                                    ? AppColors.primaryAdaptive
                                    : AppColors.navInactive,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _items[i].label,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: i == currentIndex
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: i == currentIndex
                                      ? AppColors.primaryAdaptive
                                      : AppColors.navInactive,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
