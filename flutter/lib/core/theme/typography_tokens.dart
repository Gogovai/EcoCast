/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Typography Tokens — Professional Type System
///
/// Bundled Fonts (defined in pubspec.yaml):
/// - Display/Headlines: CabinetGrotesk (distinctive, modern, high legibility)
/// - Body/UI: Satoshi (excellent readability, versatile weights)
/// - Mono: JetBrains Mono via GoogleFonts (technical content)
///
/// Scale: 4px base, modular ratio 1.25 (Major Third) — harmonious, scalable
/// Line Heights: 1.1-1.2 headings, 1.5 body, 1.4 captions
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';

import 'design_tokens.dart' show DesignTokens;

abstract final class _FontFamilies {
  /// Cabinet Grotesk — Distinctive display face for headlines, hero, branding
  static const String display = 'CabinetGrotesk';

  /// Satoshi — Clean, highly readable body text, UI labels, buttons
  static const String body = 'Satoshi';

  /// JetBrains Mono — Technical content, timestamps, code snippets (bundled)
  static const String mono = 'JetBrainsMono';
}

/// Pre-built TextStyles using bundled fonts
/// All styles include proper letter-spacing and line-height for each level
class TypographyTokens {
  const TypographyTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // DISPLAY / HERO — Marketing, splash, major landmarks
  // ═══════════════════════════════════════════════════════════════════════════
  TextStyle get displayLarge => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 57,
        fontWeight: FontWeight.w800,
        height: 1.12,
        letterSpacing: -0.25,
        color: DesignTokens.semantic.textPrimary,
      );

  TextStyle get displayMedium => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 45,
        fontWeight: FontWeight.w800,
        height: 1.16,
        letterSpacing: -0.2,
        color: DesignTokens.semantic.textPrimary,
      );

  TextStyle get displaySmall => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 36,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.15,
        color: DesignTokens.semantic.textPrimary,
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // HEADLINES — Page titles, section headers, major content
  // ═════════════════════════════════════════════════════════════════════════
  TextStyle get headlineLarge => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.1,
        color: DesignTokens.semantic.textPrimary,
      );

  TextStyle get headlineMedium => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.1,
        color: DesignTokens.semantic.textPrimary,
      );

  TextStyle get headlineSmall => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: 0,
        color: DesignTokens.semantic.textPrimary,
      );

  // ══════════════════════════════════════════════════════════════════════════
  // TITLES — Card titles, list items, component headers
  // ══════════════════════════════════════════════════════════════════════════
  TextStyle get titleLarge => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: 0,
        color: DesignTokens.semantic.textPrimary,
      );

  TextStyle get titleMedium => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: 0,
        color: DesignTokens.semantic.textPrimary,
      );

  TextStyle get titleSmall => TextStyle(
        fontFamily: _FontFamilies.display,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.35,
        letterSpacing: 0.1,
        color: DesignTokens.semantic.textPrimary,
      );

  // ══════════════════════════════════════════════════════════════════════════
  // BODY — Primary reading content, descriptions, paragraphs
  // ═════════════════════════════════════════════════════════════════════════
  TextStyle get bodyLarge => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
        letterSpacing: 0.1,
        color: DesignTokens.semantic.textSecondary,
      );

  TextStyle get bodyMedium => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.5,
        letterSpacing: 0.1,
        color: DesignTokens.semantic.textSecondary,
      );

  TextStyle get bodySmall => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.45,
        letterSpacing: 0.1,
        color: DesignTokens.semantic.textTertiary,
      );

  // ══════════════════════════════════════════════════════════════════════════
  // LABELS / UI — Buttons, tabs, chips, form labels, navigation
  // ══════════════════════════════════════════════════════════════════════════
  TextStyle get labelLarge => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        height: 1.4,
        letterSpacing: 0.1,
        color: DesignTokens.semantic.textPrimary,
      );

  TextStyle get labelMedium => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.4,
        letterSpacing: 0.1,
        color: DesignTokens.semantic.textPrimary,
      );

  TextStyle get labelSmall => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.35,
        letterSpacing: 0.5,
        color: DesignTokens.semantic.textSecondary,
      );

  // ═════════════════════════════════════════════════════════════════════════
  // CAPTION / METADATA — Timestamps, attribution, secondary info
  // ══════════════════════════════════════════════════════════════════════════
  TextStyle get captionLarge => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: 0.2,
        color: DesignTokens.semantic.textTertiary,
      );

  TextStyle get captionMedium => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.35,
        letterSpacing: 0.2,
        color: DesignTokens.semantic.textTertiary,
      );

  TextStyle get captionSmall => TextStyle(
        fontFamily: _FontFamilies.body,
        fontSize: 10,
        fontWeight: FontWeight.w500,
        height: 1.3,
        letterSpacing: 0.3,
        color: DesignTokens.semantic.textQuaternary,
      );

  // ══════════════════════════════════════════════════════════════════════════
  // MONOSPACE — Timestamps, durations, code, technical data (GoogleFonts fallback)
  // ═════════════════════════════════════════════════════════════════════════
  TextStyle get monoLarge => GoogleFonts.jetBrainsMono(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: 0,
        color: DesignTokens.semantic.textSecondary,
      );

  TextStyle get monoMedium => GoogleFonts.jetBrainsMono(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.35,
        letterSpacing: 0,
        color: DesignTokens.semantic.textTertiary,
      );

  TextStyle get monoSmall => GoogleFonts.jetBrainsMono(
        fontSize: 10,
        fontWeight: FontWeight.w400,
        height: 1.3,
        letterSpacing: 0,
        color: DesignTokens.semantic.textQuaternary,
      );

  // ══════════════════════════════════════════════════════════════════════════
  // SEMANTIC OVERRIDES — Color-specific variants
  // ═════════════════════════════════════════════════════════════════════════
  TextStyle get headlineLargeOnAccent => headlineLarge.copyWith(
        color: DesignTokens.colors.onAccent,
      );

  TextStyle get titleMediumOnAccent => titleMedium.copyWith(
        color: DesignTokens.colors.onAccent,
      );

  TextStyle get labelLargeOnAccent => labelLarge.copyWith(
        color: DesignTokens.colors.onAccent,
      );

  TextStyle get bodyMediumOnAccent => bodyMedium.copyWith(
        color: DesignTokens.colors.onAccent,
      );

  TextStyle get bodyMediumOnPrimary => bodyMedium.copyWith(
        color: DesignTokens.colors.onPrimary,
      );

  TextStyle get bodyMediumError => bodyMedium.copyWith(
        color: DesignTokens.colors.error,
      );

  TextStyle get bodyMediumSuccess => bodyMedium.copyWith(
        color: DesignTokens.colors.success,
      );

  TextStyle get bodyMediumWarning => bodyMedium.copyWith(
        color: DesignTokens.colors.warning,
      );

  TextStyle get bodyMediumMuted => bodyMedium.copyWith(
        color: DesignTokens.semantic.textQuaternary,
      );

  // ══════════════════════════════════════════════════════════════════════════
  // MATERIAL 3 TEXT THEME BUILDER
  // ═════════════════════════════════════════════════════════════════════════
  TextTheme buildTextTheme() {
    return TextTheme(
      displayLarge: displayLarge,
      displayMedium: displayMedium,
      displaySmall: displaySmall,
      headlineLarge: headlineLarge,
      headlineMedium: headlineMedium,
      headlineSmall: headlineSmall,
      titleLarge: titleLarge,
      titleMedium: titleMedium,
      titleSmall: titleSmall,
      bodyLarge: bodyLarge,
      bodyMedium: bodyMedium,
      bodySmall: bodySmall,
      labelLarge: labelLarge,
      labelMedium: labelMedium,
      labelSmall: labelSmall,
    );
  }
}