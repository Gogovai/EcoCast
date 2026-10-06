import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Chip — Default, Filter variants
/// All states: default, selected, hover, pressed, disabled
enum EcoCastChipVariant { default_, filter }

class EcoCastChip extends StatefulWidget {
  const EcoCastChip({
    super.key,
    required this.label,
    this.onPressed,
    this.selected = false,
    this.variant = EcoCastChipVariant.default_,
    this.icon,
    this.onDeleted,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final EcoCastChipVariant variant;
  final IconData? icon;
  final VoidCallback? onDeleted;
  final String? semanticLabel;

  @override
  State<EcoCastChip> createState() => _EcoCastChipState();
}

class _EcoCastChipState extends State<EcoCastChip> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTokens.components;
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;
    final motion = DesignTokens.motion;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDisabled = widget.onPressed == null;

    final chipTokens = _getChipTokens(widget.variant);
    final bgColor = _resolveBgColor(semantic, chipTokens, widget.selected, isDisabled, _isPressed, _isHovered);
    final fgColor = _resolveFgColor(semantic, chipTokens, widget.selected, isDisabled);
    final borderColor = _resolveBorderColor(semantic, chipTokens, widget.selected, isDisabled);

    final chip = Semantics(
      label: widget.semanticLabel ?? widget.label,
      button: widget.onPressed != null,
      selected: widget.selected,
      enabled: !isDisabled,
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
                ? Matrix4.identity()..scale(motion.pressScale)
                : Matrix4.identity(),
            height: widget.selected ? chipTokens.height : chipTokens.height,
            padding: EdgeInsets.symmetric(
              horizontal: widget.selected ? chipTokens.paddingHorizontal : chipTokens.paddingHorizontal,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(chipTokens.borderRadius),
              border: Border.all(color: borderColor, width: chipTokens.borderWidth),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 16, color: fgColor),
                  SizedBox(width: spacing.xs),
                ],
                Text(
                  widget.label,
                  style: DesignTokens.typography.labelMedium.copyWith(
                    color: fgColor,
                    fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (widget.onDeleted != null) ...[
                  SizedBox(width: spacing.xs),
                  GestureDetector(
                    onTap: widget.onDeleted,
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: fgColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return chip;
  }

  _ChipVariantTokens _getChipTokens(EcoCastChipVariant variant) {
    final tokens = DesignTokens.components;
    switch (variant) {
      case EcoCastChipVariant.default_:
        return tokens.chipDefault;
      case EcoCastChipVariant.filter:
        return tokens.chipFilter;
    }
  }

  Color _resolveBgColor(SemanticTokens semantic, _ChipVariantTokens tokens, bool selected, bool disabled, bool pressed, bool hovered) {
    if (disabled) return tokens.disabledBackground;
    if (selected) return tokens.selectedBackground;
    if (pressed) return tokens.pressedBackground;
    if (hovered) return tokens.hoverBackground;
    return tokens.defaultBackground;
  }

  Color _resolveFgColor(SemanticTokens semantic, _ChipVariantTokens tokens, bool selected, bool disabled) {
    if (disabled) return tokens.disabledTextColor;
    if (selected) return tokens.selectedTextColor;
    return tokens.defaultTextColor;
  }

  Color _resolveBorderColor(SemanticTokens semantic, _ChipVariantTokens tokens, bool selected, bool disabled) {
    if (disabled) return semantic.borderDefault.withValues(alpha: 0.5);
    return tokens.borderColor;
  }
}

class _ChipVariantTokens {
  const _ChipVariantTokens({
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
}