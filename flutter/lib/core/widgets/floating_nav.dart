import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../icons/icon_sizes.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'platform_icon.dart';

/// A single destination in the bottom nav — every glyph ships as an
/// SF-style Cupertino pair (Apple platforms) with a Material fallback
/// (Android/web/desktop), so the tab bar reads as native on iOS.
class _NavTab {
  const _NavTab({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final AppIcon icon;
  final AppIcon activeIcon;
}

/// Audiomack-style flat bottom tab bar.
///
/// Replaces the legacy floating glass pill with Audiomack's navigation
/// chrome: a solid near-black bar (`#111111`) with a hairline top border,
/// muted gray inactive icons, and the electric-orange active icon + label.
/// The five destinations (Home, Discover, Live, Library, Profile) and the
/// [currentIndex] / [onSelect] contract are unchanged, so the shell and
/// router need no edits.
///
/// Keeps the same subtle motion language as Audiomack: icon cross-fade on
/// selection, a slight scale lift on the active tab, and haptic-ready taps.
class FloatingNav extends StatelessWidget {
  const FloatingNav({
    super.key,
    required this.currentIndex,
    required this.onSelect,
  });

  /// Index of the active tab (0..4).
  final int currentIndex;

  /// Called with the tapped tab index.
  final ValueChanged<int> onSelect;

  static const List<_NavTab> _tabs = [
    _NavTab(
      label: 'Home',
      icon: AppIcon(Icons.home_outlined, cupertino: CupertinoIcons.house),
      activeIcon: AppIcon(Icons.home_rounded, cupertino: CupertinoIcons.house_fill),
    ),
    _NavTab(
      label: 'Discover',
      icon: AppIcon(Icons.explore_outlined, cupertino: CupertinoIcons.compass),
      activeIcon: AppIcon(Icons.explore_rounded, cupertino: CupertinoIcons.compass_fill),
    ),
    _NavTab(
      label: 'Live',
      icon: AppIcon(Icons.mic_none_rounded, cupertino: CupertinoIcons.mic),
      activeIcon: AppIcon(Icons.mic_rounded, cupertino: CupertinoIcons.mic_fill),
    ),
    _NavTab(
      label: 'Library',
      icon: AppIcon(Icons.library_music_outlined, cupertino: CupertinoIcons.music_note),
      activeIcon: AppIcon(
        Icons.library_music_rounded,
        cupertino: CupertinoIcons.music_note_2,
      ),
    ),
    _NavTab(
      label: 'Profile',
      icon: AppIcon(Icons.person_outline_rounded, cupertino: CupertinoIcons.person),
      activeIcon: AppIcon(Icons.person_rounded, cupertino: CupertinoIcons.person_fill),
    ),
  ];

  /// Bar height (content above the safe-area inset).
  static const double barHeight = 56;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.navBarBackground,
        // Audiomack's flat chrome: a thin hairline separates the bar from
        // the content scrolling beneath it.
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha: 0.08),
          ),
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
                    index: i,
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

/// A single icon + label tab in the Audiomack bar.
class _NavTabButton extends StatelessWidget {
  const _NavTabButton({
    required this.tab,
    required this.index,
    required this.active,
    required this.onTap,
  });

  final _NavTab tab;
  final int index;
  final bool active;
  final VoidCallback onTap;

  Color get _color => active ? AppColors.accent : AppColors.navInactiveDark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${tab.label} tab',
      selected: active,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedScale(
            // Audiomack-style: the active tab lifts subtly.
            scale: active ? 1.08 : 1.0,
            duration: AppAnimations.hover,
            curve: Curves.easeOut,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedSwitcher(
                  duration: AppAnimations.hover,
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.8, end: 1.0)
                          .animate(animation),
                      child: child,
                    ),
                  ),
                  child: PlatformIcon(
                    icon: active ? tab.activeIcon : tab.icon,
                    key: ValueKey<bool>(active),
                    size: AppIconSizes.nav,
                    color: _color,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs), // gap 3
                AnimatedDefaultTextStyle(
                  duration: AppAnimations.hover,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.label, // 9px, Audiomack-tight
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    height: 1,
                    color: _color,
                  ),
                  child: Text(tab.label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
