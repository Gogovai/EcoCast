/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Elevation Tokens — Layered Shadow System
///
/// Dark mode: Neutral shadows + hairline borders for depth
/// No colored glows — color carried by fills, not shadows
/// Levels: 0 (flat) → 1 (card) → 2 (raised) → 3 (floating) → 4 (modal) → 5 (toast)
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';

import 'color_tokens.dart';

class ElevationTokens {
  const ElevationTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // SHADOW LAYERS (Dark Mode Optimized)
  // ════════════════════════════════════════════════════════════════════════════
  /// Level 0 — Flat, no shadow (background, flat cards)
  List<BoxShadow> get level0 => const [];

  /// Level 1 — Subtle card resting on surface
  /// 0 1px 3px rgba(0,0,0,0.3), 0 1px 2px rgba(0,0,0,0.2)
  List<BoxShadow> get level1 => const [
        BoxShadow(
          color: Color(0x4D000000), // 30%
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
        BoxShadow(
          color: Color(0x33000000), // 20%
          blurRadius: 2,
          offset: Offset(0, 1),
        ),
      ];

  /// Level 2 — Raised card, hover state
  /// 0 4px 12px rgba(0,0,0,0.35), 0 2px 4px rgba(0,0,0,0.25)
  List<BoxShadow> get level2 => const [
        BoxShadow(
          color: Color(0x59000000), // 35%
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
        BoxShadow(
          color: Color(0x40000000), // 25%
          blurRadius: 4,
          offset: Offset(0, 2),
        ),
      ];

  /// Level 3 — Floating elements (dropdowns, popovers, bottom sheets)
  /// 0 8px 24px rgba(0,0,0,0.4), 0 4px 8px rgba(0,0,0,0.3)
  List<BoxShadow> get level3 => const [
        BoxShadow(
          color: Color(0x66000000), // 40%
          blurRadius: 24,
          offset: Offset(0, 8),
        ),
        BoxShadow(
          color: Color(0x4D000000), // 30%
          blurRadius: 8,
          offset: Offset(0, 4),
        ),
      ];

  /// Level 4 — Modal dialogs, full-screen overlays
  /// 0 16px 48px rgba(0,0,0,0.5), 0 8px 16px rgba(0,0,0,0.35)
  List<BoxShadow> get level4 => const [
        BoxShadow(
          color: Color(0x80000000), // 50%
          blurRadius: 48,
          offset: Offset(0, 16),
        ),
        BoxShadow(
          color: Color(0x59000000), // 35%
          blurRadius: 16,
          offset: Offset(0, 8),
        ),
      ];

  /// Level 5 — Toasts, snackbars, critical overlays
  /// 0 20px 60px rgba(0,0,0,0.55), 0 10px 20px rgba(0,0,0,0.4)
  List<BoxShadow> get level5 => const [
        BoxShadow(
          color: Color(0x8C000000), // 55%
          blurRadius: 60,
          offset: Offset(0, 20),
        ),
        BoxShadow(
          color: Color(0x66000000), // 40%
          blurRadius: 20,
          offset: Offset(0, 10),
        ),
      ];

  // ════════════════════════════════════════════════════════════════════════════
  // SPECIALIZED SHADOWS
  // ════════════════════════════════════════════════════════════════════════════
  /// Bottom navigation bar — subtle top shadow
  List<BoxShadow> get bottomNav => const [
        BoxShadow(
          color: Color(0x33000000), // 20%
          blurRadius: 20,
          offset: Offset(0, -4),
        ),
      ];

  /// Mini player — elevated above content
  List<BoxShadow> get miniPlayer => const [
        BoxShadow(
          color: Color(0x4D000000), // 30%
          blurRadius: 16,
          offset: Offset(0, -4),
        ),
      ];

  /// Floating action button
  List<BoxShadow> get fab => const [
        BoxShadow(
          color: Color(0x4D000000), // 30%
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
        BoxShadow(
          color: Color(0x33000000), // 20%
          blurRadius: 4,
          offset: Offset(0, 2),
        ),
      ];

  /// Avatar ring (subtle depth)
  List<BoxShadow> get avatarRing => const [
        BoxShadow(
          color: Color(0x2E000000), // 18%
          spreadRadius: 2,
          blurRadius: 0,
          offset: Offset(0, 0),
        ),
      ];

  /// Player artwork — dramatic but neutral
  List<BoxShadow> get artwork => const [
        BoxShadow(
          color: Color(0x59000000), // 35%
          blurRadius: 64,
          offset: Offset(0, 24),
        ),
      ];

  /// Hero carousel card
  List<BoxShadow> get heroCard => const [
        BoxShadow(
          color: Color(0x4D000000), // 30%
          blurRadius: 32,
          offset: Offset(0, 12),
        ),
      ];

  // ════════════════════════════════════════════════════════════════════════════
  // BORDER-BASED ELEVATION (Dark Mode Alternative)
  // ════════════════════════════════════════════════════════════════════════════
  /// Use hairline border instead of shadow for flat cards
  Border get hairlineBorder => Border.all(
        color: const ColorTokens().hairline,
        width: 0.5,
      );

  /// Subtle border for elevated cards
  Border get subtleBorder => Border.all(
        color: const ColorTokens().divider,
        width: 1,
      );

  /// Focus ring border
  Border get focusBorder => Border.all(
        color: const ColorTokens().borderFocus,
        width: 2,
      );
}