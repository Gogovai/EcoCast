import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'ecocast_icon.dart';

/// EcoCast's primary five-destination navigation.
///
/// The navigation uses the same branded vector icon language as live and
/// messaging controls. Selection is communicated with a restrained surface
/// capsule, color and weight rather than oversized scaling or gradients.
class FloatingNav extends StatelessWidget {
  const FloatingNav({
    super.key,
    required this.currentIndex,
    required this.onSelect,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;

  static const List<_NavTab> _tabs = [
    _NavTab('Home', EcoCastIconType.home),
    _NavTab('Discover', EcoCastIconType.discover),
    _NavTab('Live', EcoCastIconType.live),
    _NavTab('Library', EcoCastIconType.library),
    _NavTab('Profile', EcoCastIconType.profile),
  ];

  static const double barHeight = 68;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.navBarBackground,
        border: Border(
          top: BorderSide(color: AppColors.divider),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: barHeight,
          child: Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: _NavTabButton(
                    tab: _tabs[i],
                    active: i == currentIndex,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavTab {
  const _NavTab(this.label, this.icon);

  final String label;
  final EcoCastIconType icon;
}

class _NavTabButton extends StatelessWidget {
  const _NavTabButton({
    required this.tab,
    required this.active,
    required this.onTap,
  });

  final _NavTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = AppColors.evergreenBright;
    final inactiveColor = AppColors.navInactive;

    return Semantics(
      label: '${tab.label} tab',
      selected: active,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xs,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: AnimatedContainer(
              duration: AppAnimations.hover,
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s,
                vertical: AppSpacing.xsPlus,
              ),
              decoration: BoxDecoration(
                color: active ? AppColors.navCapsule : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.navCapsule),
                border: active
                    ? Border.all(color: AppColors.navCapsuleBorder)
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedScale(
                    scale: active ? 1.0 : 0.96,
                    duration: AppAnimations.hover,
                    child: EcoCastIcon(
                      tab.icon,
                      size: 21,
                      color: active ? activeColor : inactiveColor,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxsPlus),
                  AnimatedDefaultTextStyle(
                    duration: AppAnimations.hover,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.label,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      height: 1.1,
                      letterSpacing: 0,
                      color: active ? activeColor : inactiveColor,
                    ),
                    child: Text(
                      tab.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
