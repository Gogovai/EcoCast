import 'package:flutter/material.dart';

import '../core/theme/app_typography.dart';
import '../core/widgets/ecocast_icon.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';

class _NavItem {
  const _NavItem(this.label, this.icon);

  final String label;
  final EcoCastIconType icon;
}

const _items = [
  _NavItem('Discover', EcoCastIconType.discover),
  _NavItem('Live', EcoCastIconType.live),
  _NavItem('Search', EcoCastIconType.search),
  _NavItem('Library', EcoCastIconType.library),
  _NavItem('Profile', EcoCastIconType.profile),
];

/// Compact, branded navigation shared by mobile and narrow desktop layouts.
class BottomNavBar extends StatelessWidget {
  const BottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
  });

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
            constraints: const BoxConstraints(maxWidth: AppResponsive.maxNavWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 5, 4, 5),
              child: Row(
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Expanded(
                      child: _NavButton(
                        item: _items[i],
                        selected: i == currentIndex,
                        onTap: () => onSelect(i),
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

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppColors.amber : AppColors.navInactive;

    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: Tooltip(
        message: item.label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.zero,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 40,
                  height: 28,
                  child: Center(
                    child: EcoCastIcon(item.icon, size: 19, color: foreground),
                  ),
                ),
                const SizedBox(height: 2),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 160),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 10,
                    height: 1,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected ? AppColors.amber : AppColors.navInactive,
                  ),
                  child: Text(item.label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
