import 'package:flutter/material.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// EcoCast Design Tokens — the ONE source of truth for every UI color.
///
/// Identity: deep evergreen (primary) + warm amber (accent) on warm
/// charcoal surfaces. Flat color only — no gradients anywhere in the app.
///
/// Every surface, text, and border token resolves to a light or dark value
/// depending on the app-wide brightness (set once by the root widget via
/// [setBrightness]). Accent colors stay constant — they read correctly on
/// both modes.
///
/// Dark mode is deliberately designed (warm charcoal steps, never pure
/// black); light mode uses warm off-white surfaces, never a white canvas.
/// ═══════════════════════════════════════════════════════════════════════

// File-scope mutable brightness state — kept OUTSIDE the class so every
// static const member inside AppColors remains a valid compile-time
// constant expression (required by hundreds of const usages).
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

    /// Primary brand — Audiomack-inspired signal orange.
    static const Color evergreen = Color(0xFFFFA800);

  /// Brighter evergreen for dark-mode primary surfaces and tinted text.
    static const Color evergreenBright = Color(0xFFFFB52E);

  /// Soft evergreen tint (chips, selected states, icon wells).
    static const Color evergreenSoft = Color(0x1AFFA800);

  /// Primary accent — warm amber. CTAs, play controls, selection.
    static const Color amber = Color(0xFFFFA800);

  /// Deep amber for text-on-light where amber alone lacks contrast.
    static const Color amberDeep = Color(0xFFE58F00);

  /// Soft amber tint (selected chips, highlight fills).
    static const Color amberSoft = Color(0x26FFA800);

  /// Hairline border on amber-tinted chips.
    static const Color amberLine = Color(0x40FFA800);

  /// Live/status — saturated signal red.
  static const Color red = Color(0xFFEF4444);
  static const Color redDark = Color(0xFFB91C1C);

  /// Legacy alias — the old purple primary name now resolves to evergreen
  /// so every historical call site keeps compiling and renders on-brand.
  static const Color purple = evergreen;
    static const Color purpleLight = Color(0xFFFFB52E);
  static const Color purpleDark = evergreen;

  /// Legacy alias — the old golden accent now resolves to amber.
  static const Color eco = amber;
  static const Color ecoDark = amberDeep;
  static const Color ecoLight = Color(0xFFFBBF24);

  /// Legacy alias — secondary CTA / highlight (soft evergreen).
  static const Color accent = evergreen;
  static const Color accentSoft = evergreenSoft;
  static const Color accentLine = Color(0x400D5E2F);

  /// Functional accents (const — work on both light and dark).
  static const Color gold = Color(0xFFFBBF24);
  static const Color orange = Color(0xFFF97316);
  static const Color rose = Color(0xFFFB7185);
  static const Color sky = Color(0xFF38BDF8);
  static const Color violet = Color(0xFF8B5CF6);
  static const Color indigo = Color(0xFF6366F1);
  static const Color emerald = Color(0xFF10B981);
  static const Color blue = Color(0xFF60A5FA);
  static const Color green = Color(0xFF22C55E);
  static const Color coral = Color(0xFFF87171);
  static const Color coralHot = Color(0xFFEF4444);

  // ════════════════════════════════════════════════════════════════════
  //  SURFACES  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Primary scaffold background.
  /// Light: warm off-white #F8F7F4  Dark: warm charcoal #0F0F12
  static Color get background =>
      _appLightMode ? const Color(0xFFF7F7F7) : const Color(0xFF0B0B0B);

  /// Card / surface background.
  /// Light: white  Dark: #1A1A1F
  static Color get surface =>
      _appLightMode ? const Color(0xFFFFFFFF) : const Color(0xFF151515);

  /// Elevated surface (cards, sheets, dialogs).
  /// Light: white  Dark: #242429
  static Color get surfaceElevated =>
      _appLightMode ? const Color(0xFFFFFFFF) : const Color(0xFF1D1D1D);

  /// Subtle surface (section backgrounds, input fills).
  /// Light: #F0EFEB  Dark: #1E1E23
  static Color get surfaceSubtle =>
      _appLightMode ? const Color(0xFFF0F0F0) : const Color(0xFF1A1A1A);

  /// Hover / pressed surface.
  /// Light: black@5%  Dark: white@7%
  static Color get surfaceHover =>
      _appLightMode ? const Color(0x0D000000) : const Color(0x12FFFFFF);

  /// Soft surface (chips, badges).
  /// Light: black@4%  Dark: white@5%
  static Color get surfaceSoft =>
      _appLightMode ? const Color(0x0A000000) : const Color(0x0DFFFFFF);

  /// Container fill (inputs, chips).
  /// Light: #F0EFEB  Dark: white@6%
  static Color get containerFill =>
      _appLightMode ? const Color(0xFFF0EFEB) : const Color(0x0FFFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  BORDERS  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Standard card/input border.
  /// Light: #E2E0D8  Dark: #2E2E35
  static Color get border =>
      _appLightMode ? const Color(0xFFE0E0E0) : const Color(0xFF292929);

  /// Card border — softer than [border].
  /// Light: black@6%  Dark: white@8%
  static Color get cardBorder =>
      _appLightMode ? const Color(0x0F000000) : const Color(0x14FFFFFF);

  /// Subtle divider / hairline.
  /// Light: black@7%  Dark: white@5%
  static Color get divider =>
      _appLightMode ? const Color(0x12000000) : const Color(0x0DFFFFFF);

  /// Row separator within cards.
  /// Light: black@5%  Dark: white@5%
  static Color get rowSeparator =>
      _appLightMode ? const Color(0x0D000000) : const Color(0x0DFFFFFF);

  // ════════════════════════════════════════════════════════════════════
  //  TEXT  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Primary text (headings, body).
  /// Light: #18181B  Dark: #F4F4F5 (warm off-white, never pure white)
  static Color get textPrimary =>
      _appLightMode ? const Color(0xFF151515) : const Color(0xFFF7F7F7);

  /// Secondary text (descriptions, subtitles).
  /// Light: #52525B  Dark: #A1A1AA
  static Color get textSecondary =>
      _appLightMode ? const Color(0xFF5F5F5F) : const Color(0xFFB1B1B1);

  /// Tertiary text (metadata, timestamps).
  /// Light: #71717A  Dark: #71717A
  static Color get textTertiary =>
      _appLightMode ? const Color(0xFF777777) : const Color(0xFF858585);

  /// Dim text (placeholders, disabled).
  /// Light: #A1A1AA  Dark: #52525B
  static Color get textDim =>
      _appLightMode ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);

  /// Faint text (very muted labels).
  /// Light: #D4D4D8  Dark: #3F3F46
  static Color get textFaint =>
      _appLightMode ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46);

  // ════════════════════════════════════════════════════════════════════
  //  INPUTS / CHIPS  (brightness-aware)
  // ════════════════════════════════════════════════════════════════════

  /// Text field fill.
  /// Light: #F0EFEB  Dark: white@6%
  static Color get inputFill =>
      _appLightMode ? const Color(0xFFF0EFEB) : const Color(0x0FFFFFFF);

  /// Chip background (unselected).
  /// Light: #F0EFEB  Dark: white@6%
  static Color get chip =>
      _appLightMode ? const Color(0xFFF0EFEB) : const Color(0x0FFFFFFF);

  /// Chip background (selected) — soft evergreen tint.
  static Color get chipActive =>
      _appLightMode ? const Color(0x1A0D5E2F) : const Color(0x3334D399);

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

  /// Card scrim over artwork (constant — scrims must work over any image).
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
  /// Light: white  Dark: #1A1A1F
  static Color get navBarBackground =>
      _appLightMode ? const Color(0xFFFFFFFF) : const Color(0xFF111111);

  /// Inactive nav icon/label.
  /// Light: #71717A  Dark: #52525B
  static Color get navInactive =>
      _appLightMode ? const Color(0xFF777777) : const Color(0xFFB0B0B0);

  /// Active nav capsule (selected tab) — evergreen tint.
  /// Light: evergreen@10%  Dark: white@10%
  static Color get navCapsule =>
      _appLightMode ? const Color(0x1AFFA800) : const Color(0x1AFFA800);

  /// Nav capsule border.
  /// Light: evergreen@20%  Dark: white@15%
  static Color get navCapsuleBorder =>
      _appLightMode ? const Color(0x33FFA800) : const Color(0x33FFA800);

  // ════════════════════════════════════════════════════════════════════
  //  GLASS / BLUR  (brightness-aware — legacy glass tokens now resolve to
  //  flat surface tints; the blur recipes themselves are unused)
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
  /// Light: #F0EFEB  Dark: #1A1A1F
  static Color get miniPlayerBg =>
      _appLightMode ? const Color(0xFFF0F0F0) : const Color(0xFF1A1A1A);

  // ════════════════════════════════════════════════════════════════════
  //  LEGACY TOKENS  (preserved so every existing call site keeps working;
  //  each now maps to the new palette)
  // ════════════════════════════════════════════════════════════════════

  /// Legacy dark frame — maps to [background] in dark mode.
  static Color get darkFrame => _appLightMode ? lightFrame : background;
  static Color get darkBackground => _appLightMode ? lightBackground : background;
  static Color get darkSurface => _appLightMode ? lightSurface : surface;
  static Color get darkCard => _appLightMode ? lightSurface : const Color(0xFF1A1A1F);
  static Color get darkCardAlt => _appLightMode ? lightSection : const Color(0xFF242429);
  static Color get darkSurfaceSoft => _appLightMode ? lightSection : const Color(0x0DFFFFFF);
  static Color get darkImagePlaceholder => _appLightMode ? imagePlaceholder : const Color(0xFF1E1E23);

    static Color get lightFrame => const Color(0xFFF7F7F7);
    static Color get lightBackground => const Color(0xFFF7F7F7);
    static Color get lightBackgroundAlt => const Color(0xFFF0F0F0);
    static Color get lightSection => const Color(0xFFF0F0F0);
  static Color get lightSurface => const Color(0xFFFFFFFF);
  static Color get toggleTrack => const Color(0xFFD4D4D8);
  static Color get imagePlaceholder => const Color(0xFFE4E4E7);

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
  static Color get glassSheetBackground => surfaceElevated;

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
  static Color get zinc300 => textSecondary;
  static Color get zinc400 => textSecondary;
  static Color get zinc500 => textTertiary;
  static Color get zinc600 => textDim;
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
