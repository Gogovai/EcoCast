import 'package:flutter/material.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// EcoCast Design Tokens — the ONE source of truth for every UI color.
///
/// Every surface, text, and border token resolves to a light or dark value
/// depending on the app-wide brightness (set once by the root widget via
/// [setBrightness]). Accent colors (purple, red, gold…) stay constant —
/// they read correctly on both modes.
///
/// Named to match the Gemini audit recommendations where applicable.
/// ═══════════════════════════════════════════════════════════════════════

// File-scope mutable brightness state — kept OUTSIDE the class so every
// static const member inside AppColors remains a valid compile-time
// constant expression (required by ~95 const usages across the codebase).
bool _appLightMode = false;

abstract final class AppColors {
  /// Whether the app is currently rendering the light palette.
  static bool get isLight => _appLightMode;

  /// Called by the root app whenever the effective theme brightness changes
  /// (Light / Dark / System), so every static reference resolves correctly
  /// without threading BuildContext through hundreds of call sites.
  static void setBrightness(Brightness brightness) {
    _appLightMode = brightness == Brightness.light;
  }

  // ════════════════════════════════════════════════════════════════════
  //  BRAND / ACCENT  (const — identical in both modes)
  // ════════════════════════════════════════════════════════════════════

  /// Primary brand — Gemini spec #6A1B9A.
  static const Color purple = Color(0xFF6A1B9A);
  static const Color purpleLight = Color(0xFF9C4DCC);
  static const Color purpleDark = Color(0xFF4A148C);

  /// EcoCast golden-yellow accent (podcast/creator brand).
  static const Color eco = Color(0xFFFFC400);
  static const Color ecoDark = Color(0xFFE6A800);
  static const Color ecoLight = Color(0xFFFFDA5A);

  /// Gemini spec accent #AB47BC — secondary CTA / highlight.
  static const Color accent = Color(0xFFAB47BC);
  static const Color accentSoft = Color(0x1FAB47BC);
  static const Color accentLine = Color(0x4DAB47BC);

  /// Live/status — Gemini spec #FF1744.
  static const Color red = Color(0xFFFF1744);
  static const Color redDark = Color(0xFFD50000);
  static const Color coral = Color(0xFFFF5E5E);
  static const Color coralHot = Color(0xFFFF3B3B);

  /// Functional accents (const — work on both light and dark).
  static const Color gold = Color(0xFFFFD700);
  static const Color orange = Color(0xFFFF8C00);
  static const Color rose = Color(0xFFFF6B8A);
  static const Color sky = Color(0xFF4FC3F7);
  static const Color violet = Color(0xFF7C4DFF);
  static const Color indigo = Color(0xFF6366F1);
  static const Color amber = Color(0xFFF59E0B);
  static const Color emerald = Color(0xFF10B981);
  static const Color blue = Color(0xFF60A5FA);
  static const Color green = Color(0xFF22C55E);

  // ════════════════════════════════════════════════════════════════════
  //  SURFACES  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Primary scaffold background.
  /// Light: #F8F9FA  Dark: #121212
  static Color get background =>
      _appLightMode ? const Color(0xFFF8F9FA) : const Color(0xFF121212);

  /// Card / surface background.
  /// Light: #FFFFFF  Dark: #1E1E1E
  static Color get surface =>
      _appLightMode ? const Color(0xFFFFFFFF) : const Color(0xFF1E1E1E);

  /// Elevated surface (cards, sheets, dialogs).
  /// Light: #FFFFFF  Dark: #2C2C2C
  static Color get surfaceElevated =>
      _appLightMode ? const Color(0xFFFFFFFF) : const Color(0xFF2C2C2C);

  /// Subtle surface (section backgrounds, input fills).
  /// Light: #F0F0F4  Dark: #1E1E1E
  static Color get surfaceSubtle =>
      _appLightMode ? const Color(0xFFF0F0F4) : const Color(0xFF1E1E1E);

  /// Hover / pressed surface.
  /// Light: black@6%  Dark: white@8%
  static Color get surfaceHover =>
      _appLightMode ? const Color(0x0F000000) : const Color(0x14FFFFFF);

  /// Soft surface (chips, badges).
  /// Light: black@4%  Dark: white@5%
  static Color get surfaceSoft =>
      _appLightMode ? const Color(0x0A000000) : const Color(0x0DFFFFFF);

  /// Container fill (inputs, chips).
  /// Light: #F0F0F4  Dark: white@6%
  static Color get containerFill =>
      _appLightMode ? const Color(0xFFF0F0F4) : const Color(0x0FFFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  BORDERS  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Standard card/input border.
  /// Light: #E0E0E0  Dark: #2C2C2C
  static Color get border =>
      _appLightMode ? const Color(0xFFE0E0E0) : const Color(0xFF2C2C2C);

  /// Card border — slightly softer than [border].
  /// Light: black@7%  Dark: white@9%
  static Color get cardBorder =>
      _appLightMode ? const Color(0x12000000) : const Color(0x17FFFFFF);

  /// Subtle divider / hairline.
  /// Light: black@8%  Dark: white@6%
  static Color get divider =>
      _appLightMode ? const Color(0x14000000) : const Color(0x0FFFFFFF);

  /// Row separator within cards.
  /// Light: black@5%  Dark: white@6%
  static Color get rowSeparator =>
      _appLightMode ? const Color(0x0D000000) : const Color(0x0FFFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  TEXT  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Primary text (headings, body).
  /// Light: #121212  Dark: #FFFFFF
  static Color get textPrimary =>
      _appLightMode ? const Color(0xFF121212) : const Color(0xFFFFFFFF);

  /// Secondary text (descriptions, subtitles).
  /// Light: #616161  Dark: #B0BEC5
  static Color get textSecondary =>
      _appLightMode ? const Color(0xFF616161) : const Color(0xFFB0BEC5);

  /// Tertiary text (metadata, timestamps).
  /// Light: #7A7A85  Dark: #888888
  static Color get textTertiary =>
      _appLightMode ? const Color(0xFF7A7A85) : const Color(0xFF888888);

  /// Dim text (placeholders, disabled).
  /// Light: #9A9AA5  Dark: #666666
  static Color get textDim =>
      _appLightMode ? const Color(0xFF9A9AA5) : const Color(0xFF666666);

  /// Faint text (very muted labels).
  /// Light: #AEAEB8  Dark: #555555
  static Color get textFaint =>
      _appLightMode ? const Color(0xFFAEAEB8) : const Color(0xFF555555);

  // ════════════════════════════════════════════════════════════════════
  //  INPUTS / CHIPS  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Text field fill.
  /// Light: #F0F0F4  Dark: white@6%
  static Color get inputFill =>
      _appLightMode ? const Color(0xFFF0F0F4) : const Color(0x0FFFFFFF);

  /// Chip background (unselected).
  /// Light: #F0F0F4  Dark: white@6%
  static Color get chip =>
      _appLightMode ? const Color(0xFFF0F0F4) : const Color(0x0FFFFFFF);

  /// Chip background (selected).
  /// Light: purple@12%  Dark: purple@20%
  static Color get chipActive =>
      _appLightMode ? const Color(0x1F8B5CF6) : const Color(0x338B5CF6);

  /// Filter pill background.
  /// Light: black@4%  Dark: white@5%
  static Color get pill =>
      _appLightMode ? const Color(0x0A000000) : const Color(0x0DFFFFFF);

  /// Filter pill border.
  /// Light: black@8%  Dark: white@10%
  static Color get pillBorder =>
      _appLightMode ? const Color(0x14000000) : const Color(0x1AFFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  OVERLAY / SCRIM  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Dialog / modal barrier.
  /// Light: black@40%  Dark: black@60%
  static Color get barrier =>
      _appLightMode ? const Color(0x66000000) : const Color(0x99000000);

  /// Card scrim over artwork.
  /// Light: black@75% bottom → transparent  Dark: same
  static const Color scrim = Color(0xBF000000);

  /// Image overlay (light shadow over images).
  /// Light: black@4%  Dark: black@25%
  static Color get imageOverlay =>
      _appLightMode ? const Color(0x0A000000) : const Color(0x40000000);

  // ════════════════════════════════════════════════════════════════════
  //  ON-IMAGE TEXT  (const — always white for readability over artwork)
  // ════════════════════════════════════════════════════════════════════

  static const Color onImage = Colors.white;
  static const Color onImageSecondary = Color(0xBFFFFFFF);
  static const Color onImageTertiary = Color(0x80FFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  BOTTOM NAV  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Bottom nav bar background.
  /// Light: #FFFFFF  Dark: #1E1E1E
  static Color get navBarBackground =>
      _appLightMode ? const Color(0xFFFFFFFF) : const Color(0xFF1E1E1E);

  /// Inactive nav icon/label.
  /// Light: #9E9EA8  Dark: #8A8A8A
  static Color get navInactive =>
      _appLightMode ? const Color(0xFF9E9EA8) : const Color(0xFF8A8A8A);

  /// Active nav capsule (selected tab).
  /// Light: purple@10%  Dark: white@10%
  static Color get navCapsule =>
      _appLightMode ? const Color(0x1A6A1B9A) : const Color(0x1AFFFFFF);

  /// Nav capsule border.
  /// Light: purple@20%  Dark: white@15%
  static Color get navCapsuleBorder =>
      _appLightMode ? const Color(0x336A1B9A) : const Color(0x26FFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  GLASS / BLUR  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Glass background (card glass effect).
  /// Light: black@5%  Dark: white@7%
  static Color get glassBg =>
      _appLightMode ? const Color(0x0D000000) : const Color(0x12FFFFFF);

  /// Glass border.
  /// Light: black@10%  Dark: white@10%
  static Color get glassBorder =>
      _appLightMode ? const Color(0x1A000000) : const Color(0x1AFFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  MINI PLAYER  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Mini player background.
  /// Light: #F0F0F4  Dark: #121216
  static Color get miniPlayerBg =>
      _appLightMode ? const Color(0xFFF0F0F4) : const Color(0xFF121216);

  // ════════════════════════════════════════════════════════════════════
  //  DARK-ONLY LEGACY TOKENS  (preserved for existing feature pages)
  // ════════════════════════════════════════════════════════════════════

  /// Legacy Audiomack dark frame — now maps to [background] in dark mode.
  static Color get darkFrame => _appLightMode ? lightFrame : background;
  static Color get darkBackground => _appLightMode ? lightBackground : background;
  static Color get darkSurface => _appLightMode ? lightSurface : surface;
  static Color get darkCard => _appLightMode ? lightSurface : const Color(0xFF1A1A1A);
  static Color get darkCardAlt => _appLightMode ? lightSection : const Color(0xFF242424);
  static Color get darkSurfaceSoft => _appLightMode ? lightSection : const Color(0x0DFFFFFF);
  static Color get darkImagePlaceholder => _appLightMode ? imagePlaceholder : const Color(0xFF131313);

  static Color get lightFrame => const Color(0xFFF5F5F8);
  static Color get lightBackground => const Color(0xFFF5F5F8);
  static Color get lightBackgroundAlt => const Color(0xFFEFEFF3);
  static Color get lightSection => const Color(0xFFF0F0F4);
  static Color get lightSurface => const Color(0xFFFFFFFF);
  static Color get toggleTrack => const Color(0xFFD4D4D9);
  static Color get imagePlaceholder => const Color(0xFFE2E2EA);

  // Legacy text tokens — now map to the brightness-aware set.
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

  // Legacy glass tokens — now map to brightness-aware set.
  static Color get glassLightBackground => glassBg;
  static Color get glassDarkBackground => glassBg;
  static Color get glassNavLightBackground => glassBg;
  static Color get glassNavDarkBackground => glassBg;
  static Color get glassSheetBackground => glassBg;

  // Legacy nav tokens.
  static Color get navBarBg => navBarBackground;
  static Color get navCapsuleLightBackground => navCapsule;
  static Color get navCapsuleDarkBackground => navCapsule;
  static Color get navCapsuleLightBorder => navCapsuleBorder;
  static Color get navCapsuleDarkBorder => navCapsuleBorder;
  static Color get playCircleWhite => const Color(0xF2FFFFFF);
  static Color get navInactiveDark => navInactive;
  static Color get navInactiveLight => navInactive;

  // Legacy zinc scale — kept for backward compatibility with components
  // that reference them directly. Maps to the new semantic tokens.
  static Color get zinc300 => textTertiary;
  static Color get zinc400 => textSecondary;
  static Color get zinc500 => textDim;
  static Color get zinc600 => textFaint;
  static Color get zinc700 => border;
  static Color get zinc800 => border;
  static Color get zinc900 => surfaceSubtle;
}

/// Font families bundled with the app (Satoshi body / Cabinet Grotesk display).
class AppFonts {
  AppFonts._();

  static const String body = 'Satoshi';
  static const String display = 'CabinetGrotesk';
}
