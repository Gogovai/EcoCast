import 'package:flutter/material.dart';

/// Typography tokens extracted from the React source of truth
/// (inline `fontSize` / `fontWeight` / `letterSpacing` in `src/App.tsx`).
abstract final class AppTypography {
  /// Satoshi — the bundled body font. Cabinet Grotesk is used for display/
  /// hero headings where the project explicitly references [AppFonts.display].
  static const String fontFamily = 'Satoshi';

  // ── Size scale ─────────────────────────────────────────────────────
  /// Apple Large Title — the biggest in-screen heading.
  static const double largeTitle = 34;
  static const double display = 38; // splash wordmark
  static const double headlineL = 30; // auth welcome
  static const double headlineM = 28; // onboarding title
  static const double headlineS = 26; // screen titles
  static const double titleL = 24; // podcast detail title
  static const double titleM = 22; // profile/player/dashboard titles
  static const double titleS = 20; // hero card title
  static const double section = 20; // section headers (Apple Title3)
  static const double button = 16; // primary CTAs
  static const double bodyL = 15; // body / inputs
  static const double body = 14; // card titles / descriptions
  static const double cardTitle = 13; // card + row titles
  static const double meta = 12; // metadata / labels
  static const double caption = 11; // sub-metadata
  static const double micro = 10; // badges / live labels
  static const double label = 9; // nav labels

  // ── Letter spacing ─────────────────────────────────────────────────
  static const double trackingTight = -2;
  static const double trackingTightSmall = -0.8;
  static const double trackingWide = 0.5;
  static const double trackingWider = 1;
  static const double trackingWidest = 1.5;

  /// Builds the app text theme for a given palette (called per brightness).
  static TextTheme build({
    required Color primary,
    required Color secondary,
    required Color tertiary,
  }) {
    const family = fontFamily;
    TextStyle style(
      double size,
      FontWeight weight,
      double spacing,
      Color color, {
      double? height,
    }) =>
        TextStyle(
          fontFamily: family,
          fontSize: size,
          fontWeight: weight,
          letterSpacing: spacing,
          color: color,
          height: height,
        );

    return TextTheme(
      displayLarge: style(display, FontWeight.w800, trackingTight, primary),
      headlineLarge: style(headlineL, FontWeight.w800, -1.2, primary),
      headlineMedium: style(headlineM, FontWeight.w800, -1, primary),
      headlineSmall: style(headlineS, FontWeight.w800, -1, primary),
      titleLarge: style(titleL, FontWeight.w800, trackingTightSmall, primary),
      titleMedium: style(titleM, FontWeight.w800, -0.5, primary),
      titleSmall: style(titleS, FontWeight.w800, -0.5, primary),
      bodyLarge: style(bodyL, FontWeight.w600, 0, secondary, height: 1.6),
      bodyMedium: style(body, FontWeight.w400, 0, secondary, height: 1.7),
      bodySmall: style(caption, FontWeight.w500, 0, tertiary),
      labelLarge: style(button, FontWeight.w700, 0, primary),
      labelMedium: style(cardTitle, FontWeight.w700, 0, primary),
      labelSmall: style(caption, FontWeight.w600, trackingWide, secondary),
    );
  }
}
