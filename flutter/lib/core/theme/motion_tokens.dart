/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Motion Tokens — Micro-interactions & Animation System
///
/// Purposeful motion only. No decorative animation.
/// Respects reduced motion accessibility setting.
/// Easing: Standard (0.4, 0, 0.2, 1) — Material Design default
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';

class MotionTokens {
  const MotionTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // DURATIONS
  // ════════════════════════════════════════════════════════════════════════════
  Duration get instant => Duration.zero;
  Duration get xfast => const Duration(milliseconds: 75);   // Press feedback
  Duration get fast => const Duration(milliseconds: 150);   // Hover, simple transitions
  Duration get standard => const Duration(milliseconds: 250); // Most transitions
  Duration get medium => const Duration(milliseconds: 350); // Complex transitions
  Duration get slow => const Duration(milliseconds: 500);   // Page transitions, sheets
  Duration get xslow => const Duration(milliseconds: 700);  // Hero, onboarding

  // ════════════════════════════════════════════════════════════════════════════
  // EASING CURVES
  // ════════════════════════════════════════════════════════════════════════════
  Curve get standardEasing => Curves.easeInOut;           // 0.4, 0, 0.2, 1
  Curve get easeOut => Curves.easeOut;                    // 0, 0, 0.2, 1
  Curve get easeIn => Curves.easeIn;                      // 0.4, 0, 1, 1
  Curve get sharp => Curves.easeInOutCirc;                // Decisive, quick
  Curve get gentle => Curves.easeOutCubic;                // Smooth, natural
  Curve get bounce => Curves.elasticOut;                  // Playful, rare
  Curve get spring => const Cubic(0.34, 1.56, 0.64, 1);   // iOS-style spring

  // ════════════════════════════════════════════════════════════════════════════
  // SEMANTIC MOTION PRESETS
  // ════════════════════════════════════════════════════════════════════════════
  ({Duration duration, Curve curve}) get press => (
        duration: xfast,
        curve: easeOut,
      );

  ({Duration duration, Curve curve}) get hover => (
        duration: fast,
        curve: easeOut,
      );

  ({Duration duration, Curve curve}) get tap => (
        duration: standard,
        curve: standardEasing,
      );

  ({Duration duration, Curve curve}) get fade => (
        duration: standard,
        curve: easeOut,
      );

  ({Duration duration, Curve curve}) get slide => (
        duration: medium,
        curve: gentle,
      );

  ({Duration duration, Curve curve}) get scale => (
        duration: fast,
        curve: easeOut,
      );

  ({Duration duration, Curve curve}) get pageTransition => (
        duration: slow,
        curve: gentle,
      );

  ({Duration duration, Curve curve}) get sheetTransition => (
        duration: medium,
        curve: gentle,
      );

  ({Duration duration, Curve curve}) get modalTransition => (
        duration: medium,
        curve: gentle,
      );

  ({Duration duration, Curve curve}) get toastTransition => (
        duration: fast,
        curve: sharp,
      );

  ({Duration duration, Curve curve}) get skeletonPulse => (
        duration: const Duration(milliseconds: 1500),
        curve: Curves.easeInOut,
      );

  ({Duration duration, Curve curve}) get livePulse => (
        duration: const Duration(milliseconds: 1000),
        curve: Curves.easeInOut,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // TRANSFORM VALUES
  // ════════════════════════════════════════════════════════════════════════════
  double get pressScale => 0.98;
  double get hoverScale => 1.02;
  double get activeScale => 0.96;
  double get focusScale => 1.0;

  double get slideDistance => 20;
  double get slideDistanceLarge => 40;

  // ════════════════════════════════════════════════════════════════════════════
  // STAGGER DELAYS
  // ════════════════════════════════════════════════════════════════════════════
  Duration get staggerFast => const Duration(milliseconds: 50);
  Duration get staggerStandard => const Duration(milliseconds: 80);
  Duration get staggerSlow => const Duration(milliseconds: 120);
}