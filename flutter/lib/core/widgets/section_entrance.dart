import 'package:flutter/material.dart';

import '../animations/app_animations.dart';

/// Staggered fade-in-up entrance for tab-screen sections.
///
/// Used by the Discover and Live tabs. Replays whenever the tab becomes the
/// active shell branch (the shell keeps inactive tabs alive in the
/// IndexedStack, so the caller should mount these only while the tab is
/// active). Mirrors the app's `cubic-bezier(0.34,1.2,0.64,1)` motion family.
class SectionEntrance extends StatelessWidget {
  const SectionEntrance({super.key, required this.index, required this.child});

  /// Order of this section within the screen (drives the stagger delay).
  final int index;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + index * 80),
      // The app's signature spring-out ease (React cubic-bezier family).
      curve: AppAnimations.easeOutSoft,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}
