import 'package:flutter/material.dart';

import '../animations/app_animations.dart';

/// Reusable page transitions for GoRouter, mirroring the React animation set:
/// - [fade] — screen cross-fade (React `.fade-in`, 300ms)
/// - [slideRight] — detail pages (React `.slide-right`, 400ms)
/// - [slideUp] — full-screen surfaces (React `.slide-up`, 400ms)
///
/// Every page is keyed by the route location it belongs to. Without a unique
/// key, two `Page` instances compare equal (their key is null), so GoRouter's
/// navigator treats a `go()` between them as a no-op and never rebuilds the
/// tree (e.g. splash → login). Keying by location also keeps `/podcast/1` and
/// `/podcast/2` distinct.
abstract final class AppPageTransitions {
  static Page<void> fade(Widget child, String routeKey) => _TransitionPage(
    key: ValueKey('fade:$routeKey'),
    child: child,
    transition: _TransitionType.fade,
  );

  static Page<void> slideRight(Widget child, String routeKey) =>
      _TransitionPage(
        key: ValueKey('slideRight:$routeKey'),
        child: child,
        transition: _TransitionType.slideRight,
      );

  static Page<void> slideUp(Widget child, String routeKey) =>
      _TransitionPage(
        key: ValueKey('slideUp:$routeKey'),
        child: child,
        transition: _TransitionType.slideUp,
      );
}

enum _TransitionType { fade, slideRight, slideUp }

class _TransitionPage extends Page<void> {
  const _TransitionPage({
    required super.key,
    required this.child,
    required this.transition,
  });

  final Widget child;
  final _TransitionType transition;

  Duration get _duration => switch (transition) {
        _TransitionType.fade => AppAnimations.fadeIn,
        _TransitionType.slideRight => AppAnimations.slideInRight,
        _TransitionType.slideUp => AppAnimations.slideUp,
      };

  @override
  Route<void> createRoute(BuildContext context) {
    return PageRouteBuilder<void>(
      settings: this,
      transitionDuration: _duration,
      reverseTransitionDuration: _duration,
      pageBuilder: (_, _, _) => child,
      transitionsBuilder: (_, animation, _, child) => switch (transition) {
        _TransitionType.fade =>
          FadeTransition(opacity: animation, child: child),
        _TransitionType.slideRight => SlideTransition(
            position: animation.drive(
              Tween<Offset>(
                begin: const Offset(0.06, 0),
                end: Offset.zero,
              ).chain(CurveTween(curve: AppAnimations.easeOutSoft)),
            ),
            child: FadeTransition(opacity: animation, child: child),
          ),
        _TransitionType.slideUp => SlideTransition(
            position: animation.drive(
              Tween<Offset>(
                begin: const Offset(0, 0.08),
                end: Offset.zero,
              ).chain(CurveTween(curve: AppAnimations.easeOutSoft)),
            ),
            child: child,
          ),
      },
    );
  }
}
