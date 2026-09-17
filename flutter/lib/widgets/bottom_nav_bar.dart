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

/// EcoCast bottom navigation: compact, branded and consistent across platforms.
class BottomNavBar extends StatelessWidget {
  const BottomNavBar({super.key, required this.currentIndex, required this.onSelect});

  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.navBarBackground,
        border: Border(top: BorderSide(color: AppColors.divider, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.center,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppResponsive.maxNavWidth),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              child: Row(
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: i == currentIndex,
                        button: true,
                        label: _items[i].label,
                        child: InkWell(
                          onTap: () => onSelect(i),
                          borderRadius: BorderRadius.circular(16),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: 48,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: i == currentIndex ? AppColors.navCapsule : Colors.transparent,
                                    borderRadius: BorderRadius.circular(15),
                                    border: i == currentIndex ? Border.all(color: AppColors.navCapsuleBorder) : null,
                                  ),
                                  alignment: Alignment.center,
                                  child: EcoCastIcon(
                                    _items[i].icon,
                                    size: 21,
                                    color: i == currentIndex ? AppColors.evergreenBright : AppColors.navInactive,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _items[i].label,
                                  style: TextStyle(
                                    fontFamily: AppTypography.fontFamily,
                                    fontSize: 10,
                                    fontWeight: i == currentIndex ? FontWeight.w700 : FontWeight.w500,
                                    color: i == currentIndex ? AppColors.textPrimary : AppColors.navInactive,
                                  ),
                                ),
                              ],
                            ),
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
