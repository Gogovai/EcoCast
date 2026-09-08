import 'package:flutter/material.dart';

import 'app_colors.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// DEPRECATED — EcoCast is a flat-color design system.
///
/// The brief forbids gradients (buttons, cards, headers, artwork containers).
/// Every historical gradient token now resolves to its flat replacement so
/// legacy call sites keep compiling and render flat. New code must use
/// [AppColors] directly and must never introduce a gradient.
/// ═══════════════════════════════════════════════════════════════════════
abstract final class AppGradients {
  /// Was the brand gradient — now a flat amber CTA fill.
  static const LinearGradient primary = LinearGradient(
    colors: [AppColors.amber, AppColors.amber],
  );

  /// Flat soft amber fill (nav active capsule).
  static const LinearGradient primarySoft = LinearGradient(
    colors: [AppColors.amberSoft, AppColors.amberSoft],
  );

  /// Flat amber-tinted surface fill.
  static const LinearGradient softBrand = LinearGradient(
    colors: [AppColors.amberSoft, AppColors.amberSoft],
  );

  /// Flat elevated surface (wallet balance card).
  static LinearGradient get wallet => LinearGradient(
        colors: _mode ? [AppColors.surfaceElevated, AppColors.surfaceElevated]
                     : [AppColors.surfaceElevated, AppColors.surfaceElevated],
      );

  /// Flat surface (live room background).
  static LinearGradient get liveRoom => LinearGradient(
        colors: [AppColors.background, AppColors.background],
      );

  /// Flat amber fill (Join Stage button).
  static const LinearGradient liveButton = LinearGradient(
    colors: [AppColors.amber, AppColors.amber],
  );

  /// Flat amber-tinted fill (Send Gift button).
  static const LinearGradient giftButton = LinearGradient(
    colors: [AppColors.amberSoft, AppColors.amberSoft],
  );

  /// Flat elevated surface (verification hero card).
  static LinearGradient get verificationHero => LinearGradient(
        colors: [AppColors.surfaceElevated, AppColors.surfaceElevated],
      );

  /// Flat amber fill (verified badge).
  static const LinearGradient verifiedBadge = LinearGradient(
    colors: [AppColors.amber, AppColors.amber],
  );

  /// Flat amber fill (premium badge).
  static const LinearGradient premiumBadge = LinearGradient(
    colors: [AppColors.gold, AppColors.gold],
  );

  // ── Image scrims ───────────────────────────────────────────────────
  // Scrims are functional readability overlays over artwork, not decorative
  // color gradients — they stay.

  /// Card scrim `to-top black@75% → transparent`.
  static const LinearGradient cardScrim = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: [Color(0xBF000000), Color(0x00000000)],
  );

  /// Card scrim `to-bottom black@80% → transparent`.
  static const LinearGradient cardScrimHeavy = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xCC000000), Color(0x00000000)],
  );

  /// Discover grid scrim `to-bottom transparent → black@75%`.
  static const LinearGradient gridScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00000000), Color(0xBF000000)],
  );

  /// Detail cover `black@25% → transparent 40% → black@85%`.
  static const LinearGradient detailScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x40000000), Color(0x00000000), Color(0xD9000000)],
  );

  /// Hero carousel overlay `to-bottom tint(0) → tint(0.92)`.
  static LinearGradient heroOverlay(Color tint) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [tint.withValues(alpha: 0), tint.withValues(alpha: 0.92)],
      );

  // ── Onboarding backgrounds — now flat surface colors ──────────────
  static List<LinearGradient> get onboardingDark => [
        _flat(AppColors.background),
        _flat(AppColors.background),
        _flat(AppColors.background),
        _flat(AppColors.background),
      ];

  static List<LinearGradient> get onboardingLight => onboardingDark;

  /// The onboarding background for a given step and brightness.
  static LinearGradient onboardingBackground({
    required bool dark,
    required int step,
  }) =>
      (dark ? onboardingDark : onboardingLight)[step];

  static bool get _mode => AppColors.isLight;

  static LinearGradient _flat(Color color) => LinearGradient(
        colors: [color, color],
      );
}
