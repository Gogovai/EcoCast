import 'package:flutter/material.dart';

/// Typography tokens — exact Audiomack UI scale.
///
/// System font (San Francisco / Roboto). Hierarchy via size + weight + color.
/// No custom font needed — matches Audiomack's clean sans-serif look.
abstract final class AppTypography {
  static const String fontFamily = 'Satoshi';

  // ── Size scale (Audiomack-inspired, comfortable reading) ─────────
  static const double hero = 30;
  static const double display = 28;
  static const double headlineL = 26;
  static const double headlineM = 24;
  static const double headlineS = 22;
  static const double titleL = 20;
  static const double titleM = 17;
  static const double titleS = 16;
  static const double section = 17;
  static const double button = 16;
  static const double bodyL = 16;
  static const double body = 15;
  static const double bodyS = 14;
  static const double cardTitle = 14;
  static const double caption = 13;
  static const double meta = 13;
  static const double micro = 12;
  static const double label = 12;
  static const double labelMedium = label;

  // Keep backward compat aliases
  static const double largeTitle = hero;
  static const double large = display;

  // ── Letter spacing ─────────────────────────────────────────────
  static const double trackingTight = -0.3;
  static const double trackingTightSmall = -0.2;
  static const double trackingNormal = -0.1;
  static const double trackingWide = 0.2;
  static const double trackingWider = 0.5;
  static const double trackingWidest = 0.5;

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
      displayLarge: style(display, FontWeight.w700, trackingTight, primary),
      headlineLarge: style(headlineL, FontWeight.w700, trackingTight, primary),
      headlineMedium: style(headlineM, FontWeight.w700, trackingTightSmall, primary),
      headlineSmall: style(headlineS, FontWeight.w700, trackingTightSmall, primary),
      titleLarge: style(titleL, FontWeight.w700, trackingNormal, primary),
      titleMedium: style(titleM, FontWeight.w600, trackingNormal, primary),
      titleSmall: style(titleS, FontWeight.w600, trackingNormal, primary),
      bodyLarge: style(bodyL, FontWeight.w500, 0, secondary, height: 1.5),
      bodyMedium: style(body, FontWeight.w400, 0, secondary, height: 1.5),
      bodySmall: style(caption, FontWeight.w400, 0, tertiary, height: 1.4),
      labelLarge: style(button, FontWeight.w700, 0, primary),
      labelMedium: style(cardTitle, FontWeight.w600, 0, primary),
      labelSmall: style(caption, FontWeight.w500, trackingWide, secondary),
    );
  }
}
