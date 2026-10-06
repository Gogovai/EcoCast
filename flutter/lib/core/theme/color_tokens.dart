/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Color Tokens — Semantic Color System
///
/// DARK MODE ONLY — No light mode tokens.
/// Every color has a clear semantic purpose and sufficient contrast (WCAG AA+).
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';

/// EcoCast Brand Identity
/// Primary: Deep Emerald Green — trust, growth, audio/live energy
/// Accent: Warm Amber — highlights, CTAs, live indicators
abstract final class _Brand {
  static const Color primary = Color(0xFF006B3F);      // Deep Emerald
  static const Color primaryLight = Color(0xFF10B981); // Emerald 500
  static const Color primaryDark = Color(0xFF004D2F);  // Darker Emerald

  static const Color accent = Color(0xFFFFB800);       // Warm Amber
  static const Color accentLight = Color(0xFFFFD04D);  // Lighter Amber
  static const Color accentDark = Color(0xFFCC9300);   // Darker Amber

  /// Foreground on brand colors — near-black for contrast on bright accents
  static const Color onPrimary = Color(0xFF0A1F12);
  static const Color onAccent = Color(0xFF1A1A0A);
}

/// Semantic Color Roles — Every UI color maps to a token here
class ColorTokens {
  const ColorTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // BRAND / PRIMARY / ACCENT
  // ════════════════════════════════════════════════════════════════════════════
  Color get primary => _Brand.primary;
  Color get primaryLight => _Brand.primaryLight;
  Color get primaryDark => _Brand.primaryDark;
  Color get onPrimary => _Brand.onPrimary;

  Color get accent => _Brand.accent;
  Color get accentLight => _Brand.accentLight;
  Color get accentDark => _Brand.accentDark;
  Color get onAccent => _Brand.onAccent;

  // Secondary brand (for variety in illustrations, empty states)
  Color get secondary => const Color(0xFF6366F1);      // Indigo
  Color get secondaryLight => const Color(0xFF818CF8);
  Color get onSecondary => Colors.white;

  // ════════════════════════════════════════════════════════════════════════════
  // SURFACE HIERARCHY (Dark Mode)
  // ════════════════════════════════════════════════════════════════════════════
  /// #0D0D12 — App background, deepest layer
  Color get background => const Color(0xFF0D0D12);

  /// #14141C — Cards, sheets, elevated panels
  Color get surface => const Color(0xFF14141C);

  /// #1A1A26 — Elevated above surface (modals, dropdowns, popovers)
  Color get surfaceElevated => const Color(0xFF1A1A26);

  /// #1E1E2E — Input fills, inactive chips, subtle containers
  Color get surfaceSubtle => const Color(0xFF1E1E2E);

  /// White@8% — Hover states on surfaces
  Color get surfaceHover => const Color(0x14FFFFFF);

  /// White@5% — Pressed/active states
  Color get surfacePressed => const Color(0x0DFFFFFF);

  /// White@6% — Container fills
  Color get containerFill => const Color(0x0FFFFFFF);

  // ════════════════════════════════════════════════════════════════════════════
  // BORDERS & DIVIDERS
  // ════════════════════════════════════════════════════════════════════════════
  /// #2A2A3A — Standard borders, cards, inputs
  Color get border => const Color(0xFF2A2A3A);

  /// White@8% — Hairline dividers, list separators
  Color get divider => const Color(0x14FFFFFF);

  /// White@15% — Translucent separators on dark surfaces
  Color get hairline => const Color(0x26FFFFFF);

  /// Primary color @20% — Focus rings, active borders
  Color get borderFocus => _Brand.primaryLight.withValues(alpha: 0.2);

  // ════════════════════════════════════════════════════════════════════════════
  // TEXT HIERARCHY
  // ════════════════════════════════════════════════════════════════════════════
  Color get textPrimary => const Color(0xFFFFFFFF);      // #FFFFFF — Primary content
  Color get textSecondary => const Color(0xFFB0B0B8);    // #B0B0B8 — Secondary content
  Color get textTertiary => const Color(0xFF80808A);     // #80808A — Metadata, captions
  Color get textQuaternary => const Color(0xFF5A5A64);   // #5A5A64 — Disabled, placeholders
  Color get textInverse => const Color(0xFF0D0D12);      // On colored backgrounds

  // ════════════════════════════════════════════════════════════════════════════
  // STATUS / FEEDBACK
  // ════════════════════════════════════════════════════════════════════════════
  Color get success => const Color(0xFF10B981);          // Emerald 500
  Color get successLight => const Color(0xFF34D399);
  Color get successDark => const Color(0xFF059669);
  Color get onSuccess => Colors.white;

  Color get warning => const Color(0xFFF59E0B);          // Amber 500
  Color get warningLight => const Color(0xFFFBBF24);
  Color get warningDark => const Color(0xFFD97706);
  Color get onWarning => const Color(0xFF1A1A0A);

  Color get error => const Color(0xFFEF4444);            // Red 500
  Color get errorLight => const Color(0xFFF87171);
  Color get errorDark => const Color(0xFFDC2626);
  Color get onError => Colors.white;

  Color get info => const Color(0xFF3B82F6);             // Blue 500
  Color get infoLight => const Color(0xFF60A5FA);
  Color get infoDark => const Color(0xFF2563EB);
  Color get onInfo => Colors.white;

  // ════════════════════════════════════════════════════════════════════════════
  // INTERACTIVE STATES
  // ════════════════════════════════════════════════════════════════════════════
  Color get interactivePrimary => _Brand.primary;        // Primary buttons, links
  Color get interactivePrimaryHover => _Brand.primaryLight;
  Color get interactivePrimaryPressed => _Brand.primaryDark;

  Color get interactiveSecondary => _Brand.accent;       // Secondary CTAs
  Color get interactiveSecondaryHover => _Brand.accentLight;
  Color get interactiveSecondaryPressed => _Brand.accentDark;

  Color get interactiveTertiary => surfaceElevated;      // Ghost/outline buttons
  Color get interactiveTertiaryHover => surfaceHover;
  Color get interactiveTertiaryPressed => surfacePressed;

  Color get interactiveDestructive => error;             // Delete, remove actions
  Color get interactiveDestructiveHover => errorLight;
  Color get interactiveDestructivePressed => errorDark;

  Color get disabled => const Color(0xFF3A3A44);         // Disabled controls
  Color get disabledText => const Color(0xFF5A5A64);

  // ════════════════════════════════════════════════════════════════════════════
  // OVERLAYS & SCRIMS
  // ════════════════════════════════════════════════════════════════════════════
  Color get scrim => const Color(0xBF000000);            // Modal backdrop
  Color get scrimLight => const Color(0x99000000);       // Lighter backdrop
  Color get imageOverlay => const Color(0x40000000);     // Over artwork

  // ════════════════════════════════════════════════════════════════════════════
  // ON-IMAGE TEXT (Always readable over artwork)
  // ════════════════════════════════════════════════════════════════════════════
  Color get onImagePrimary => Colors.white;
  Color get onImageSecondary => const Color(0xFFB0B0B8);
  Color get onImageTertiary => const Color(0xFF80808A);

  // ════════════════════════════════════════════════════════════════════════════
  // LIVE ROOM SPECIFIC
  // ════════════════════════════════════════════════════════════════════════════
  Color get liveRed => const Color(0xFFFF3B30);          // Live indicator
  Color get liveRedPulse => const Color(0xFFFF3B30).withValues(alpha: 0.3);
  Color get liveRoomScrim => const Color(0x66000000);    // Over cover art

  // ════════════════════════════════════════════════════════════════════════════
  // BOTTOM NAV / MINI PLAYER
  // ════════════════════════════════════════════════════════════════════════════
  Color get navBarBackground => background;
  Color get navInactive => textSecondary;
  Color get navActive => _Brand.primaryLight;
  Color get navCapsule => _Brand.primaryLight.withValues(alpha: 0.1);
  Color get navCapsuleBorder => _Brand.primaryLight.withValues(alpha: 0.2);

  Color get miniPlayerBg => surface;
}