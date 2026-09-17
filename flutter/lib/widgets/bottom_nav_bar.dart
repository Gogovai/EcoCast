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
        // heightFactor shrink-wraps the bar to its content height. A plain
        // Center would expand to fill the whole body and starve the tab
        // content of height (the Scaffold hands the expanded bar all space).
        child: Align(
          alignment: Alignment.center,
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppResponsive.maxNavWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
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
    final foreground = selected
        ? AppColors.evergreenBright
        : AppColors.navInactive;

    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: Tooltip(
        message: item.label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: selected ? 58 : 44,
                  height: 31,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.navCapsule
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    border: selected
                        ? Border.all(color: AppColors.navCapsuleBorder)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: EcoCastIcon(
                    item.icon,
                    size: 20,
                    color: foreground,
                  ),
                ),
                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 160),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 10,
                    height: 1,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? AppColors.textPrimary
                        : AppColors.navInactive,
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
