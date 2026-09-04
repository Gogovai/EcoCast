import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Gradient tokens restyled to the Audiomack visual language (dark-only).
/// The legacy green/red/indigo brand gradients are replaced with EcoCast's
/// golden yellow and neutral near-black surfaces; every token name is
/// preserved so all references stay intact.
abstract final class AppGradients {
  // ── Brand gradients ────────────────────────────────────────────────
  /// `linear-gradient(135deg, #FFC400, #FFB300)` — primary CTAs and play
  /// controls (EcoCast golden yellow; replaces the legacy red).
  static const LinearGradient primary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFC400), AppColors.accent],
  );

  /// `linear-gradient(135deg, gold@30, gold@18)` — nav active capsule.
  static const LinearGradient primarySoft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x4DFFC400), Color(0x2EFFB300)],
  );

  /// `linear-gradient(160deg, gold@22, #1A1A1A@22)` — auth hero / dashboard
  /// card.
  static const LinearGradient softBrand = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x38FFB300), Color(0x381A1A1A)],
  );

  // ── Surface gradients ──────────────────────────────────────────────
  /// `linear-gradient(135deg, #161616, #0d0d0d)` — wallet balance card.
  static const LinearGradient wallet = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF161616), Color(0xFF0D0D0D)],
  );

  /// `linear-gradient(180deg, #121212, #0d0d0d, #080808)` — live room.
  static const LinearGradient liveRoom = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF121212), Color(0xFF0D0D0D), Color(0xFF080808)],
  );

  // ── Button gradients ───────────────────────────────────────────────
  /// `linear-gradient(135deg, #FFC400, #FFB300)` — Join Stage.
  static const LinearGradient liveButton = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.eco, AppColors.accent],
  );

  /// `linear-gradient(135deg, gold@20, orange@20)` — Send Gift.
  static const LinearGradient giftButton = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x33FFD700), Color(0x33FF8C00)],
  );

  // ── Verification ────────────────────────────────────────────────────
  /// `linear-gradient(135deg, #1F1A12, #0d0d0d)` — verification hero card.
  static const LinearGradient verificationHero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1F1A12), Color(0xFF0D0D0D)],
  );

  /// `linear-gradient(135deg, #FFC400, #FFB300)` — verified badge
  /// (EcoCast gold check).
  static const LinearGradient verifiedBadge = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.eco, AppColors.accent],
  );

  /// `linear-gradient(135deg, #FFD700, #FF8C00)` — premium badge.
  static const LinearGradient premiumBadge = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.gold, AppColors.orange],
  );

  // ── Image scrims ───────────────────────────────────────────────────
  /// Card scrim `to-top rgba(0,0,0,0.75) → transparent`.
  static const LinearGradient cardScrim = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: [Color(0xBF000000), Color(0x00000000)],
  );

  /// Card scrim `to-bottom rgba(0,0,0,0.8) → transparent`.
  static const LinearGradient cardScrimHeavy = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xCC000000), Color(0x00000000)],
  );

  /// Discover grid scrim `to-bottom transparent → rgba(0,0,0,0.75)`.
  static const LinearGradient gridScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00000000), Color(0xBF000000)],
  );

  /// Detail cover `rgba(0,0,0,0.25) → transparent 40% → rgba(0,0,0,0.85)`.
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

  // ── Onboarding backgrounds (160°, neutral near-black — Audiomack) ──
  static const List<LinearGradient> onboardingDark = [
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF121212), Color(0xFF0A0A0A)],
    ),
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF16130E), Color(0xFF0A0A0A)],
    ),
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF121016), Color(0xFF0A0A0A)],
    ),
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF17120E), Color(0xFF0A0A0A)],
    ),
  ];

  /// Dark-only app: the light onboarding set mirrors the dark set.
  static const List<LinearGradient> onboardingLight = onboardingDark;

  /// The onboarding background for a given step and brightness.
  static LinearGradient onboardingBackground({
    required bool dark,
    required int step,
  }) =>
      (dark ? onboardingDark : onboardingLight)[step];
}
