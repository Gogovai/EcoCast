/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Semantic Tokens — Semantic Aliases for Component Usage
///
/// Components reference semantic tokens, never raw color/spacing values.
/// This layer maps design intent to concrete tokens.
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';
import 'color_tokens.dart';
import 'spacing_tokens.dart';
import 'radius_tokens.dart';
import 'typography_tokens.dart';
import 'design_tokens.dart' show DesignTokens;

/// Concrete color values for compile-time constants
abstract class ColorTokensValues {
  // Brand
  static const Color primary = Color(0xFF006B3F);
  static const Color primaryLight = Color(0xFF10B981);
  static const Color primaryDark = Color(0xFF004D2F);
  static const Color onPrimary = Color(0xFF0A1F12);

  static const Color accent = Color(0xFFFFB800);
  static const Color accentLight = Color(0xFFFFD04D);
  static const Color accentDark = Color(0xFFCC9300);
  static const Color onAccent = Color(0xFF1A1A0A);

  static const Color secondary = Color(0xFF6366F1);
  static const Color secondaryLight = Color(0xFF818CF8);
  static const Color onSecondary = Color(0xFFFFFFFF);

  // Surface
  static const Color background = Color(0xFF0D0D12);
  static const Color surface = Color(0xFF14141C);
  static const Color surfaceElevated = Color(0xFF1A1A26);
  static const Color surfaceSubtle = Color(0xFF1E1E2E);
  static const Color surfaceHover = Color(0x14FFFFFF);
  static const Color surfacePressed = Color(0x0DFFFFFF);
  static const Color containerFill = Color(0x0FFFFFFF);

  // Borders
  static const Color border = Color(0xFF2A2A3A);
  static const Color divider = Color(0x14FFFFFF);
  static const Color hairline = Color(0x26FFFFFF);
  static const Color borderFocus = Color(0x3310B981);

  // Text
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB0B0B8);
  static const Color textTertiary = Color(0xFF80808A);
  static const Color textQuaternary = Color(0xFF5A5A64);
  static const Color textInverse = Color(0xFF0D0D12);

  // Status
  static const Color success = Color(0xFF10B981);
  static const Color successLight = Color(0xFF34D399);
  static const Color successDark = Color(0xFF059669);
  static const Color onSuccess = Color(0xFFFFFFFF);

  static const Color warning = Color(0xFFF59E0B);
  static const Color warningLight = Color(0xFFFBBF24);
  static const Color warningDark = Color(0xFFD97706);
  static const Color onWarning = Color(0xFF1A1A0A);

  static const Color error = Color(0xFFEF4444);
  static const Color errorLight = Color(0xFFF87171);
  static const Color errorDark = Color(0xFFDC2626);
  static const Color onError = Color(0xFFFFFFFF);

  static const Color info = Color(0xFF3B82F6);
  static const Color infoLight = Color(0xFF60A5FA);
  static const Color infoDark = Color(0xFF2563EB);
  static const Color onInfo = Color(0xFFFFFFFF);

  // Interactive
  static const Color interactivePrimary = Color(0xFF006B3F);
  static const Color interactivePrimaryHover = Color(0xFF10B981);
  static const Color interactivePrimaryPressed = Color(0xFF004D2F);

  static const Color interactiveSecondary = Color(0xFFFFB800);
  static const Color interactiveSecondaryHover = Color(0xFFFFD04D);
  static const Color interactiveSecondaryPressed = Color(0xFFCC9300);

  static const Color interactiveTertiary = Color(0xFF1A1A26);
  static const Color interactiveTertiaryHover = Color(0x14FFFFFF);
  static const Color interactiveTertiaryPressed = Color(0x0DFFFFFF);

  static const Color interactiveDestructive = Color(0xFFEF4444);
  static const Color interactiveDestructiveHover = Color(0xFFF87171);
  static const Color interactiveDestructivePressed = Color(0xFFDC2626);

  static const Color disabled = Color(0xFF3A3A44);
  static const Color disabledText = Color(0xFF5A5A64);

  // Overlays
  static const Color scrim = Color(0xBF000000);
  static const Color scrimLight = Color(0x99000000);
  static const Color imageOverlay = Color(0x40000000);

  // On-image
  static const Color onImagePrimary = Color(0xFFFFFFFF);
  static const Color onImageSecondary = Color(0xFFB0B0B8);
  static const Color onImageTertiary = Color(0xFF80808A);

  // Live
  static const Color liveRed = Color(0xFFFF3B30);
  static const Color liveRoomScrim = Color(0x66000000);

  // Nav
  static const Color navBarBackground = Color(0xFF0D0D12);
  static const Color navInactive = Color(0xFFB0B0B8);
  static const Color navActive = Color(0xFF10B981);
  static const Color navCapsule = Color(0x1A10B981);
  static const Color navCapsuleBorder = Color(0x3310B981);

  static const Color miniPlayerBg = Color(0xFF14141C);
}

/// Semantic color roles — what the color *means*, not what it *looks like*
class SemanticTokens {
  const SemanticTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // BACKGROUND LAYERS
  // ════════════════════════════════════════════════════════════════════════════
  Color get bgCanvas => DesignTokens.colors.background;
  Color get bgSurface => DesignTokens.colors.surface;
  Color get bgSurfaceElevated => DesignTokens.colors.surfaceElevated;
  Color get bgSurfaceSubtle => DesignTokens.colors.surfaceSubtle;
  Color get bgContainer => DesignTokens.colors.containerFill;
  Color get bgHover => DesignTokens.colors.surfaceHover;
  Color get bgPressed => DesignTokens.colors.surfacePressed;

  // ════════════════════════════════════════════════════════════════════════════
  // BORDERS & DIVIDERS
  // ════════════════════════════════════════════════════════════════════════════
  Color get borderDefault => DesignTokens.colors.border;
  Color get borderSubtle => DesignTokens.colors.divider;
  Color get borderHairline => DesignTokens.colors.hairline;
  Color get borderFocus => DesignTokens.colors.borderFocus;
  Color get borderError => DesignTokens.colors.error;
  Color get borderSuccess => DesignTokens.colors.success;
  Color get borderWarning => DesignTokens.colors.warning;

  // ════════════════════════════════════════════════════════════════════════════
  // TEXT ROLES
  // ════════════════════════════════════════════════════════════════════════════
  Color get textPrimary => DesignTokens.colors.textPrimary;
  Color get textSecondary => DesignTokens.colors.textSecondary;
  Color get textTertiary => DesignTokens.colors.textTertiary;
  Color get textQuaternary => DesignTokens.colors.textQuaternary;
  Color get textInverse => DesignTokens.colors.textInverse;
  Color get textDisabled => DesignTokens.colors.disabledText;
  Color get textLink => DesignTokens.colors.interactivePrimary;
  Color get textOnAccent => DesignTokens.colors.onAccent;
  Color get textOnPrimary => DesignTokens.colors.onPrimary;

  // On-image text (always readable over artwork)
  Color get textOnImagePrimary => DesignTokens.colors.onImagePrimary;
  Color get textOnImageSecondary => DesignTokens.colors.onImageSecondary;
  Color get textOnImageTertiary => DesignTokens.colors.onImageTertiary;

  // ════════════════════════════════════════════════════════════════════════════
  // INTERACTIVE COLORS
  // ════════════════════════════════════════════════════════════════════════════
  Color get actionPrimary => DesignTokens.colors.interactivePrimary;
  Color get actionPrimaryHover => DesignTokens.colors.interactivePrimaryHover;
  Color get actionPrimaryPressed => DesignTokens.colors.interactivePrimaryPressed;

  Color get actionSecondary => DesignTokens.colors.interactiveSecondary;
  Color get actionSecondaryHover => DesignTokens.colors.interactiveSecondaryHover;
  Color get actionSecondaryPressed => DesignTokens.colors.interactiveSecondaryPressed;

  Color get actionTertiary => DesignTokens.colors.interactiveTertiary;
  Color get actionTertiaryHover => DesignTokens.colors.interactiveTertiaryHover;
  Color get actionTertiaryPressed => DesignTokens.colors.interactiveTertiaryPressed;

  Color get actionDestructive => DesignTokens.colors.interactiveDestructive;
  Color get actionDestructiveHover => DesignTokens.colors.interactiveDestructiveHover;
  Color get actionDestructivePressed => DesignTokens.colors.interactiveDestructivePressed;

  Color get actionDisabled => DesignTokens.colors.disabled;
  Color get actionDisabledText => DesignTokens.colors.disabledText;

  // ════════════════════════════════════════════════════════════════════════════
  // STATUS / FEEDBACK
  // ════════════════════════════════════════════════════════════════════════════
  Color get statusSuccess => DesignTokens.colors.success;
  Color get statusSuccessBg => DesignTokens.colors.success.withValues(alpha: 0.1);
  Color get statusSuccessBorder => DesignTokens.colors.success.withValues(alpha: 0.3);
  Color get statusSuccessText => DesignTokens.colors.onSuccess;

  Color get statusWarning => DesignTokens.colors.warning;
  Color get statusWarningBg => DesignTokens.colors.warning.withValues(alpha: 0.1);
  Color get statusWarningBorder => DesignTokens.colors.warning.withValues(alpha: 0.3);
  Color get statusWarningText => DesignTokens.colors.onWarning;

  Color get statusError => DesignTokens.colors.error;
  Color get statusErrorBg => DesignTokens.colors.error.withValues(alpha: 0.1);
  Color get statusErrorBorder => DesignTokens.colors.error.withValues(alpha: 0.3);
  Color get statusErrorText => DesignTokens.colors.onError;

  Color get statusInfo => DesignTokens.colors.info;
  Color get statusInfoBg => DesignTokens.colors.info.withValues(alpha: 0.1);
  Color get statusInfoBorder => DesignTokens.colors.info.withValues(alpha: 0.3);
  Color get statusInfoText => DesignTokens.colors.onInfo;

  // ════════════════════════════════════════════════════════════════════════════
  // OVERLAYS
  // ════════════════════════════════════════════════════════════════════════════
  Color get overlayScrim => DesignTokens.colors.scrim;
  Color get overlayScrimLight => DesignTokens.colors.scrimLight;
  Color get overlayImage => DesignTokens.colors.imageOverlay;

  // ════════════════════════════════════════════════════════════════════════════
  // LIVE ROOM
  // ════════════════════════════════════════════════════════════════════════════
  Color get liveIndicator => DesignTokens.colors.liveRed;
  Color get liveRoomScrim => DesignTokens.colors.liveRoomScrim;

  // ════════════════════════════════════════════════════════════════════════════
  // BOTTOM NAV / MINI PLAYER
  // ════════════════════════════════════════════════════════════════════════════
  Color get navBackground => DesignTokens.colors.navBarBackground;
  Color get navInactive => DesignTokens.colors.navInactive;
  Color get navActive => DesignTokens.colors.navActive;
  Color get navCapsule => DesignTokens.colors.navCapsule;
  Color get navCapsuleBorder => DesignTokens.colors.navCapsuleBorder;
  Color get miniPlayerBackground => DesignTokens.colors.miniPlayerBg;

  // ════════════════════════════════════════════════════════════════════════════
  // SPACING ALIASES
  // ════════════════════════════════════════════════════════════════════════════
  double get spaceIconGap => DesignTokens.spacing.iconGap;
  double get spaceInline => DesignTokens.spacing.inlineGap;
  double get spaceStack => DesignTokens.spacing.stackGap;
  double get spaceComponent => DesignTokens.spacing.componentPadding;
  double get spaceSection => DesignTokens.spacing.sectionGap;
  double get spacePage => DesignTokens.spacing.pageMargin;
  double get spaceCard => DesignTokens.spacing.cardGap;
  double get spaceScreenEdge => DesignTokens.spacing.screenEdge;

  // ════════════════════════════════════════════════════════════════════════════
  // RADIUS ALIASES
  // ════════════════════════════════════════════════════════════════════════════
  double get radiusBadge => DesignTokens.radius.badge;
  double get radiusChip => DesignTokens.radius.chip;
  double get radiusButton => DesignTokens.radius.button;
  double get radiusButtonCompact => DesignTokens.radius.buttonCompact;
  double get radiusInput => DesignTokens.radius.input;
  double get radiusCard => DesignTokens.radius.card;
  double get radiusCardLarge => DesignTokens.radius.cardLarge;
  double get radiusSheet => DesignTokens.radius.sheet;
  double get radiusModal => DesignTokens.radius.modal;
  double get radiusTooltip => DesignTokens.radius.tooltip;
  double get radiusPopover => DesignTokens.radius.popover;
  double get radiusNavCapsule => DesignTokens.radius.navCapsule;
  double get radiusAvatar => DesignTokens.radius.avatar;
  double get radiusFab => DesignTokens.radius.fab;

  // ════════════════════════════════════════════════════════════════════════════
  // TYPOGRAPHY ALIASES
  // ════════════════════════════════════════════════════════════════════════════
  TextStyle get displayLarge => DesignTokens.typography.displayLarge;
  TextStyle get displayMedium => DesignTokens.typography.displayMedium;
  TextStyle get displaySmall => DesignTokens.typography.displaySmall;

  TextStyle get headlineLarge => DesignTokens.typography.headlineLarge;
  TextStyle get headlineMedium => DesignTokens.typography.headlineMedium;
  TextStyle get headlineSmall => DesignTokens.typography.headlineSmall;

  TextStyle get titleLarge => DesignTokens.typography.titleLarge;
  TextStyle get titleMedium => DesignTokens.typography.titleMedium;
  TextStyle get titleSmall => DesignTokens.typography.titleSmall;

  TextStyle get bodyLarge => DesignTokens.typography.bodyLarge;
  TextStyle get bodyMedium => DesignTokens.typography.bodyMedium;
  TextStyle get bodySmall => DesignTokens.typography.bodySmall;

  TextStyle get labelLarge => DesignTokens.typography.labelLarge;
  TextStyle get labelMedium => DesignTokens.typography.labelMedium;
  TextStyle get labelSmall => DesignTokens.typography.labelSmall;

  TextStyle get captionLarge => DesignTokens.typography.captionLarge;
  TextStyle get captionMedium => DesignTokens.typography.captionMedium;
  TextStyle get captionSmall => DesignTokens.typography.captionSmall;

  TextStyle get monoLarge => DesignTokens.typography.monoLarge;
  TextStyle get monoMedium => DesignTokens.typography.monoMedium;
  TextStyle get monoSmall => DesignTokens.typography.monoSmall;

  // Semantic overrides
  TextStyle get headlineOnAccent => DesignTokens.typography.headlineLargeOnAccent;
  TextStyle get titleOnAccent => DesignTokens.typography.titleMediumOnAccent;
  TextStyle get labelOnAccent => DesignTokens.typography.labelLargeOnAccent;
  TextStyle get bodyOnAccent => DesignTokens.typography.bodyMediumOnAccent;
  TextStyle get bodyOnPrimary => DesignTokens.typography.bodyMediumOnPrimary;
  TextStyle get bodyError => DesignTokens.typography.bodyMediumError;
  TextStyle get bodySuccess => DesignTokens.typography.bodyMediumSuccess;
  TextStyle get bodyWarning => DesignTokens.typography.bodyMediumWarning;
  TextStyle get bodyMuted => DesignTokens.typography.bodyMediumMuted;
}