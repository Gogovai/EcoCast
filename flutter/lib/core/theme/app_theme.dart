import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// Central EcoCast component theme — built from DesignTokens.
///
/// Feature screens should use these shared component recipes instead of
/// inventing separate card, button, input, dialog and navigation treatments.
abstract final class AppTheme {
  static final ThemeData dark = _buildDark();

  /// EcoCast is DARK MODE ONLY — no light theme.
  static ThemeData resolve(ThemeMode mode, Brightness systemBrightness) => dark;

  static const PageTransitionsTheme _transitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
      TargetPlatform.fuchsia: ZoomPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
    },
  );

  static InteractiveInkFeatureFactory get _splashFactory =>
      defaultTargetPlatform == TargetPlatform.iOS
      ? NoSplash.splashFactory
      : InkRipple.splashFactory;

  static ThemeData _buildDark() {
    final colors = DesignTokens.colors;
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius.button),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: colors.primary,
        onPrimary: colors.onPrimary,
        secondary: colors.accent,
        onSecondary: colors.onAccent,
        error: colors.error,
        onError: colors.onError,
        surface: colors.surface,
        onSurface: colors.textPrimary,
        surfaceContainerHighest: colors.containerFill,
      ),
      scaffoldBackgroundColor: colors.background,
      canvasColor: colors.background,
      fontFamily:
          DesignTokens.typography.buildTextTheme().bodyLarge?.fontFamily ??
          'Inter',
      textTheme: DesignTokens.typography.buildTextTheme(),
      pageTransitionsTheme: _transitions,
      splashFactory: _splashFactory,
      splashColor: colors.primary.withValues(alpha: 0.10),
      hoverColor: colors.primary.withValues(alpha: 0.055),
      highlightColor: Colors.transparent,
      visualDensity: VisualDensity.standard,

      // ── App Bar ───────────────────────────────────────────────────────────
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 64,
        titleTextStyle: semantic.titleLarge.copyWith(
          fontWeight: FontWeight.w800,
        ),
        iconTheme: IconThemeData(color: semantic.textPrimary, size: 22),
      ),

      // ── Cards ─────────────────────────────────────────────────────────────
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.card),
          side: BorderSide(color: semantic.borderDefault, width: 0.5),
        ),
      ),

      // ── List Tiles ────────────────────────────────────────────────────────
      listTileTheme: ListTileThemeData(
        minVerticalPadding: spacing.stackGap,
        contentPadding: EdgeInsets.symmetric(
          horizontal: spacing.componentPadding,
        ),
        iconColor: semantic.textTertiary,
        textColor: semantic.textPrimary,
        titleTextStyle: semantic.bodyLarge.copyWith(
          fontWeight: FontWeight.w600,
        ),
        subtitleTextStyle: semantic.captionMedium.copyWith(height: 1.4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.cardLarge),
        ),
      ),

      // ── Dialogs ───────────────────────────────────────────────────────────
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.modal),
        ),
        titleTextStyle: semantic.titleLarge.copyWith(
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: semantic.bodyMedium.copyWith(height: 1.55),
      ),

      // ── Bottom Sheets ─────────────────────────────────────────────────────
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: semantic.textQuaternary.withValues(alpha: 0.45),
        dragHandleSize: const Size(36, 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(radius.sheet),
          ),
        ),
        constraints: BoxConstraints(
          maxWidth: DesignTokens.breakpoints.sheetMaxWidth,
        ),
      ),

      // ── Input Fields ──────────────────────────────────────────────────────
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF203330),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: const Color(0xFF78E3BF),
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceSubtle,
        isDense: true,
        hintStyle: semantic.bodyMedium.copyWith(color: semantic.textTertiary),
        labelStyle: semantic.bodyMedium.copyWith(color: semantic.textSecondary),
        floatingLabelStyle: semantic.labelMedium.copyWith(
          color: colors.primaryLight,
          fontWeight: FontWeight.w600,
        ),
        errorStyle: semantic.captionMedium.copyWith(
          color: colors.error,
          fontWeight: FontWeight.w600,
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: spacing.componentPadding,
          vertical: spacing.sm,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.input),
          borderSide: BorderSide(color: semantic.borderDefault),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.input),
          borderSide: BorderSide(color: semantic.borderDefault),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.input),
          borderSide: BorderSide(color: semantic.borderFocus, width: 1.25),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.input),
          borderSide: BorderSide(color: semantic.borderError),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius.input),
          borderSide: BorderSide(color: semantic.borderError, width: 2),
        ),
      ),

      // ── Buttons — Primary (Filled) ────────────────────────────────────────
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              minimumSize: Size(0, spacing.buttonHeightPrimary),
              padding: EdgeInsets.symmetric(horizontal: spacing.xxl),
              backgroundColor: semantic.actionPrimary,
              foregroundColor: semantic.textOnPrimary,
              disabledBackgroundColor: semantic.actionDisabled,
              disabledForegroundColor: semantic.actionDisabledText,
              textStyle: semantic.labelLarge.copyWith(
                fontWeight: FontWeight.w700,
              ),
              shape: controlShape,
            ).copyWith(
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return semantic.actionPrimaryPressed.withValues(alpha: 0.1);
                }
                if (states.contains(WidgetState.hovered)) {
                  return semantic.actionPrimaryHover.withValues(alpha: 0.1);
                }
                return null;
              }),
            ),
      ),

      // ── Buttons — Secondary (Outlined) ────────────────────────────────────
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              minimumSize: Size(0, spacing.buttonHeightPrimary),
              padding: EdgeInsets.symmetric(horizontal: spacing.xxl),
              foregroundColor: semantic.textPrimary,
              side: BorderSide(color: semantic.borderDefault, width: 1.5),
              textStyle: semantic.labelLarge.copyWith(
                fontWeight: FontWeight.w700,
              ),
              shape: controlShape,
            ).copyWith(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return semantic.bgPressed;
                }
                if (states.contains(WidgetState.hovered)) {
                  return semantic.bgHover;
                }
                return Colors.transparent;
              }),
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return semantic.actionTertiaryPressed.withValues(alpha: 0.1);
                }
                if (states.contains(WidgetState.hovered)) {
                  return semantic.actionTertiaryHover.withValues(alpha: 0.1);
                }
                return null;
              }),
            ),
      ),

      // ── Buttons — Tertiary (Elevated style for accent actions) ────────────
      elevatedButtonTheme: ElevatedButtonThemeData(
        style:
            ElevatedButton.styleFrom(
              minimumSize: Size(0, spacing.buttonHeightPrimary),
              elevation: 0,
              padding: EdgeInsets.symmetric(horizontal: spacing.xxl),
              backgroundColor: semantic.actionSecondary,
              foregroundColor: semantic.textOnAccent,
              textStyle: semantic.labelLarge.copyWith(
                fontWeight: FontWeight.w700,
              ),
              shape: controlShape,
            ).copyWith(
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return semantic.actionSecondaryPressed.withValues(alpha: 0.1);
                }
                if (states.contains(WidgetState.hovered)) {
                  return semantic.actionSecondaryHover.withValues(alpha: 0.1);
                }
                return null;
              }),
            ),
      ),

      // ── Buttons — Text/Ghost ──────────────────────────────────────────────
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              minimumSize: const Size(48, 40),
              padding: EdgeInsets.symmetric(horizontal: spacing.lg),
              foregroundColor: semantic.actionPrimary,
              textStyle: semantic.labelMedium.copyWith(
                fontWeight: FontWeight.w700,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius.buttonCompact),
              ),
            ).copyWith(
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return semantic.actionPrimaryPressed.withValues(alpha: 0.1);
                }
                if (states.contains(WidgetState.hovered)) {
                  return semantic.actionPrimaryHover.withValues(alpha: 0.1);
                }
                return null;
              }),
            ),
      ),

      // ── Icon Buttons ──────────────────────────────────────────────────────
      iconButtonTheme: IconButtonThemeData(
        style:
            IconButton.styleFrom(
              foregroundColor: semantic.textSecondary,
              minimumSize: Size(spacing.iconButtonSize, spacing.iconButtonSize),
              maximumSize: Size(spacing.iconButtonSize, spacing.iconButtonSize),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius.buttonMini),
              ),
            ).copyWith(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return semantic.bgPressed;
                }
                if (states.contains(WidgetState.hovered)) {
                  return semantic.bgHover;
                }
                return Colors.transparent;
              }),
            ),
      ),

      // ── Floating Action Button ────────────────────────────────────────────
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: semantic.actionPrimary,
        foregroundColor: semantic.textOnPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.fab),
        ),
      ),

      // ── Bottom Navigation ─────────────────────────────────────────────────
      navigationBarTheme: NavigationBarThemeData(
        height: spacing.bottomNavHeight,
        backgroundColor: semantic.navBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: semantic.navCapsule,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.navCapsule),
          side: BorderSide(color: semantic.navCapsuleBorder),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => semantic.labelSmall.copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w600,
            color: states.contains(WidgetState.selected)
                ? semantic.textPrimary
                : semantic.navInactive,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? semantic.navActive
                : semantic.navInactive,
          ),
        ),
      ),

      // ── Navigation Rail (Tablet/Desktop) ──────────────────────────────────
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: semantic.navBackground,
        selectedIconTheme: IconThemeData(color: semantic.navActive, size: 22),
        unselectedIconTheme: IconThemeData(
          color: semantic.navInactive,
          size: 22,
        ),
        selectedLabelTextStyle: semantic.captionLarge.copyWith(
          fontWeight: FontWeight.w700,
          color: semantic.textPrimary,
        ),
        unselectedLabelTextStyle: semantic.captionLarge.copyWith(
          fontWeight: FontWeight.w600,
          color: semantic.navInactive,
        ),
        indicatorColor: semantic.navCapsule,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.navCapsule),
        ),
      ),

      // ── Popup Menu ────────────────────────────────────────────────────────
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.cardLarge),
          side: BorderSide(color: semantic.borderDefault),
        ),
        textStyle: semantic.bodyMedium.copyWith(
          fontWeight: FontWeight.w600,
          color: semantic.textPrimary,
        ),
      ),

      // ── Switch ────────────────────────────────────────────────────────────
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primaryLight
              : colors.containerFill,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primaryLight
              : semantic.borderDefault,
        ),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
      ),

      // ── Checkbox ──────────────────────────────────────────────────────────
      checkboxTheme: CheckboxThemeData(
        side: BorderSide(color: semantic.borderDefault, width: 1.25),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.xs),
        ),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primaryLight
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(Colors.white),
      ),

      // ── Radio ─────────────────────────────────────────────────────────────
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primaryLight
              : semantic.textTertiary,
        ),
      ),

      // ── Slider ────────────────────────────────────────────────────────────
      sliderTheme: SliderThemeData(
        activeTrackColor: colors.primary,
        inactiveTrackColor: colors.containerFill,
        thumbColor: Colors.white,
        overlayColor: colors.primary.withValues(alpha: 0.12),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        valueIndicatorShape: const PaddleSliderValueIndicatorShape(),
        valueIndicatorTextStyle: semantic.captionMedium.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),

      // ── Chips ─────────────────────────────────────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceSubtle,
        selectedColor: colors.primary,
        disabledColor: colors.disabled,
        side: BorderSide(color: semantic.borderDefault, width: 0.5),
        padding: EdgeInsets.symmetric(horizontal: spacing.lg),
        labelStyle: semantic.labelMedium.copyWith(
          fontWeight: FontWeight.w500,
          color: semantic.textPrimary,
        ),
        secondaryLabelStyle: semantic.captionMedium.copyWith(
          color: semantic.textTertiary,
        ),
        brightness: Brightness.dark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.chip),
        ),
      ),

      // ── Dividers ──────────────────────────────────────────────────────────
      dividerTheme: DividerThemeData(
        color: semantic.borderHairline,
        thickness: 0.5,
        space: 1,
      ),

      // ── Progress Indicators ───────────────────────────────────────────────
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.containerFill,
        circularTrackColor: colors.containerFill,
      ),

      // ── Scrollbar ─────────────────────────────────────────────────────────
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(
          semantic.textTertiary.withValues(alpha: 0.6),
        ),
        trackColor: const WidgetStatePropertyAll(Colors.transparent),
        thickness: const WidgetStatePropertyAll(6),
        radius: Radius.circular(radius.circle),
        interactive: true,
      ),

      // ── Tooltips ──────────────────────────────────────────────────────────
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(radius.card),
        ),
        textStyle: semantic.captionMedium.copyWith(color: semantic.textPrimary),
        waitDuration: const Duration(milliseconds: 450),
        preferBelow: true,
        verticalOffset: 8,
      ),

      // ── Text Selection ────────────────────────────────────────────────────
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: colors.primary.withValues(alpha: 0.3),
        cursorColor: colors.primaryLight,
        selectionHandleColor: colors.primaryLight,
      ),

      // ── Tab Bar ───────────────────────────────────────────────────────────
      tabBarTheme: TabBarThemeData(
        labelStyle: semantic.labelMedium.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: semantic.labelMedium.copyWith(
          fontWeight: FontWeight.w600,
        ),
        labelColor: semantic.textPrimary,
        unselectedLabelColor: semantic.textTertiary,
        indicatorSize: TabBarIndicatorSize.label,
        indicatorColor: colors.primary,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: colors.primary, width: 3),
        ),
        dividerColor: Colors.transparent,
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return semantic.bgPressed;
          }
          return Colors.transparent;
        }),
      ),
    );
  }
}
