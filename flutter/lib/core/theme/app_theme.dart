import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import 'app_borders.dart';
import 'app_colors.dart';
import 'app_elevation.dart';
import 'app_radius.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

/// Global EcoCast design system.
///
/// All shared Material components are intentionally quiet, compact and
/// consistent so feature screens do not each invent their own button, card,
/// input, dialog or navigation language.
abstract final class AppTheme {
  static final ThemeData light = _build(
    brightness: Brightness.light,
    background: AppColors.lightBackground,
    surface: AppColors.lightSurface,
    textPrimary: AppColors.lightTextPrimary,
    textSecondary: AppColors.lightTextSecondary,
    textTertiary: AppColors.lightTextTertiary,
  );

  static final ThemeData dark = _build(
    brightness: Brightness.dark,
    background: AppColors.darkBackground,
    surface: AppColors.darkSurface,
    textPrimary: AppColors.darkTextPrimary,
    textSecondary: AppColors.darkTextSecondary,
    textTertiary: AppColors.darkTextTertiary,
  );

  static ThemeData resolve(ThemeMode mode, Brightness systemBrightness) {
    return switch (mode) {
      ThemeMode.dark => dark,
      ThemeMode.light => light,
      ThemeMode.system => systemBrightness == Brightness.dark ? dark : light,
    };
  }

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

  /// A restrained ripple keeps dense audio controls readable and avoids the
  /// visual noise of sparkle effects across the whole application.
  static InteractiveInkFeatureFactory get _splashFactory =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? NoSplash.splashFactory
          : InkRipple.splashFactory;

  static ThemeData _build({
    required Brightness brightness,
    required Color background,
    required Color surface,
    required Color textPrimary,
    required Color textSecondary,
    required Color textTertiary,
  }) {
    final isDark = brightness == Brightness.dark;
    final card = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final border = isDark
        ? Colors.white.withValues(alpha: 0.075)
        : Colors.black.withValues(alpha: 0.055);
    final hairline = isDark
        ? Colors.white.withValues(alpha: 0.055)
        : Colors.black.withValues(alpha: 0.045);
    final fill = isDark
        ? AppColors.darkCardAlt.withValues(alpha: 0.9)
        : AppColors.lightSection;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.evergreen,
      onPrimary: Colors.white,
      secondary: AppColors.amber,
      onSecondary: const Color(0xFF231803),
      error: AppColors.red,
      onError: Colors.white,
      surface: surface,
      onSurface: textPrimary,
      surfaceContainerHighest: fill,
    );

    final titleStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: AppTypography.titleS,
      fontWeight: FontWeight.w800,
      letterSpacing: AppTypography.trackingTightSmall,
      color: textPrimary,
    );

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      fontFamily: AppTypography.fontFamily,
      textTheme: AppTypography.build(
        primary: textPrimary,
        secondary: textSecondary,
        tertiary: textTertiary,
      ),
      pageTransitionsTheme: _transitions,
      splashFactory: _splashFactory,
      splashColor: AppColors.evergreenBright.withValues(alpha: 0.10),
      hoverColor: AppColors.evergreenBright.withValues(alpha: 0.055),
      highlightColor: Colors.transparent,
      visualDensity: VisualDensity.standard,

      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: titleStyle,
        iconTheme: IconThemeData(color: textPrimary, size: 22),
        toolbarHeight: 64,
      ),

      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
          side: BorderSide(color: border),
        ),
      ),

      listTileTheme: ListTileThemeData(
        dense: false,
        minVerticalPadding: AppSpacing.sPlus,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
        iconColor: textSecondary,
        textColor: textPrimary,
        titleTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.bodyL,
          fontWeight: FontWeight.w650,
          color: textPrimary,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.meta,
          height: 1.4,
          color: textTertiary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.flat,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.35 : 0.16),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        titleTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.titleS,
          fontWeight: FontWeight.w800,
          letterSpacing: AppTypography.trackingTightSmall,
          color: textPrimary,
        ),
        contentTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          height: 1.55,
          color: textSecondary,
        ),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: textTertiary.withValues(alpha: 0.45),
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
        constraints: const BoxConstraints(maxWidth: 720),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surface,
        elevation: 4,
        contentTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        actionTextColor: AppColors.evergreenBright,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          side: BorderSide(color: AppColors.evergreenBright.withValues(alpha: 0.22)),
        ),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fill,
        isDense: true,
        hintStyle: TextStyle(color: textTertiary),
        labelStyle: TextStyle(color: textSecondary),
        floatingLabelStyle: TextStyle(
          color: AppColors.evergreenBright,
          fontWeight: FontWeight.w650,
        ),
        errorStyle: TextStyle(
          color: AppColors.coral,
          fontSize: AppTypography.meta,
          fontWeight: FontWeight.w600,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.l,
          vertical: AppSpacing.mPlus,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: BorderSide(color: AppColors.accentLine, width: 1.25),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: const BorderSide(color: AppColors.coral),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: const BorderSide(color: AppColors.coral, width: 1.25),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, AppSpacing.secondaryButtonHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
          backgroundColor: AppColors.amber,
          foregroundColor: const Color(0xFF231803),
          disabledBackgroundColor: fill,
          disabledForegroundColor: textTertiary,
          textStyle: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.button,
            fontWeight: FontWeight.w700,
          ),
          shape: controlShape,
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, AppSpacing.secondaryButtonHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
          foregroundColor: textPrimary,
          side: BorderSide(color: border),
          textStyle: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.button,
            fontWeight: FontWeight.w700,
          ),
          shape: controlShape,
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, AppSpacing.secondaryButtonHeight),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
          backgroundColor: AppColors.evergreen,
          foregroundColor: Colors.white,
          textStyle: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.button,
            fontWeight: FontWeight.w700,
          ),
          shape: controlShape,
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sPlus),
          foregroundColor: AppColors.evergreenBright,
          textStyle: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: textSecondary,
          minimumSize: const Size(AppSpacing.iconButtonSize, AppSpacing.iconButtonSize),
          maximumSize: const Size(AppSpacing.iconButtonSize, AppSpacing.iconButtonSize),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.amber,
        foregroundColor: const Color(0xFF231803),
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
      ),

      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: AppColors.navBarBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: AppColors.navCapsule,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.navCapsule),
          side: BorderSide(color: AppColors.navCapsuleBorder),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w750
                : FontWeight.w600,
            color: states.contains(WidgetState.selected)
                ? textPrimary
                : AppColors.navInactive,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? AppColors.evergreenBright
                : AppColors.navInactive,
          ),
        ),
      ),

      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: AppColors.navBarBackground,
        selectedIconTheme: IconThemeData(color: AppColors.evergreenBright, size: 22),
        unselectedIconTheme: IconThemeData(color: AppColors.navInactive, size: 22),
        selectedLabelTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.meta,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.meta,
          fontWeight: FontWeight.w600,
          color: AppColors.navInactive,
        ),
        indicatorColor: AppColors.navCapsule,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.navCapsule),
        ),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          side: BorderSide(color: border),
        ),
        textStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
      ),

      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(card),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(6),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.m),
              side: BorderSide(color: border),
            ),
          ),
        ),
      ),

      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.evergreenBright
              : fill,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.evergreenBright
              : border,
        ),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
      ),

      checkboxTheme: CheckboxThemeData(
        side: BorderSide(color: border, width: 1.25),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.evergreenBright
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(Colors.white),
      ),

      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.evergreenBright
              : textTertiary,
        ),
      ),

      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.amber,
        inactiveTrackColor: fill,
        thumbColor: Colors.white,
        overlayColor: AppColors.amber.withValues(alpha: 0.12),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        trackShape: const RoundedRectSliderTrackShape(),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: fill,
        selectedColor: AppColors.evergreenSoft,
        side: BorderSide(color: border),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sPlus),
        labelStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.cardTitle,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.circle),
        ),
      ),

      dividerTheme: DividerThemeData(
        color: hairline,
        thickness: AppBorders.hairline,
        space: 1,
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.amber,
        linearTrackColor: fill,
        circularTrackColor: fill,
        year2023: false,
      ),

      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => textTertiary.withValues(alpha: 0.6),
        ),
        trackColor: const WidgetStatePropertyAll(Colors.transparent),
        trackVisibility: const WidgetStatePropertyAll(false),
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(AppRadius.circle),
        thumbVisibility: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered),
        ),
        interactive: true,
      ),

      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(AppRadius.s),
        ),
        textStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.meta,
          color: textPrimary,
        ),
        waitDuration: const Duration(milliseconds: 450),
      ),
    );
  }
}
