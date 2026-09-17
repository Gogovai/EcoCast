import 'package:flutter/material.dart';

/// Typography tokens used across EcoCast.
///
/// The scale is deliberately compact for an audio-first product: strong
/// hierarchy for titles, comfortable reading sizes for descriptions, and
/// enough minimum size for metadata to remain legible on small screens.
abstract final class AppTypography {
  static const String fontFamily = 'Satoshi';

  // ── Size scale ─────────────────────────────────────────────────────
  static const double largeTitle = 34;
  static const double display = 38;
  static const double headlineL = 30;
  static const double headlineM = 28;
  static const double headlineS = 26;
  static const double titleL = 24;
  static const double titleM = 22;
  static const double titleS = 20;
  static const double section = 20;
  static const double button = 16;
  static const double bodyL = 15;
  static const double body = 14;
  static const double cardTitle = 13;
  static const double meta = 12;
  static const double caption = 11;
  static const double micro = 10;
  static const double label = 10;

  // ── Letter spacing ─────────────────────────────────────────────────
  static const double trackingTight = -2;
  static const double trackingTightSmall = -0.8;
  static const double trackingWide = 0.5;
  static const double trackingWider = 1;
  static const double trackingWidest = 1.5;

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
      bodyLarge: style(bodyL, FontWeight.w600, 0, secondary, height: 1.55),
      bodyMedium: style(body, FontWeight.w400, 0, secondary, height: 1.6),
      bodySmall: style(caption, FontWeight.w500, 0, tertiary, height: 1.4),
      labelLarge: style(button, FontWeight.w700, 0, primary),
      labelMedium: style(cardTitle, FontWeight.w700, 0, primary),
      labelSmall: style(caption, FontWeight.w600, trackingWide, secondary),
    );
  }
}
