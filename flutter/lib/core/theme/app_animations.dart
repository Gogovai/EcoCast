import 'package:flutter/material.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Animation & transition tokens — Podbean-style.
///
/// Consistent durations and curves across the entire app.
/// All durations are in milliseconds.
/// ═══════════════════════════════════════════════════════════════════════

abstract final class AppAnimations {
  // ── Duration scale ──────────────────────────────────────────────────

  /// 100ms — micro interactions (border color, opacity, toggle)
  static const Duration instant = Duration(milliseconds: 100);

  /// 150ms — focus transitions, hover states
  static const Duration fast = Duration(milliseconds: 150);

  /// 200ms — standard transitions (cards, panels)
  static const Duration normal = Duration(milliseconds: 200);

  /// 250ms — page element transitions
  static const Duration medium = Duration(milliseconds: 250);

  /// 300ms — modal/sheet appear/dismiss
  static const Duration slow = Duration(milliseconds: 300);

  /// 400ms — complex transitions (page routes)
  static const Duration page = Duration(milliseconds: 400);

  /// 600ms — splash, onboarding fade
  static const Duration splash = Duration(milliseconds: 600);

  // ── Curves ──────────────────────────────────────────────────────────

  /// Standard easing — most transitions
  static const Curve easeInOut = Curves.easeInOut;

  /// Decelerate — elements appearing
  static const Curve decelerate = Curves.easeOut;

  /// Accelerate — elements disappearing
  static const Curve accelerate = Curves.easeIn;

  /// Spring — bouncy interactions (checkbox, radio)
  static const Curve spring = Curves.elasticOut;

  /// Linear — progress indicators
  static const Curve linear = Curves.linear;

  // ── Common transitions ──────────────────────────────────────────────

  /// Fade in/out
  static const FadeTransition fade = FadeTransition(
    opacity: AlwaysStoppedAnimation(0),
  );

  /// Slide up (bottom sheet, keyboard)
  static const Offset slideUpOffset = Offset(0, 1);
  static const Offset slideDownOffset = Offset(0, -1);
  static const Offset slideLeftOffset = Offset(-1, 0);
  static const Offset slideRightOffset = Offset(0, 1);
}
