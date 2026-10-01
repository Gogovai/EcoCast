import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_typography.dart';

/// EcoCast auth design tokens — UXMagic layout structure with EcoCast palette.
abstract final class AuthT {
  // ── Colors (EcoCast dark theme) ────────────────────────
  static const bg = AppColors.background;
  static const surface = AppColors.inputFill;
  static const surfaceAlt = AppColors.surface;
  static const border = AppColors.border;
  static const borderFocus = AppColors.accent;
  static const primary = AppColors.evergreen;
  static const primaryText = AppColors.evergreen;
  static const textPrimary = Colors.white;
  static const textSecondary = Color(0xFFA0A0A0);
  static const textTertiary = Color(0xFF707070);
  static const error = AppColors.coral;
  static const googleBg = Color(0xFF2A2A2A);

  // ── Typography (Satoshi) ───────────────────────────────
  static const font = AppTypography.fontFamily;

  static const headline = TextStyle(
    fontFamily: font,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    color: textPrimary,
    height: 1.2,
  );

  static const eyebrow = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: primaryText,
  );

  static const subtitle = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: textSecondary,
    height: 1.5,
  );

  static const body = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: textPrimary,
  );

  static const bodyBold = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );

  static const caption = TextStyle(
    fontFamily: font,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: textSecondary,
    height: 1.4,
  );

  static const label = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );

  static const inputText = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: textPrimary,
  );

  static const placeholder = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: textTertiary,
  );

  // ── Decorations ─────────────────────────────────────────
  static BoxDecoration circleBtnDec() => BoxDecoration(
        color: surfaceAlt,
        shape: BoxShape.circle,
        border: Border.all(color: border),
      );

  static InputDecoration inputDec({String? hint}) => InputDecoration(
        hintText: hint,
        hintStyle: placeholder,
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
          borderSide: const BorderSide(color: borderFocus),
        ),
      );

  static BoxDecoration primaryBtnDec() => BoxDecoration(
        color: primary,
        borderRadius: BorderRadius.circular(AppRadius.l),
      );

  static BoxDecoration secondaryBtnDec() => BoxDecoration(
        color: surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(color: border),
      );

  static BoxDecoration googleBtnDec() => BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(color: border),
      );
}
