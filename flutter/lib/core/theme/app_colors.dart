import 'package:flutter/material.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// EcoCast Design Tokens — Podbean Live 2025 palette.
///
/// DARK-ONLY. There is no light mode: every brightness-aware token resolves
/// to its dark value unconditionally (the getters are kept so legacy call
/// sites keep compiling). Flat colors only — no gradients anywhere.
///
/// Palette source: `docs/PODBEAN_2025_FULL_ANALYSIS.md` §16.
///   • Background  #1A1A2E
///   • Surface     #16213E
///   • Accent      #1DB954 (Podbean green)
///   • Secondary   #FFD700 (gold)
///   • Divider     #2A2A3E
/// ═══════════════════════════════════════════════════════════════════════

abstract final class AppColors {
  // ════════════════════════════════════════════════════════════════════
  //  BRAND / ACCENT — Podbean green #1DB954
  // ════════════════════════════════════════════════════════════════════

  static const Color evergreen = Color(0xFF1DB954);
  static const Color evergreenBright = Color(0xFF1DB954);
  static const Color evergreenSoft = Color(0x1A1DB954);

  static const Color amber = Color(0xFF1DB954);
  static const Color amberDeep = Color(0xFF17A047);
  static const Color amberSoft = Color(0x261DB954);
  static const Color amberLine = Color(0x401DB954);

  // Legacy aliases
  static const Color purple = Color(0xFF1DB954);
  static const Color purpleLight = Color(0xFF1DB954);
  static const Color purpleDark = Color(0xFF1DB954);
  static const Color eco = Color(0xFF1DB954);
  static const Color ecoDark = Color(0xFF17A047);
  static const Color ecoLight = Color(0xFF1DB954);
  static const Color accent = Color(0xFF1DB954);
  static const Color accentSoft = Color(0x1A1DB954);
  static const Color accentLine = Color(0x401DB954);
  static const Color gold = Color(0xFFFFD700);
  static const Color orange = Color(0xFF1DB954);

  /// Foreground used on top of an accent (green/gold) fill — near-black so
  /// contrast stays high on the bright Podbean green. Replaces the old
  /// brown-on-amber `#231803`.
  static const Color onAccent = Color(0xFF0A1F12);

  // ════════════════════════════════════════════════════════════════════
  //  FUNCTIONAL COLORS
  // ════════════════════════════════════════════════════════════════════

  static const Color red = Color(0xFFEF4444);
  static const Color redDark = Color(0xFFB91C1C);
  static const Color coral = Color(0xFFF87171);
  static const Color coralHot = Color(0xFFEF4444);
  static const Color green = Color(0xFF4CAF50);
  static const Color sky = Color(0xFF38BDF8);
  static const Color violet = Color(0xFF8B5CF6);
  static const Color indigo = Color(0xFF6366F1);
  static const Color emerald = Color(0xFF10B981);
  static const Color blue = Color(0xFF60A5FA);
  static const Color rose = Color(0xFFFB7185);
  static const Color success = green;
  static const Color warning = gold;
  static const Color info = sky;

  // ════════════════════════════════════════════════════════════════════
  //  SURFACES — dark-only
  // ════════════════════════════════════════════════════════════════════

  /// #1A1A2E — app background
  static const Color background = Color(0xFF1A1A2E);

  /// #16213E — cards, elevated panels
  static const Color surface = Color(0xFF16213E);

  /// #16213E — elevated surfaces
  static const Color surfaceElevated = Color(0xFF16213E);

  /// #1E2A4A — input fills, inactive chips
  static const Color surfaceSubtle = Color(0xFF1E2A4A);

  /// White@7% — hover states
  static const Color surfaceHover = Color(0x12FFFFFF);

  /// White@5% — soft surfaces
  static const Color surfaceSoft = Color(0x0DFFFFFF);

  /// White@6% — container fills
  static const Color containerFill = Color(0x0FFFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  BORDERS — dark-only
  // ════════════════════════════════════════════════════════════════════

  /// #2A2A3E
  static const Color border = Color(0xFF2A2A3E);

  static const Color cardBorder = Color(0x14FFFFFF);

  /// #2A2A3E — dividers
  static const Color divider = Color(0xFF2A2A3E);

  static const Color rowSeparator = Color(0x0DFFFFFF);

  /// White@15% — translucent hairline borders / separators on dark surfaces
  /// (sheet headers, list dividers, inactive control tracks).
  static const Color hairline = Color(0x26FFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  TEXT — dark-only
  // ════════════════════════════════════════════════════════════════════

  /// #FFFFFF
  static const Color textPrimary = Color(0xFFFFFFFF);

  /// #A0A0A0
  static const Color textSecondary = Color(0xFFA0A0A0);

  /// #707070
  static const Color textTertiary = Color(0xFF707070);

  /// Dim text — #555555
  static const Color textDim = Color(0xFF555555);

  /// Faint text — #3A3A50
  static const Color textFaint = Color(0xFF3A3A50);

  // ════════════════════════════════════════════════════════════════════
  //  INPUTS / CHIPS
  // ════════════════════════════════════════════════════════════════════

  /// #1E2A4A — input fills
  static const Color inputFill = Color(0xFF1E2A4A);

  /// #1E2A4A — inactive chips
  static const Color chip = Color(0xFF1E2A4A);

  /// Active chip — green bg
  static const Color chipActive = Color(0xFF1DB954);

  /// Filter pill bg — #1E2A4A
  static const Color pill = Color(0xFF1E2A4A);

  /// Filter pill border — #33405C
  static const Color pillBorder = Color(0xFF33405C);

  // ════════════════════════════════════════════════════════════════════
  //  OVERLAY / SCRIM
  // ════════════════════════════════════════════════════════════════════

  static const Color barrier = Color(0x99000000);

  static const Color scrim = Color(0xBF000000);

  static const Color imageOverlay = Color(0x40000000);

  // ════════════════════════════════════════════════════════════════════
  //  ON-IMAGE TEXT (const — always white for readability over artwork)
  // ════════════════════════════════════════════════════════════════════

  static const Color onImage = Colors.white;
  static const Color onImageSecondary = Color(0xFFA0A0A0);
  static const Color onImageTertiary = Color(0xFF707070);

  // ════════════════════════════════════════════════════════════════════
  //  BOTTOM NAV
  // ════════════════════════════════════════════════════════════════════

  /// #1A1A2E
  static const Color navBarBackground = Color(0xFF1A1A2E);

  /// #FFFFFF (inactive is white, not gray)
  static const Color navInactive = Color(0xFFFFFFFF);

  static const Color navCapsule = Color(0x1A1DB954);

  static const Color navCapsuleBorder = Color(0x331DB954);

  // ════════════════════════════════════════════════════════════════════
  //  MINI PLAYER
  // ════════════════════════════════════════════════════════════════════

  /// #16213E
  static const Color miniPlayerBg = Color(0xFF16213E);

  // ══════════════════════════════════════════════════════════════
  //  LIVE ROOM
  // ══════════════════════════════════════════════════════════════

  /// Black@40% — readability scrim laid over the live-room cover artwork.
  static const Color liveRoomScrim = Color(0x66000000);

  // ════════════════════════════════════════════════════════════════════
  //  LEGACY ALIASES (backward compatibility — no new code should use)
  // ════════════════════════════════════════════════════════════════════

  static Color get darkFrame => background;
  static Color get darkBackground => background;
  static Color get darkSurface => surface;
  static Color get darkCard => surface;
  static Color get darkCardAlt => surfaceElevated;
  static Color get darkSurfaceSoft => surfaceSoft;
  static Color get darkImagePlaceholder => const Color(0xFF1E2A4A);

  static Color get lightFrame => const Color(0xFF1A1A2E);
  static Color get lightBackground => background;
  static Color get lightBackgroundAlt => surfaceSubtle;
  static Color get lightSection => surfaceSubtle;
  static Color get lightSurface => surface;
  static Color get toggleTrack => const Color(0xFF3A3A50);
  static Color get imagePlaceholder => const Color(0xFF1E2A4A);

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

class AppFonts {
  AppFonts._();
  static const String body = 'Satoshi';
  static const String display = 'CabinetGrotesk';
}
