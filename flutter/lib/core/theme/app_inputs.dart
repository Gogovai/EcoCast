import 'package:flutter/material.dart';

import 'app_radius.dart';
import 'app_spacing.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Input box design tokens — Podbean-style, all 9 states defined.
/// ═══════════════════════════════════════════════════════════════════════

abstract final class AppInputs {
  // ── Dimensions ──────────────────────────────────────────────────────
  static const double heightDefault = 48;
  static const double heightCompact = 44;
  static const double heightLarge = 52;

  // ── Border widths ───────────────────────────────────────────────────
  static const double borderWidthDefault = 1;
  static const double borderWidthFocused = 2;
  static const double borderWidthError = 2;
  static const double borderWidthSuccess = 2;

  // ── Border colors ───────────────────────────────────────────────────
  static const Color borderColorDefault = Color(0xFF33405C);
  static const Color borderColorFocused = Color(0xFF1DB954);
  static const Color borderColorError = Color(0xFFE53935);
  static const Color borderColorSuccess = Color(0xFF4CAF50);
  static const Color borderColorDisabled = Color(0xFF2A2A3E);

  // ── Focus ring (box shadow) ─────────────────────────────────────────
  static const List<BoxShadow> focusRing = [
    BoxShadow(color: Color(0x261DB954), blurRadius: 0, spreadRadius: 3),
  ];
  static const List<BoxShadow> errorRing = [
    BoxShadow(color: Color(0x26E53935), blurRadius: 0, spreadRadius: 3),
  ];
  static const List<BoxShadow> successRing = [
    BoxShadow(color: Color(0x264CAF50), blurRadius: 0, spreadRadius: 3),
  ];

  // ── Fill colors ─────────────────────────────────────────────────────
  static const Color fillDefault = Color(0xFF1E2A4A);
  static const Color fillDisabled = Color(0xFF16213E);
  static const Color fillFocused = Color(0xFF1E2A4A);

  // ── Text colors ─────────────────────────────────────────────────────
  static const Color textDefault = Color(0xFFFFFFFF);
  static const Color textPlaceholder = Color(0xFF707070);
  static const Color textDisabled = Color(0xFF555555);
  static const Color textLabel = Color(0xFFA0A0A0);
  static const Color textLabelFocused = Color(0xFF1DB954);
  static const Color textError = Color(0xFFE53935);
  static const Color textSuccess = Color(0xFF4CAF50);
  static const Color textHelper = Color(0xFF707070);

  // ── Cursor ──────────────────────────────────────────────────────────
  static const Color cursorColor = Color(0xFF1DB954);

  // ── Padding ─────────────────────────────────────────────────────────
  static const EdgeInsets paddingDefault = EdgeInsets.symmetric(
    horizontal: AppSpacing.l,
    vertical: AppSpacing.mPlus,
  );
  static const EdgeInsets paddingCompact = EdgeInsets.symmetric(
    horizontal: AppSpacing.m,
    vertical: AppSpacing.s,
  );
  static const EdgeInsets paddingSearchBar = EdgeInsets.symmetric(
    horizontal: AppSpacing.m,
    vertical: 0,
  );

  // ── Decoration defaults ─────────────────────────────────────────────
  static BoxDecoration defaultDecoration = const BoxDecoration(
    color: fillDefault,
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.m)),
    border: Border.fromBorderSide(
      BorderSide(color: borderColorDefault, width: borderWidthDefault),
    ),
  );

  static BoxDecoration focusedDecoration = const BoxDecoration(
    color: fillFocused,
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.m)),
    border: Border.fromBorderSide(
      BorderSide(color: borderColorFocused, width: borderWidthFocused),
    ),
    boxShadow: focusRing,
  );

  static BoxDecoration errorDecoration = const BoxDecoration(
    color: fillDefault,
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.m)),
    border: Border.fromBorderSide(
      BorderSide(color: borderColorError, width: borderWidthError),
    ),
    boxShadow: errorRing,
  );

  static BoxDecoration successDecoration = const BoxDecoration(
    color: fillDefault,
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.m)),
    border: Border.fromBorderSide(
      BorderSide(color: borderColorSuccess, width: borderWidthSuccess),
    ),
    boxShadow: successRing,
  );

  static BoxDecoration disabledDecoration = const BoxDecoration(
    color: fillDisabled,
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.m)),
    border: Border.fromBorderSide(
      BorderSide(color: borderColorDisabled, width: borderWidthDefault),
    ),
  );

  // ── Search bar decoration ───────────────────────────────────────────
  static BoxDecoration searchDecoration = const BoxDecoration(
    color: Color(0xFF1E2A4A),
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.circle)),
    border: Border.fromBorderSide(
      BorderSide(color: Colors.transparent, width: 0),
    ),
  );

  // ── Input states enum ───────────────────────────────────────────────
  static const Duration transitionDuration = Duration(milliseconds: 100);
  static const Curve transitionCurve = Curves.easeInOut;

  // ── Character counter thresholds ────────────────────────────────────
  static const double counterWarningThreshold = 0.8; // 80% — amber
  static const double counterDangerThreshold = 0.95;  // 95% — red

  // ── Password strength colors ────────────────────────────────────────
  static const Color strengthWeak = Color(0xFFE53935);
  static const Color strengthFair = Color(0xFFFFC107);
  static const Color strengthGood = Color(0xFF8BC34A);
  static const Color strengthStrong = Color(0xFF4CAF50);

  // ── Toggle dimensions ───────────────────────────────────────────────
  static const double toggleWidth = 52;
  static const double toggleHeight = 30;
  static const double toggleThumbSize = 26;
  static const double toggleThumbPadding = 2;

  // ── Checkbox dimensions ─────────────────────────────────────────────
  static const double checkboxSize = 20;
  static const double checkboxRadius = 4;

  // ── Radio dimensions ────────────────────────────────────────────────
  static const double radioOuterSize = 20;
  static const double radioInnerSize = 10;

  // ── Slider dimensions ───────────────────────────────────────────────
  static const double sliderTrackHeight = 4;
  static const double sliderThumbSize = 24;
  static const double sliderThumbDraggingSize = 28;

  // ── Autocomplete ────────────────────────────────────────────────────
  static const Duration debounceDuration = Duration(milliseconds: 300);
  static const double autocompleteMaxHeight = 200;
  static const double autocompleteItemHeight = 48;

  // ── Dropdown ────────────────────────────────────────────────────────
  static const double dropdownMaxHeight = 240;
  static const double dropdownItemHeight = 48;
}
