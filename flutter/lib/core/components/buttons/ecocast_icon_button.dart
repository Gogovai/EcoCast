import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Icon Button — Compact icon-only actions
/// Variants: default, tonal, outlined
enum EcoCastIconButtonVariant { default_, tonal, outlined }

class EcoCastIconButton extends StatefulWidget {
  const EcoCastIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.variant = EcoCastIconButtonVariant.default_,
    this.size = EcoCastIconButtonSize.medium,
    this.semanticLabel,
    this.tooltip,
    this.showBadge = false,
    this.badgeCount = 0,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final EcoCastIconButtonVariant variant;
  final EcoCastIconButtonSize size;
  final String? semanticLabel;
  final String? tooltip;
  final bool showBadge;
  final int badgeCount;

  @override
  State<EcoCastIconButton> createState() => _EcoCastIconButtonState();
}

class _EcoCastIconButtonState extends State<EcoCastIconButton> {
  bool _isPressed = false;
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;
    final motion = DesignTokens.motion;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDisabled = widget.onPressed == null;

    final (btnSize, iconSize, btnRadius) = switch (widget.size) {
      EcoCastIconButtonSize.large => (spacing.iconButtonSize, 24.0, radius.buttonMini),
      EcoCastIconButtonSize.medium => (spacing.iconButtonSizeCompact ?? 36, 20.0, radius.buttonMini),
      EcoCastIconButtonSize.small => (spacing.iconButtonSizeMini ?? 28, 18.0, radius.xs),
    };

    final (bgColor, fgColor) = _resolveColors(semantic, isDisabled, _isPressed, _isHovered);

    final button = Semantics(
      label: widget.semanticLabel ?? 'Button',
      button: true,
      enabled: !isDisabled,
      child: Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: GestureDetector(
            onTapDown: isDisabled ? null : (_) => setState(() => _isPressed = true),
            onTapUp: isDisabled ? null : (_) => setState(() => _isPressed = false),
            onTapCancel: () => setState(() => _isPressed = false),
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: motion.press.duration,
              curve: motion.press.curve,
              transform: _isPressed && !isDisabled
                  ? (Matrix4.identity()
                    ..scaleByDouble(
                      motion.pressScale,
                      motion.pressScale,
                      motion.pressScale,
                      1,
                    ))
                  : Matrix4.identity(),
              width: btnSize,
              height: btnSize,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(btnRadius),
                border: variantHasBorder
                    ? Border.all(color: semantic.borderDefault.withValues(alpha: isDark ? 0.15 : 0.1))
                    : null,
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: Icon(
                      widget.icon,
                      size: iconSize,
                      color: fgColor,
                    ),
                  ),
                  if (widget.showBadge && widget.badgeCount > 0)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        decoration: BoxDecoration(
                          color: DesignTokens.colors.error,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? DesignTokens.colors.background : Colors.white,
                            width: 1.5,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            widget.badgeCount > 99 ? '99+' : '${widget.badgeCount}',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return widget.tooltip != null ? Tooltip(message: widget.tooltip!, child: button) : button;
  }

  bool get variantHasBorder => widget.variant == EcoCastIconButtonVariant.outlined;

  (Color, Color) _resolveColors(SemanticTokens semantic, bool disabled, bool pressed, bool hovered) {
    if (disabled) {
      return (Colors.transparent, semantic.textQuaternary);
    }
    switch (widget.variant) {
      case EcoCastIconButtonVariant.default_:
        if (pressed) return (semantic.bgPressed, semantic.textPrimary);
        if (hovered) return (semantic.bgHover, semantic.textPrimary);
        return (Colors.transparent, semantic.textSecondary);
      case EcoCastIconButtonVariant.tonal:
        if (pressed) return (semantic.actionPrimaryPressed.withValues(alpha: 0.2), semantic.actionPrimary);
        if (hovered) return (semantic.actionPrimary.withValues(alpha: 0.15), semantic.actionPrimary);
        return (semantic.actionPrimary.withValues(alpha: 0.1), semantic.actionPrimary);
      case EcoCastIconButtonVariant.outlined:
        if (pressed) return (semantic.bgPressed, semantic.textPrimary);
        if (hovered) return (semantic.bgHover, semantic.textPrimary);
        return (Colors.transparent, semantic.textSecondary);
    }
  }
}

enum EcoCastIconButtonSize { large, medium, small }