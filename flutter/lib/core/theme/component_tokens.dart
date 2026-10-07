/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Component Tokens — Component Variants & States
///
/// Every component variant defined with all interactive states.
/// Single source for consistent component implementation.
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';
import 'semantic_tokens.dart' show ColorTokensValues;

class ComponentTokens {
  const ComponentTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // BUTTONS
  // ════════════════════════════════════════════════════════════════════════════
  /// Primary Filled Button — Main CTAs
  ButtonTokens get buttonPrimary => const ButtonTokens(
        height: 48,
        heightCompact: 40,
        heightMini: 32,
        paddingHorizontal: 24,
        paddingHorizontalCompact: 16,
        borderRadius: 24,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
        defaultColor: ColorTokensValues.primary,
        defaultTextColor: ColorTokensValues.onPrimary,
        hoverColor: ColorTokensValues.primaryLight,
        pressedColor: ColorTokensValues.primaryDark,
        disabledColor: ColorTokensValues.disabled,
        disabledTextColor: ColorTokensValues.disabledText,
        borderWidth: 0,
        elevation: 0,
        hoverElevation: 0,
        shadowColor: Colors.transparent,
      );

  /// Secondary Outlined Button — Secondary actions
  ButtonTokens get buttonSecondary => const ButtonTokens(
        height: 48,
        heightCompact: 40,
        heightMini: 32,
        paddingHorizontal: 24,
        paddingHorizontalCompact: 16,
        borderRadius: 24,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
        defaultColor: Colors.transparent,
        defaultTextColor: ColorTokensValues.textPrimary,
        borderColor: ColorTokensValues.border,
        hoverColor: ColorTokensValues.surfaceHover,
        pressedColor: ColorTokensValues.surfacePressed,
        disabledColor: Colors.transparent,
        disabledTextColor: ColorTokensValues.disabledText,
        disabledBorderColor: ColorTokensValues.border,
        borderWidth: 1.5,
        elevation: 0,
        hoverElevation: 0,
        shadowColor: Colors.transparent,
      );

  /// Tertiary/Ghost Button — Subtle actions
  ButtonTokens get buttonTertiary => const ButtonTokens(
        height: 44,
        heightCompact: 36,
        heightMini: 28,
        paddingHorizontal: 16,
        paddingHorizontalCompact: 12,
        borderRadius: 12,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        defaultColor: Colors.transparent,
        defaultTextColor: ColorTokensValues.interactivePrimary,
        hoverColor: ColorTokensValues.surfaceHover,
        pressedColor: ColorTokensValues.surfacePressed,
        disabledColor: Colors.transparent,
        disabledTextColor: ColorTokensValues.disabledText,
        borderWidth: 0,
        elevation: 0,
        hoverElevation: 0,
        shadowColor: Colors.transparent,
      );

  /// Destructive Button — Delete, remove actions
  ButtonTokens get buttonDestructive => const ButtonTokens(
        height: 48,
        heightCompact: 40,
        heightMini: 32,
        paddingHorizontal: 24,
        paddingHorizontalCompact: 16,
        borderRadius: 24,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
        defaultColor: ColorTokensValues.error,
        defaultTextColor: ColorTokensValues.onError,
        hoverColor: ColorTokensValues.errorLight,
        pressedColor: ColorTokensValues.errorDark,
        disabledColor: ColorTokensValues.disabled,
        disabledTextColor: ColorTokensValues.disabledText,
        borderWidth: 0,
        elevation: 0,
        hoverElevation: 0,
        shadowColor: Colors.transparent,
      );

  /// Icon Button — Compact icon-only actions
  ButtonTokens get buttonIcon => const ButtonTokens(
        height: 44,
        heightCompact: 36,
        heightMini: 28,
        paddingHorizontal: 0,
        paddingHorizontalCompact: 0,
        borderRadius: 12,
        fontSize: 0,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        defaultColor: Colors.transparent,
        defaultTextColor: ColorTokensValues.textSecondary,
        hoverColor: ColorTokensValues.surfaceHover,
        pressedColor: ColorTokensValues.surfacePressed,
        disabledColor: Colors.transparent,
        disabledTextColor: ColorTokensValues.disabledText,
        iconSize: 24,
        iconSizeCompact: 20,
        iconSizeMini: 18,
        borderWidth: 0,
        elevation: 0,
        hoverElevation: 0,
        shadowColor: Colors.transparent,
      );

  /// FAB — Primary floating action
  ButtonTokens get fab => const ButtonTokens(
        height: 56,
        heightCompact: 48,
        heightMini: 40,
        paddingHorizontal: 0,
        paddingHorizontalCompact: 0,
        borderRadius: 16,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
        defaultColor: ColorTokensValues.primary,
        defaultTextColor: ColorTokensValues.onPrimary,
        hoverColor: ColorTokensValues.primaryLight,
        pressedColor: ColorTokensValues.primaryDark,
        disabledColor: ColorTokensValues.disabled,
        disabledTextColor: ColorTokensValues.disabledText,
        borderWidth: 0,
        elevation: 2,
        hoverElevation: 3,
        shadowColor: Color(0x4D000000),
      );

  // ════════════════════════════════════════════════════════════════════════════
  // CARDS
  // ════════════════════════════════════════════════════════════════════════════
  CardTokens get cardDefault => const CardTokens(
        backgroundColor: ColorTokensValues.surface,
        borderColor: ColorTokensValues.border,
        borderWidth: 0.5,
        borderRadius: 8,
        padding: 16,
        elevation: 0,
        hoverElevation: 2,
        hoverColor: ColorTokensValues.surfaceHover,
        pressedColor: ColorTokensValues.surfacePressed,
      );

  CardTokens get cardElevated => const CardTokens(
        backgroundColor: ColorTokensValues.surfaceElevated,
        borderColor: ColorTokensValues.border,
        borderWidth: 0.5,
        borderRadius: 12,
        padding: 16,
        elevation: 2,
        hoverElevation: 3,
        hoverColor: ColorTokensValues.surfaceHover,
        pressedColor: ColorTokensValues.surfacePressed,
      );

  CardTokens get cardInteractive => const CardTokens(
        backgroundColor: ColorTokensValues.surface,
        borderColor: ColorTokensValues.border,
        borderWidth: 1,
        borderRadius: 12,
        padding: 16,
        elevation: 0,
        hoverElevation: 2,
        hoverColor: ColorTokensValues.surfaceHover,
        pressedColor: ColorTokensValues.surfacePressed,
        hoverBorderColor: ColorTokensValues.borderFocus,
      );

  CardTokens get cardMedia => const CardTokens(
        backgroundColor: ColorTokensValues.surface,
        borderColor: Colors.transparent,
        borderWidth: 0,
        borderRadius: 8,
        padding: 0,
        elevation: 0,
        hoverElevation: 3,
        hoverColor: Colors.transparent,
        pressedColor: ColorTokensValues.surfacePressed,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // INPUT FIELDS
  // ════════════════════════════════════════════════════════════════════════════
  InputTokens get inputDefault => const InputTokens(
        height: 48,
        heightCompact: 40,
        paddingHorizontal: 16,
        paddingVertical: 12,
        borderRadius: 8,
        fillColor: ColorTokensValues.surfaceSubtle,
        borderColor: ColorTokensValues.border,
        borderWidth: 1,
        focusBorderColor: ColorTokensValues.borderFocus,
        focusBorderWidth: 2,
        errorBorderColor: ColorTokensValues.error,
        labelTextStyle: 'bodyMedium',
        hintTextStyle: 'bodyMedium',
        inputTextStyle: 'bodyLarge',
        errorTextStyle: 'captionMedium',
        cursorColor: ColorTokensValues.primary,
      );

  InputTokens get inputSearch => const InputTokens(
        height: 44,
        heightCompact: 40,
        paddingHorizontal: 16,
        paddingVertical: 10,
        borderRadius: 24,
        fillColor: ColorTokensValues.surfaceSubtle,
        borderColor: Colors.transparent,
        borderWidth: 0,
        focusBorderColor: ColorTokensValues.borderFocus,
        focusBorderWidth: 2,
        errorBorderColor: ColorTokensValues.error,
        labelTextStyle: 'bodyMedium',
        hintTextStyle: 'bodyMedium',
        inputTextStyle: 'bodyLarge',
        errorTextStyle: 'captionMedium',
        cursorColor: ColorTokensValues.primary,
        prefixIcon: true,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // CHIPS / TAGS
  // ════════════════════════════════════════════════════════════════════════════
  ChipTokens get chipDefault => const ChipTokens(
        height: 32,
        heightCompact: 28,
        paddingHorizontal: 12,
        paddingHorizontalCompact: 8,
        borderRadius: 4,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        defaultBackground: ColorTokensValues.surfaceSubtle,
        defaultTextColor: ColorTokensValues.textSecondary,
        selectedBackground: ColorTokensValues.primary,
        selectedTextColor: ColorTokensValues.onPrimary,
        hoverBackground: ColorTokensValues.surfaceHover,
        pressedBackground: ColorTokensValues.surfacePressed,
        disabledBackground: ColorTokensValues.disabled,
        disabledTextColor: ColorTokensValues.disabledText,
        borderColor: ColorTokensValues.border,
        borderWidth: 0.5,
      );

  ChipTokens get chipFilter => const ChipTokens(
        height: 36,
        heightCompact: 32,
        paddingHorizontal: 16,
        paddingHorizontalCompact: 12,
        borderRadius: 24,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        defaultBackground: ColorTokensValues.surfaceSubtle,
        defaultTextColor: ColorTokensValues.textSecondary,
        selectedBackground: ColorTokensValues.primary,
        selectedTextColor: ColorTokensValues.onPrimary,
        hoverBackground: ColorTokensValues.surfaceHover,
        pressedBackground: ColorTokensValues.surfacePressed,
        disabledBackground: ColorTokensValues.disabled,
        disabledTextColor: ColorTokensValues.disabledText,
        borderColor: ColorTokensValues.border,
        borderWidth: 1,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // BOTTOM SHEETS / MODALS
  // ════════════════════════════════════════════════════════════════════════════
  SheetTokens get bottomSheet => const SheetTokens(
        borderRadiusTop: 20,
        handleSize: Size(36, 4),
        handleColor: ColorTokensValues.textQuaternary,
        backgroundColor: ColorTokensValues.surface,
        scrimColor: ColorTokensValues.scrim,
        dragHandleVisible: true,
        maxHeightRatio: 0.88,
        elevation: 4,
      );

  SheetTokens get modalSheet => const SheetTokens(
        borderRadiusTop: 24,
        handleSize: Size(40, 4),
        handleColor: ColorTokensValues.textQuaternary,
        backgroundColor: ColorTokensValues.surfaceElevated,
        scrimColor: ColorTokensValues.scrim,
        dragHandleVisible: false,
        maxHeightRatio: 0.9,
        elevation: 4,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // DIALOGS
  // ════════════════════════════════════════════════════════════════════════════
  DialogTokens get dialogDefault => const DialogTokens(
        backgroundColor: ColorTokensValues.surfaceElevated,
        borderRadius: 20,
        padding: 24,
        titleStyle: 'titleLarge',
        contentStyle: 'bodyMedium',
        actionSpacing: 8,
        actionAlignment: MainAxisAlignment.end,
        elevation: 4,
        scrimColor: ColorTokensValues.scrim,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // TOASTS / SNACKBARS
  // ════════════════════════════════════════════════════════════════════════════
  ToastTokens get toastDefault => const ToastTokens(
        backgroundColor: ColorTokensValues.surfaceElevated,
        borderRadius: 12,
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: 'bodyMedium',
        iconSize: 20,
        elevation: 5,
        duration: Duration(seconds: 4),
        animationDuration: Duration(milliseconds: 250),
      );

  ToastTokens get toastError => const ToastTokens(
        backgroundColor: ColorTokensValues.error,
        borderRadius: 12,
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: 'bodyMedium',
        iconSize: 20,
        elevation: 5,
        duration: Duration(seconds: 5),
        animationDuration: Duration(milliseconds: 250),
      );

  ToastTokens get toastSuccess => const ToastTokens(
        backgroundColor: ColorTokensValues.success,
        borderRadius: 12,
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: 'bodyMedium',
        iconSize: 20,
        elevation: 5,
        duration: Duration(seconds: 3),
        animationDuration: Duration(milliseconds: 250),
      );

  // ════════════════════════════════════════════════════════════════════════════
  // TABS / SEGMENTED CONTROLS
  // ════════════════════════════════════════════════════════════════════════════
  TabTokens get tabDefault => const TabTokens(
        height: 48,
        indicatorHeight: 3,
        indicatorColor: ColorTokensValues.primary,
        labelStyle: 'labelMedium',
        unselectedLabelStyle: 'labelMedium',
        labelColor: ColorTokensValues.textPrimary,
        unselectedLabelColor: ColorTokensValues.textTertiary,
        indicatorBorderRadius: 1.5,
        dividerColor: Colors.transparent,
        dividerHeight: 0,
      );

  TabTokens get tabSegmented => const TabTokens(
        height: 40,
        indicatorHeight: 0,
        indicatorColor: ColorTokensValues.primary,
        labelStyle: 'labelMedium',
        unselectedLabelStyle: 'labelMedium',
        labelColor: ColorTokensValues.onPrimary,
        unselectedLabelColor: ColorTokensValues.textSecondary,
        indicatorBorderRadius: 8,
        backgroundColor: ColorTokensValues.surfaceSubtle,
        dividerColor: Colors.transparent,
        dividerHeight: 0,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // AVATARS
  // ════════════════════════════════════════════════════════════════════════════
  AvatarTokens get avatar => const AvatarTokens(
        sizes: {
          'xs': 24,
          'sm': 32,
          'md': 40,
          'lg': 48,
          'xl': 56,
          'xxl': 72,
          'hero': 96,
        },
        borderRadius: 999,
        ringWidth: 2,
        ringColor: ColorTokensValues.primary,
        placeholderColor: ColorTokensValues.surfaceSubtle,
        placeholderIconSize: 24,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // BADGES
  // ════════════════════════════════════════════════════════════════════════════
  BadgeTokens get badge => const BadgeTokens(
        minSize: 17,
        maxSize: 20,
        paddingHorizontal: 5,
        fontSize: 9,
        fontWeight: FontWeight.w700,
        borderRadius: 999,
        backgroundColor: ColorTokensValues.error,
        textColor: Colors.white,
        borderColor: ColorTokensValues.background,
        borderWidth: 1.5,
      );

  BadgeTokens get badgeAccent => const BadgeTokens(
        minSize: 17,
        maxSize: 20,
        paddingHorizontal: 5,
        fontSize: 9,
        fontWeight: FontWeight.w700,
        borderRadius: 999,
        backgroundColor: ColorTokensValues.accent,
        textColor: ColorTokensValues.onAccent,
        borderColor: ColorTokensValues.background,
        borderWidth: 1.5,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // LIST ITEMS
  // ════════════════════════════════════════════════════════════════════════════
  ListItemTokens get listItem => const ListItemTokens(
        height: 72,
        heightCompact: 56,
        heightDense: 48,
        paddingHorizontal: 16,
        paddingVertical: 12,
        iconSize: 24,
        iconSpacing: 12,
        titleStyle: 'bodyLarge',
        subtitleStyle: 'captionMedium',
        dividerColor: ColorTokensValues.divider,
        dividerHeight: 0.5,
        dividerIndent: 56,
        hoverColor: ColorTokensValues.surfaceHover,
        pressedColor: ColorTokensValues.surfacePressed,
      );

  // ════════════════════════════════════════════════════════════════════════════
  // SLIDERS
  // ════════════════════════════════════════════════════════════════════════════
  SliderTokens get slider => const SliderTokens(
        trackHeight: 4,
        activeTrackColor: ColorTokensValues.primary,
        inactiveTrackColor: ColorTokensValues.border,
        thumbRadius: 12,
        thumbColor: ColorTokensValues.primary,
        thumbShadowColor: Color(0x33000000),
        overlayColor: Color(0x1F006B3F),
        valueIndicatorStyle: 'captionMedium',
      );

  // ════════════════════════════════════════════════════════════════════════════
  // PROGRESS INDICATORS
  // ════════════════════════════════════════════════════════════════════════════
  ProgressTokens get progressLinear => const ProgressTokens(
        height: 4,
        borderRadius: 2,
        trackColor: ColorTokensValues.surfaceSubtle,
        progressColor: ColorTokensValues.primary,
        animationDuration: Duration(milliseconds: 500),
      );

  ProgressTokens get progressCircular => const ProgressTokens(
        height: 24,
        borderRadius: 999,
        trackColor: ColorTokensValues.surfaceSubtle,
        progressColor: ColorTokensValues.primary,
        strokeWidth: 3,
        animationDuration: Duration(milliseconds: 500),
      );
}

// ═════════════════════════════════════════════════════════════════════════════
// COMPONENT TOKEN DATA CLASSES
// ═════════════════════════════════════════════════════════════════════════════

@immutable
class ButtonTokens {
  final double height;
  final double heightCompact;
  final double heightMini;
  final double paddingHorizontal;
  final double paddingHorizontalCompact;
  final double borderRadius;
  final double fontSize;
  final FontWeight fontWeight;
  final double letterSpacing;
  final Color defaultColor;
  final Color defaultTextColor;
  final Color? borderColor;
  final Color hoverColor;
  final Color pressedColor;
  final Color disabledColor;
  final Color disabledTextColor;
  final Color? disabledBorderColor;
  final double borderWidth;
  final int elevation;
  final int hoverElevation;
  final Color shadowColor;
  final double? iconSize;
  final double? iconSizeCompact;
  final double? iconSizeMini;

  const ButtonTokens({
    required this.height,
    required this.heightCompact,
    required this.heightMini,
    required this.paddingHorizontal,
    required this.paddingHorizontalCompact,
    required this.borderRadius,
    required this.fontSize,
    required this.fontWeight,
    required this.letterSpacing,
    required this.defaultColor,
    required this.defaultTextColor,
    this.borderColor,
    required this.hoverColor,
    required this.pressedColor,
    required this.disabledColor,
    required this.disabledTextColor,
    this.disabledBorderColor,
    required this.borderWidth,
    required this.elevation,
    required this.hoverElevation,
    required this.shadowColor,
    this.iconSize,
    this.iconSizeCompact,
    this.iconSizeMini,
  });
}

@immutable
class CardTokens {
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final double borderRadius;
  final double padding;
  final int elevation;
  final int hoverElevation;
  final Color hoverColor;
  final Color pressedColor;
  final Color? hoverBorderColor;

  const CardTokens({
    required this.backgroundColor,
    required this.borderColor,
    required this.borderWidth,
    required this.borderRadius,
    required this.padding,
    required this.elevation,
    required this.hoverElevation,
    required this.hoverColor,
    required this.pressedColor,
    this.hoverBorderColor,
  });
}

@immutable
class InputTokens {
  final double height;
  final double heightCompact;
  final double paddingHorizontal;
  final double paddingVertical;
  final double borderRadius;
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;
  final Color focusBorderColor;
  final double focusBorderWidth;
  final Color errorBorderColor;
  final String labelTextStyle;
  final String hintTextStyle;
  final String inputTextStyle;
  final String errorTextStyle;
  final Color cursorColor;
  final bool prefixIcon;

  const InputTokens({
    required this.height,
    required this.heightCompact,
    required this.paddingHorizontal,
    required this.paddingVertical,
    required this.borderRadius,
    required this.fillColor,
    required this.borderColor,
    required this.borderWidth,
    required this.focusBorderColor,
    required this.focusBorderWidth,
    required this.errorBorderColor,
    required this.labelTextStyle,
    required this.hintTextStyle,
    required this.inputTextStyle,
    required this.errorTextStyle,
    required this.cursorColor,
    this.prefixIcon = false,
  });
}

@immutable
class ChipTokens {
  final double height;
  final double heightCompact;
  final double paddingHorizontal;
  final double paddingHorizontalCompact;
  final double borderRadius;
  final double fontSize;
  final FontWeight fontWeight;
  final Color defaultBackground;
  final Color defaultTextColor;
  final Color selectedBackground;
  final Color selectedTextColor;
  final Color hoverBackground;
  final Color pressedBackground;
  final Color disabledBackground;
  final Color disabledTextColor;
  final Color borderColor;
  final double borderWidth;

  const ChipTokens({
    required this.height,
    required this.heightCompact,
    required this.paddingHorizontal,
    required this.paddingHorizontalCompact,
    required this.borderRadius,
    required this.fontSize,
    required this.fontWeight,
    required this.defaultBackground,
    required this.defaultTextColor,
    required this.selectedBackground,
    required this.selectedTextColor,
    required this.hoverBackground,
    required this.pressedBackground,
    required this.disabledBackground,
    required this.disabledTextColor,
    required this.borderColor,
    required this.borderWidth,
  });
}

@immutable
class SheetTokens {
  final double borderRadiusTop;
  final Size handleSize;
  final Color handleColor;
  final Color backgroundColor;
  final Color scrimColor;
  final bool dragHandleVisible;
  final double maxHeightRatio;
  final int elevation;

  const SheetTokens({
    required this.borderRadiusTop,
    required this.handleSize,
    required this.handleColor,
    required this.backgroundColor,
    required this.scrimColor,
    required this.dragHandleVisible,
    required this.maxHeightRatio,
    required this.elevation,
  });
}

@immutable
class DialogTokens {
  final Color backgroundColor;
  final double borderRadius;
  final double padding;
  final String titleStyle;
  final String contentStyle;
  final double actionSpacing;
  final MainAxisAlignment actionAlignment;
  final int elevation;
  final Color scrimColor;

  const DialogTokens({
    required this.backgroundColor,
    required this.borderRadius,
    required this.padding,
    required this.titleStyle,
    required this.contentStyle,
    required this.actionSpacing,
    required this.actionAlignment,
    required this.elevation,
    required this.scrimColor,
  });
}

@immutable
class ToastTokens {
  final Color backgroundColor;
  final double borderRadius;
  final EdgeInsets padding;
  final String textStyle;
  final double iconSize;
  final int elevation;
  final Duration duration;
  final Duration animationDuration;

  const ToastTokens({
    required this.backgroundColor,
    required this.borderRadius,
    required this.padding,
    required this.textStyle,
    required this.iconSize,
    required this.elevation,
    required this.duration,
    required this.animationDuration,
  });
}

@immutable
class TabTokens {
  final double height;
  final double indicatorHeight;
  final Color indicatorColor;
  final String labelStyle;
  final String unselectedLabelStyle;
  final Color labelColor;
  final Color unselectedLabelColor;
  final double indicatorBorderRadius;
  final Color? backgroundColor;
  final Color dividerColor;
  final double dividerHeight;

  const TabTokens({
    required this.height,
    required this.indicatorHeight,
    required this.indicatorColor,
    required this.labelStyle,
    required this.unselectedLabelStyle,
    required this.labelColor,
    required this.unselectedLabelColor,
    required this.indicatorBorderRadius,
    this.backgroundColor,
    required this.dividerColor,
    required this.dividerHeight,
  });
}

@immutable
class AvatarTokens {
  final Map<String, double> sizes;
  final double borderRadius;
  final double ringWidth;
  final Color ringColor;
  final Color placeholderColor;
  final double placeholderIconSize;

  const AvatarTokens({
    required this.sizes,
    required this.borderRadius,
    required this.ringWidth,
    required this.ringColor,
    required this.placeholderColor,
    required this.placeholderIconSize,
  });
}

@immutable
class BadgeTokens {
  final double minSize;
  final double maxSize;
  final double paddingHorizontal;
  final double fontSize;
  final FontWeight fontWeight;
  final double borderRadius;
  final Color backgroundColor;
  final Color textColor;
  final Color borderColor;
  final double borderWidth;

  const BadgeTokens({
    required this.minSize,
    required this.maxSize,
    required this.paddingHorizontal,
    required this.fontSize,
    required this.fontWeight,
    required this.borderRadius,
    required this.backgroundColor,
    required this.textColor,
    required this.borderColor,
    required this.borderWidth,
  });
}

@immutable
class ListItemTokens {
  final double height;
  final double heightCompact;
  final double heightDense;
  final double paddingHorizontal;
  final double paddingVertical;
  final double iconSize;
  final double iconSpacing;
  final String titleStyle;
  final String subtitleStyle;
  final Color dividerColor;
  final double dividerHeight;
  final double dividerIndent;
  final Color hoverColor;
  final Color pressedColor;

  const ListItemTokens({
    required this.height,
    required this.heightCompact,
    required this.heightDense,
    required this.paddingHorizontal,
    required this.paddingVertical,
    required this.iconSize,
    required this.iconSpacing,
    required this.titleStyle,
    required this.subtitleStyle,
    required this.dividerColor,
    required this.dividerHeight,
    required this.dividerIndent,
    required this.hoverColor,
    required this.pressedColor,
  });
}

@immutable
class SliderTokens {
  final double trackHeight;
  final Color activeTrackColor;
  final Color inactiveTrackColor;
  final double thumbRadius;
  final Color thumbColor;
  final Color thumbShadowColor;
  final Color overlayColor;
  final String valueIndicatorStyle;

  const SliderTokens({
    required this.trackHeight,
    required this.activeTrackColor,
    required this.inactiveTrackColor,
    required this.thumbRadius,
    required this.thumbColor,
    required this.thumbShadowColor,
    required this.overlayColor,
    required this.valueIndicatorStyle,
  });
}

@immutable
class ProgressTokens {
  final double height;
  final double borderRadius;
  final Color trackColor;
  final Color progressColor;
  final Duration animationDuration;
  final double? strokeWidth;

  const ProgressTokens({
    required this.height,
    required this.borderRadius,
    required this.trackColor,
    required this.progressColor,
    required this.animationDuration,
    this.strokeWidth,
  });
}