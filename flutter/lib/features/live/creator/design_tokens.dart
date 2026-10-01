import 'package:flutter/material.dart';

/// Creator live room design tokens matching UXMagic frames.
///
/// Critical: `redText` (#FF4842) is used for TEXT; `red` (#ED1C24) only for fills/borders.
abstract final class CR {
  // ── Colors ──────────────────────────────────────────────
  static const background = Color(0xFF111113);
  static const foreground = Color(0xFF969696);
  static const primary = Color(0xFFED1C24);
  static const primaryForeground = Color(0xFF0B0A0A);
  static const primaryText = Color(0xFFFF4842);
  static const secondary = Color(0xFF262627);
  static const secondaryForeground = Color(0xFFFFFFFF);
  static const secondaryText = Color(0xFF8C8C8D);
  static const tertiary = Color(0xFFECDDDB);
  static const tertiaryForeground = Color(0xFF111113);
  static const mutedForeground = Color(0xFFECDDDB);
  static const card = Color(0xFF262627);
  static const cardForeground = Color(0xFFFFFFFF);
  static const border = Color(0xFF474747);
  static const inputBorder = Color(0xFF474747);
  static const ring = Color(0xFFED1C24);
  static const accent = Color(0xFFFD3A01);
  static const accentText = Color(0xFFFF4B1E);

  // ── Radii ───────────────────────────────────────────────
  static const radiusCard = 12.0;
  static const radiusButton = 20.0;
  static const radiusPill = 999.0;

  // ── Spacing ─────────────────────────────────────────────
  static const sp1 = 4.0;
  static const sp2 = 8.0;
  static const sp3 = 12.0;
  static const sp4 = 16.0;
  static const sp5 = 20.0;
  static const sp6 = 24.0;
  static const sp8 = 32.0;

  // ── Typography ──────────────────────────────────────────
  static const font = 'Inter';

  static const eyebrow = TextStyle(
    fontFamily: font,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: primaryText,
    letterSpacing: 0.1,
  );

  static const h1 = TextStyle(
    fontFamily: font,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    color: foreground,
  );

  static const h1White = TextStyle(
    fontFamily: font,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    color: cardForeground,
  );

  static const h2 = TextStyle(
    fontFamily: font,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: cardForeground,
  );

  static const h2Fg = TextStyle(
    fontFamily: font,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: foreground,
  );

  static const bodyLg = TextStyle(
    fontFamily: font,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    color: cardForeground,
  );

  static const bodyLgBold = TextStyle(
    fontFamily: font,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: cardForeground,
  );

  static const body = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: cardForeground,
  );

  static const bodyBold = TextStyle(
    fontFamily: font,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: cardForeground,
  );

  static const caption = TextStyle(
    fontFamily: font,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: mutedForeground,
  );

  static const captionBold = TextStyle(
    fontFamily: font,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: cardForeground,
  );

  static const label = TextStyle(
    fontFamily: font,
    fontSize: 10,
    fontWeight: FontWeight.w600,
    color: cardForeground,
  );

  static const labelPrimary = TextStyle(
    fontFamily: font,
    fontSize: 10,
    fontWeight: FontWeight.w700,
    color: primaryForeground,
  );

  // ── Decorations ─────────────────────────────────────────
  static BoxDecoration cardDec({Color? borderColor}) => BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(radiusCard),
        border: Border.all(color: borderColor ?? border, width: 1),
      );

  static BoxDecoration cardShadowDec({Color? borderColor}) => BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(radiusCard),
        border: Border.all(color: borderColor ?? border, width: 1),
        boxShadow: const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4)),
        ],
      );

  static BoxDecoration primaryDec() => BoxDecoration(
        color: primary,
        borderRadius: BorderRadius.circular(radiusButton),
      );

  static BoxDecoration secondaryDec() => BoxDecoration(
        color: secondary,
        borderRadius: BorderRadius.circular(radiusButton),
        border: Border.all(color: border, width: 1),
      );

  static BoxDecoration circleDec({Color? bg, Color? borderColor}) => BoxDecoration(
        color: bg ?? card,
        shape: BoxShape.circle,
        border: borderColor != null ? Border.all(color: borderColor, width: 1) : null,
      );
}
