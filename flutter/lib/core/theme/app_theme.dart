import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import 'app_borders.dart';
import 'app_colors.dart';
import 'app_elevation.dart';
import 'app_radius.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

/// `ThemeData` for the app — the EcoCast flat visual language.
/// Deep evergreen primary + warm amber accent on warm surfaces. Dark mode is
/// a deliberately designed warm charcoal set (never pure black); light mode
/// is warm off-white (never a white canvas). One centralized design language
/// consumed by every screen.
///
/// The theme also carries the app's platform feel:
/// - **iOS/macOS:** Cupertino page transitions (back-swipe) and no Material
///   ripples (`NoSplash`) — a quieter, Cupertino-style touch response.
/// - **Android/web:** Material 3 `InkSparkle` ripples and zoom transitions.
/// - **Desktop (Windows/Linux):** forward-fade transitions and themed
///   scrollbars (via `scrollbarTheme` + the app's scroll behavior).
abstract final class AppTheme {
  /// Light mode — a real light surface set (white cards, dark text).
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

  /// Resolves the theme for a [mode], falling back to the platform brightness
  /// for [ThemeMode.system] (system-adaptive theming).
  static ThemeData resolve(ThemeMode mode, Brightness systemBrightness) {
    return switch (mode) {
      ThemeMode.dark => dark,
      ThemeMode.light => light,
      ThemeMode.system => systemBrightness == Brightness.dark ? dark : light,
    };
  }

  /// Platform-aware page transitions (dialogs, bottom sheets, pushed routes).
  static const PageTransitionsTheme _transitions = PageTransitionsTheme(
    builders: {
      // Cupertino back-swipe + slide-up on Apple platforms.
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      // Material 3 zoom on Android/Fuchsia.
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
      TargetPlatform.fuchsia: ZoomPageTransitionsBuilder(),
      // Quiet forward-fade on desktop.
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
    },
  );

  /// Cupertino has no ripples; everything else uses the Material 3 sparkle.
  static InteractiveInkFeatureFactory get _splashFactory =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? NoSplash.splashFactory
          : InkSparkle.splashFactory;

  static ThemeData _build({
    required Brightness brightness,
    required Color background,
    required Color surface,
    required Color textPrimary,
    required Color textSecondary,
    required Color textTertiary,
  }) {
    final isDark = brightness == Brightness.dark;
    // Apple-style solid card surfaces (white cards on light, warm charcoal dark).
    final card = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final border =
        isDark
            ? Colors.white.withValues(alpha: 0.09)
            : Colors.black.withValues(alpha: 0.07);
    final hairline =
        isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.05);
    // Apple-style input/chip fills: soft gray on light, #2C2C2E on dark.
    final fill =
        isDark ? AppColors.darkCardAlt.withValues(alpha: 0.9) : AppColors.lightSection;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.evergreen,
      onPrimary: Colors.white,
      secondary: AppColors.amber,
      // Amber fills always carry dark ink for WCAG-safe contrast.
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
      // Consistent touch response everywhere: a quiet accent splash, a faint
      // accent hover tint (web/desktop), no double highlight flash.
      splashColor: AppColors.evergreenBright.withValues(alpha: 0.12),
      hoverColor: AppColors.evergreenBright.withValues(alpha: 0.06),
      highlightColor: Colors.transparent,
      visualDensity: VisualDensity.standard,

      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: titleStyle,
        iconTheme: IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
          side: BorderSide(color: border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.flat,
        shadowColor: Colors.transparent,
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
          height: 1.6,
          color: textSecondary,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surface,
        contentTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        actionTextColor: AppColors.evergreenBright,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          side: BorderSide(color: AppColors.evergreenBright.withValues(alpha: 0.3)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fill,
        hintStyle: TextStyle(color: textTertiary),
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
          borderSide: BorderSide(color: AppColors.accentLine, width: AppBorders.hairline + 0.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: const BorderSide(color: AppColors.coral),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: const BorderSide(color: AppColors.coral, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.amber,
          foregroundColor: const Color(0xFF231803),
          textStyle: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.button,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.evergreenBright,
          textStyle: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: textSecondary),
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
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => textTertiary.withValues(alpha: 0.6),
        ),
        trackColor: WidgetStatePropertyAll(Colors.transparent),
        trackVisibility: const WidgetStatePropertyAll(false),
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(AppRadius.circle),
        // Platform-native: the thumb appears while scrolling or when the
        // mouse hovers over the track area.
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
        waitDuration: const Duration(milliseconds: 400),
      ),
    );
  }
}
