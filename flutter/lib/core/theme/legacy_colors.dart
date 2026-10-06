/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Legacy Color Compatibility Layer
///
/// Maps old AppColors API to new DesignTokens system.
/// Allows gradual migration without breaking existing code.
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';
import 'design_tokens.dart';

/// Backward-compatible access to colors via old AppColors API.
/// NEW CODE SHOULD USE DesignTokens.colors or DesignTokens.semantic DIRECTLY.
abstract final class AppColors {
  // ════════════════════════════════════════════════════════════════════════════
  // BRAND / ACCENT — Podbean green #1DB954 → EcoCast Emerald #006B3F
  // ════════════════════════════════════════════════════════════════════════════

  static const Color evergreen = Color(0xFF006B3F);        // Was #1DB954
  static const Color evergreenBright = Color(0xFF10B981);  // Was #1DB954
  static const Color evergreenSoft = Color(0x1A006B3F);    // Was #1A1DB954

  static const Color amber = Color(0xFFFFB800);            // Was #1DB954
  static const Color amberDeep = Color(0xFFCC9300);        // Was #17A047
  static const Color amberSoft = Color(0x26FFB800);        // Was #261DB954
  static const Color amberLine = Color(0x40FFB800);        // Was #401DB954

  // Legacy aliases
  static const Color purple = Color(0xFF006B3F);
  static const Color purpleLight = Color(0xFF10B981);
  static const Color purpleDark = Color(0xFF004D2F);
  static const Color eco = Color(0xFF006B3F);
  static const Color ecoDark = Color(0xFF004D2F);
  static const Color ecoLight = Color(0xFF10B981);
  static const Color accent = Color(0xFF006B3F);
  static const Color accentSoft = Color(0x1A006B3F);
  static const Color accentLine = Color(0x40006B3F);
  static const Color gold = Color(0xFFFFB800);
  static const Color orange = Color(0xFF006B3F);

  /// Foreground used on top of an accent (green/gold) fill — near-black so
  /// contrast stays high on the bright EcoCast green.
  static const Color onAccent = Color(0xFF1A1A0A);

  // ════════════════════════════════════════════════════════════════════════════
  // FUNCTIONAL COLORS
  // ════════════════════════════════════════════════════════════════════════════

  static const Color red = Color(0xFFEF4444);
  static const Color redDark = Color(0xFFB91C1C);
  static const Color coral = Color(0xFFF87171);
  static const Color coralHot = Color(0xFFEF4444);
  static const Color green = Color(0xFF10B981);
  static const Color sky = Color(0xFF3B82F6);
  static const Color violet = Color(0xFF8B5CF6);
  static const Color indigo = Color(0xFF6366F1);
  static const Color emerald = Color(0xFF10B981);
  static const Color blue = Color(0xFF3B82F6);
  static const Color rose = Color(0xFFFB7185);

  // ════════════════════════════════════════════════════════════════════════════
  // SURFACES — dark-only
  // ════════════════════════════════════════════════════════════════════════════

  /// #0D0D12 — app background
  static const Color background = Color(0xFF0D0D12);

  /// #14141C — cards, elevated panels
  static const Color surface = Color(0xFF14141C);

  /// #1A1A26 — elevated surfaces
  static const Color surfaceElevated = Color(0xFF1A1A26);

  /// #1E1E2E — input fills, inactive chips
  static const Color surfaceSubtle = Color(0xFF1E1E2E);

  /// White@8% — hover states
  static const Color surfaceHover = Color(0x14FFFFFF);

  /// White@5% — soft surfaces
  static const Color surfaceSoft = Color(0x0DFFFFFF);

  /// White@6% — container fills
  static const Color containerFill = Color(0x0FFFFFFF);

  // ════════════════════════════════════════════════════════════════════════════
  // BORDERS — dark-only
  // ════════════════════════════════════════════════════════════════════════════

  /// #2A2A3A
  static const Color border = Color(0xFF2A2A3A);

  static const Color cardBorder = Color(0x14FFFFFF);

  /// #2A2A3A — dividers
  static const Color divider = Color(0xFF2A2A3A);

  static const Color rowSeparator = Color(0x0DFFFFFF);

  /// White@15% — translucent hairline borders / separators on dark surfaces
  /// (sheet headers, list dividers, inactive control tracks).
  static const Color hairline = Color(0x26FFFFFF);

  // ════════════════════════════════════════════════════════════════════════════
  // TEXT — dark-only
  // ════════════════════════════════════════════════════════════════════════════

  /// #FFFFFF
  static const Color textPrimary = Color(0xFFFFFFFF);

  /// #B0B0B8
  static const Color textSecondary = Color(0xFFB0B0B8);

  /// #80808A
  static const Color textTertiary = Color(0xFF80808A);

  /// Dim text — #5A5A64
  static const Color textDim = Color(0xFF5A5A64);

  /// Faint text — #3A3A44
  static const Color textFaint = Color(0xFF3A3A44);

  // ════════════════════════════════════════════════════════════════════════════
  // INPUTS / CHIPS
  // ════════════════════════════════════════════════════════════════════════════

  /// #1E1E2E — input fills
  static const Color inputFill = Color(0xFF1E1E2E);

  /// #1E1E2E — inactive chips
  static const Color chip = Color(0xFF1E1E2E);

  /// Active chip — green bg
  static const Color chipActive = Color(0xFF006B3F);

  /// Filter pill bg — #1E1E2E
  static const Color pill = Color(0xFF1E1E2E);

  /// Filter pill border — #33405C
  static const Color pillBorder = Color(0xFF33405C);

  // ════════════════════════════════════════════════════════════════════════════
  // OVERLAY / SCRIM
  // ════════════════════════════════════════════════════════════════════════════

  static const Color barrier = Color(0x99000000);

  static const Color scrim = Color(0xBF000000);

  static const Color imageOverlay = Color(0x40000000);

  // ════════════════════════════════════════════════════════════════════════════
  // ON-IMAGE TEXT (const — always white for readability over artwork)
  // ════════════════════════════════════════════════════════════════════════════

  static const Color onImage = Colors.white;
  static const Color onImageSecondary = Color(0xFFB0B0B8);
  static const Color onImageTertiary = Color(0xFF80808A);

  // ════════════════════════════════════════════════════════════════════════════
  // BOTTOM NAV
  // ════════════════════════════════════════════════════════════════════════════

  /// #0D0D12
  static const Color navBarBackground = Color(0xFF0D0D12);

  /// #B0B0B8 (inactive is white, not gray)
  static const Color navInactive = Color(0xFFB0B0B8);

  static const Color navCapsule = Color(0x1A10B981);

  static const Color navCapsuleBorder = Color(0x3310B981);

  // ════════════════════════════════════════════════════════════════════════════
  // MINI PLAYER
  // ════════════════════════════════════════════════════════════════════════════

  /// #14141C
  static const Color miniPlayerBg = Color(0xFF14141C);

  // ════════════════════════════════════════════════════════════════════════════
  // LIVE ROOM
  // ════════════════════════════════════════════════════════════════════════════

  /// Black@40% — readability scrim laid over the live-room cover artwork.
  static const Color liveRoomScrim = Color(0x66000000);

  // ════════════════════════════════════════════════════════════════════════════
  // LEGACY ALIASES (backward compatibility — no new code should use)
  // ════════════════════════════════════════════════════════════════════════════

  static Color get darkFrame => background;
  static Color get darkBackground => background;
  static Color get darkSurface => surface;
  static Color get darkCard => surface;
  static Color get darkCardAlt => surfaceElevated;
  static Color get darkSurfaceSoft => surfaceSoft;
  static Color get darkImagePlaceholder => const Color(0xFF1E1E2E);

  static Color get lightFrame => const Color(0xFF0D0D12);
  static Color get lightBackground => background;
  static Color get lightBackgroundAlt => surfaceSubtle;
  static Color get lightSection => surfaceSubtle;
  static Color get lightSurface => surface;
  static Color get toggleTrack => const Color(0xFF3A3A44);
  static Color get imagePlaceholder => const Color(0xFF1E1E2E);

  static Color get lightTextPrimary => textPrimary;
  static Color get lightTextSecondary => textSecondary;
  static Color get lightTextTertiary => textTertiary;
  static Color get lightTextDim => textDim;
  static Color get lightTextFaint => textFaint;
  static Color get lightTextExtra => textSecondary;

  static Color get darkTextPrimary => textPrimary;
  static Color get darkTextSecondary => textSecondary;
  static Color get darkTextTertiary => textTertiary;
  static Color get darkTextDim => textDim;
  static Color get darkTextIcon => textTertiary;
  static Color get darkTextIconSoft => textSecondary;

  static Color get glassLightBackground => surface;
  static Color get glassDarkBackground => surface;
  static Color get glassNavLightBackground => surface;
  static Color get glassNavDarkBackground => surface;
  static Color get glassSheetBackground => surfaceElevated;

  static Color get navBarBg => navBarBackground;
  static Color get navCapsuleLightBackground => navCapsule;
  static Color get navCapsuleDarkBackground => navCapsule;
  static Color get navCapsuleLightBorder => navCapsuleBorder;
  static Color get navCapsuleDarkBorder => navCapsuleBorder;
  static Color get playCircleWhite => const Color(0xF2FFFFFF);
  static Color get navInactiveDark => navInactive;
  static Color get navInactiveLight => navInactive;

  static Color get zinc300 => textSecondary;
  static Color get zinc400 => textSecondary;
  static Color get zinc500 => textTertiary;
  static Color get zinc600 => textDim;
  static Color get zinc700 => border;
  static Color get zinc800 => border;
  static Color get zinc900 => surfaceSubtle;
}