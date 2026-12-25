import '../../../core/widgets/skeleton.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  static BoxDecoration circleDec({Color? bg, Color? borderColor}) =>
      BoxDecoration(
        color: bg ?? card,
        shape: BoxShape.circle,
        border: borderColor != null
            ? Border.all(color: borderColor, width: 1)
            : null,
      );
}

// ─────────────────────────────────────────────────────────────
// Interaction primitives
//
// The UXMagic frames are built from filled surfaces, so every
// tappable element must (a) give visible press feedback, (b) expose a
// semantics node so screen readers announce it, and (c) meet the 44pt
// minimum touch target. These widgets centralise that contract so
// individual screens cannot regress it.
// ─────────────────────────────────────────────────────────────

/// Ripple + haptics + semantics + minimum touch target.
///
/// Uses [Material] + [InkWell] rather than a decorated [Container] so the
/// ink splash renders *above* the fill colour instead of being hidden
/// behind it — the reason plain `Container` buttons look dead on tap.
class CRPressable extends StatelessWidget {
  const CRPressable({
    super.key,
    required this.onTap,
    required this.child,
    this.semanticLabel,
    this.tooltip,
    this.enabled = true,
    this.borderRadius = CR.radiusButton,
    this.color = CR.secondary,
    this.borderColor = CR.border,
    this.padding,
    this.minWidth = 44,
    this.minHeight = 44,
    this.expand = false,
    this.elevated = false,
    this.rippleColor,
  });

  final VoidCallback? onTap;
  final Widget child;
  final String? semanticLabel;
  final String? tooltip;
  final bool enabled;
  final double borderRadius;
  final Color color;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final double minWidth;
  final double minHeight;

  /// Stretch to the full width of the parent and centre [child].
  final bool expand;

  /// Draw the themed drop shadow used by cards in the frames.
  final bool elevated;

  final Color? rippleColor;

  @override
  Widget build(BuildContext context) {
    final interactive = enabled && onTap != null;
    final radius = BorderRadius.circular(borderRadius);
    // Dark fills get a light splash, light fills get a dark one, so the
    // feedback is visible on both the red primary button and dark cards.
    final splash =
        rippleColor ??
        (color.computeLuminance() > 0.5
            ? const Color(0x14000000)
            : const Color(0x1FFFFFFF));

    Widget content = ConstrainedBox(
      constraints: BoxConstraints(minWidth: minWidth, minHeight: minHeight),
      child: Padding(
        padding: padding ?? EdgeInsets.zero,
        child: expand
            ? SizedBox(
                width: double.infinity,
                child: Center(child: child),
              )
            : child,
      ),
    );

    content = Material(
      color: color,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: interactive
            ? () {
                HapticFeedback.selectionClick();
                onTap!.call();
              }
            : null,
        borderRadius: radius,
        splashColor: splash,
        highlightColor: splash,
        child: content,
      ),
    );

    // Material can't draw a themed side + shadow, so the border/shadow live
    // on an outer box while Material stays transparent-free above it.
    if (borderColor != null || elevated) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: borderColor != null
              ? Border.all(color: borderColor!, width: 1)
              : null,
          boxShadow: elevated
              ? const [
                  BoxShadow(
                    color: Color(0x1A000000),
                    blurRadius: 6,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: content,
      );
    }

    content = Semantics(
      button: true,
      enabled: interactive,
      label: semanticLabel,
      child: content,
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      content = Tooltip(message: tooltip!, child: content);
    }

    return Opacity(opacity: interactive ? 1 : 0.5, child: content);
  }
}

/// Circular icon button used in headers and stage controls.
class CRCircleButton extends StatelessWidget {
  const CRCircleButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.semanticLabel,
    this.tooltip,
    this.badge,
    this.size = 44,
    this.iconSize = 20,
    this.background = CR.card,
    this.borderColor = CR.border,
    this.foreground = CR.cardForeground,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final String? tooltip;

  /// When non-null and greater than zero, renders a count badge.
  final int? badge;

  final double size;
  final double iconSize;
  final Color background;
  final Color? borderColor;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final showBadge = badge != null && badge! > 0;
    return CRCircleButtonShell(
      size: size,
      showBadge: showBadge,
      badgeCount: badge ?? 0,
      child: CRPressable(
        onTap: onPressed,
        enabled: onPressed != null,
        semanticLabel: semanticLabel ?? tooltip,
        tooltip: tooltip,
        borderRadius: size / 2,
        color: background,
        borderColor: borderColor,
        minWidth: size,
        minHeight: size,
        child: Icon(icon, size: iconSize, color: foreground),
      ),
    );
  }
}

/// Lays the badge outside the tap target so it never shrinks the touch area.
class CRCircleButtonShell extends StatelessWidget {
  const CRCircleButtonShell({
    super.key,
    required this.size,
    required this.showBadge,
    required this.badgeCount,
    required this.child,
  });

  final double size;
  final bool showBadge;
  final int badgeCount;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!showBadge) return SizedBox(width: size, height: size, child: child);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            top: -4,
            right: -4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: const BoxDecoration(
                color: CR.primary,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                badgeCount > 99 ? '99+' : '$badgeCount',
                style: CR.labelPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum CRButtonVariant {
  /// Filled brand red — the single most important action on a screen.
  primary,

  /// Dark filled surface with a hairline border.
  secondary,

  /// Transparent surface with a hairline border.
  outline,

  /// Filled destructive fill.
  danger,

  /// Transparent with a red hairline border ("Remove from stage").
  dangerOutline,

  /// Text-only action, used for inline links such as "See all".
  ghost,
}

/// Label button covering every action style in the frames.
class CRButton extends StatelessWidget {
  const CRButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = CRButtonVariant.primary,
    this.expand = false,
    this.height = 44,
    this.borderRadius = 12,
    this.fontSize = 14,
    this.busy = false,
    this.semanticLabel,
    this.tooltip,
    this.iconTrailing = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Places [icon] after the label ("Next ›" instead of "‹ Previous").
  final bool iconTrailing;
  final CRButtonVariant variant;
  final bool expand;
  final double height;
  final double borderRadius;
  final double fontSize;

  /// Swaps the label for a spinner while an async action is in flight.
  final bool busy;

  final String? semanticLabel;

  /// Long-press / hover hint. Falls back to nothing when omitted.
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    late final Color bg;
    late final Color? br;
    late final Color fg;
    switch (variant) {
      case CRButtonVariant.primary:
        bg = CR.primary;
        br = null;
        fg = CR.primaryForeground;
      case CRButtonVariant.secondary:
        bg = CR.secondary;
        br = CR.border;
        fg = CR.cardForeground;
      case CRButtonVariant.outline:
        bg = CR.card;
        br = CR.border;
        fg = CR.cardForeground;
      case CRButtonVariant.danger:
        bg = CR.primary;
        br = null;
        fg = Colors.white;
      case CRButtonVariant.dangerOutline:
        bg = CR.card;
        br = CR.primary;
        fg = CR.primaryText;
      case CRButtonVariant.ghost:
        bg = Colors.transparent;
        br = null;
        fg = CR.primaryText;
    }

    final bool interactive = onPressed != null && !busy;

    return CRPressable(
      onTap: interactive ? onPressed : null,
      enabled: interactive,
      semanticLabel: semanticLabel ?? label,
      tooltip: tooltip,
      borderRadius: borderRadius,
      color: bg,
      borderColor: br,
      expand: expand,
      minWidth: expand ? 0 : 44,
      minHeight: height,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: height,
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy) ...[
              SizedBox(
                width: 16,
                height: 16,
                child: SkeletonBusy(),
              ),
              const SizedBox(width: 8),
            ] else if (icon != null && !iconTrailing) ...[
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: CR.font,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            if (icon != null && iconTrailing && !busy) ...[
              const SizedBox(width: 8),
              Icon(icon, size: 16, color: fg),
            ],
          ],
        ),
      ),
    );
  }
}

/// Animated pill switch ("Send greeting on join", "Call-ins").
class CRToggle extends StatelessWidget {
  const CRToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final interactive = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: interactive,
      label: semanticLabel,
      child: CRPressable(
        onTap: interactive ? () => onChanged!(!value) : null,
        enabled: interactive,
        borderRadius: 999,
        color: value ? CR.primary : CR.secondary,
        borderColor: value ? null : CR.border,
        minWidth: 48,
        minHeight: 28,
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: value ? CR.background : CR.cardForeground,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
