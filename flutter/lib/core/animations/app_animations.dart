import 'package:flutter/material.dart';

/// Animation tokens extracted from the React source of truth
/// (`src/index.css` keyframes + inline `transition` values in `src/App.tsx`).
///
/// All durations respect the user's "Reduce motion" accessibility setting
/// when passed through [respectReducedMotion].
abstract final class AppAnimations {
  // ── Keyframe durations ─────────────────────────────────────────────
  static const Duration waveBar = Duration(milliseconds: 1100);
  static const Duration fadeInUp = Duration(milliseconds: 450);
  static const Duration fadeIn = Duration(milliseconds: 300);
  static const Duration slideUp = Duration(milliseconds: 400);
  static const Duration slideInRight = Duration(milliseconds: 400);
  static const Duration floatBob = Duration(milliseconds: 3200);
  static const Duration spinSlow = Duration(seconds: 10);
  static const Duration pulseGlow = Duration(seconds: 2);
  static const Duration liveGlow = Duration(milliseconds: 1500);
  static const Duration heartFloat = Duration(seconds: 2);
  static const Duration scaleIn = Duration(milliseconds: 350);

  // ── Micro-interactions ─────────────────────────────────────────────
  static const Duration press = Duration(milliseconds: 150);
  static const Duration hover = Duration(milliseconds: 200);
  static const Duration screenFade = Duration(milliseconds: 250);
  static const Duration navCapsule = Duration(milliseconds: 400);
  static const Duration dotsSpring = Duration(milliseconds: 350);
  static const Duration carouselFade = Duration(milliseconds: 700);
  static const Duration toggle = Duration(milliseconds: 300);
  static const Duration sliderThumb = Duration(milliseconds: 150);

  // ── Timers (state-level, not animations) ───────────────────────────
  static const Duration splashHold = Duration(seconds: 3);
  static const Duration carouselInterval = Duration(milliseconds: 4200);
  static const Duration reactionLifetime = Duration(milliseconds: 2200);

  // ── Easing (Flutter-compatible cubic-bezier values from the React family) ────────
  // Flutter requires control points to remain within the [0, 1] range.
  static const Curve springOut = Cubic(0.34, 0.95, 0.64, 1);
  static const Curve easeOutSoft = Cubic(0.34, 0.9, 0.64, 1);

  /// Returns [duration] when the system allows animations, or a near-instant
  /// duration (1 ms) when the user has enabled "Reduce motion".
  ///
  /// Call this in every widget that runs an animation controller or
  /// [AnimatedContainer] / [AnimatedSwitcher] / [Hero] so that transitions
  /// are not skipped entirely but complete almost instantly.
  static Duration withReducedMotion(BuildContext context, Duration duration) {
    if (MediaQuery.of(context).disableAnimations) {
      return const Duration(milliseconds: 1);
    }
    return duration;
  }
}
