import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Button — Primary, Secondary, Tertiary, Destructive variants
/// All states: default, hover, pressed, disabled, loading
enum EcoCastButtonVariant { primary, secondary, tertiary, destructive }

enum EcoCastButtonSize { large, medium, small }

class EcoCastButton extends StatefulWidget {
  const EcoCastButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.variant = EcoCastButtonVariant.primary,
    this.size = EcoCastButtonSize.medium,
    this.icon,
    this.iconPosition = EcoCastIconPosition.leading,
    this.isLoading = false,
    this.isFullWidth = false,
    this.semanticLabel,
  });

  final VoidCallback? onPressed;
  final String label;
  final EcoCastButtonVariant variant;
  final EcoCastButtonSize size;
  final IconData? icon;
  final EcoCastIconPosition iconPosition;
  final bool isLoading;
  final bool isFullWidth;
  final String? semanticLabel;

  @override
  State<EcoCastButton> createState() => _EcoCastButtonState();
}

class _EcoCastButtonState extends State<EcoCastButton> {
  bool _isPressed = false;
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTokens.components;
    final semantic = DesignTokens.semantic;
    final isDisabled = widget.onPressed == null || widget.isLoading;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final btnTokens = _getButtonTokens(variant: widget.variant, size: widget.size);
    final bgColor = _resolveBgColor(semantic, btnTokens, isDisabled, _isPressed, _isHovered);
    final fgColor = _resolveFgColor(semantic, btnTokens, isDisabled);
    final borderColor = _resolveBorderColor(semantic, btnTokens, isDisabled);

    final child = widget.isLoading
        ? SizedBox(
            width: btnTokens.iconSize ?? 20,
            height: btnTokens.iconSize ?? 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(fgColor),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null && widget.iconPosition == EcoCastIconPosition.leading) ...[
                Icon(widget.icon, size: btnTokens.iconSize ?? 20, color: fgColor),
                SizedBox(width: DesignTokens.spacing.xs),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontFamily: DesignTokens.typography.buildTextTheme().bodyLarge?.fontFamily ?? 'Inter',
                  fontSize: btnTokens.fontSize,
                  fontWeight: btnTokens.fontWeight,
                  letterSpacing: btnTokens.letterSpacing,
                  color: fgColor,
                ),
              ),
              if (widget.icon != null && widget.iconPosition == EcoCastIconPosition.trailing) ...[
                SizedBox(width: DesignTokens.spacing.xs),
                Icon(widget.icon, size: btnTokens.iconSize ?? 20, color: fgColor),
              ],
            ],
          );

    final button = Semantics(
      label: widget.semanticLabel ?? widget.label,
      button: true,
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
            duration: DesignTokens.motion.press.duration,
            curve: DesignTokens.motion.press.curve,
            transform: _isPressed && !isDisabled
                ? Matrix4.identity()..scale(DesignTokens.motion.pressScale)
                : Matrix4.identity(),
            height: widget.isFullWidth ? null : btnTokens.height,
            constraints: widget.isFullWidth
                ? BoxConstraints(minWidth: double.infinity, minHeight: btnTokens.height)
                : BoxConstraints(minHeight: btnTokens.height),
            padding: EdgeInsets.symmetric(horizontal: btnTokens.paddingHorizontal),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(btnTokens.borderRadius),
              border: borderColor != null ? Border.all(color: borderColor, width: btnTokens.borderWidth) : null,
              boxShadow: btnTokens.elevation > 0
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );

    return widget.isFullWidth ? SizedBox(width: double.infinity, child: button) : button;
  }

  _ButtonVariantTokens _getButtonTokens({required EcoCastButtonVariant variant, required EcoCastButtonSize size}) {
    final tokens = DesignTokens.components;

    switch (variant) {
      case EcoCastButtonVariant.primary:
        return switch (size) {
          EcoCastButtonSize.large => tokens.buttonPrimary,
          EcoCastButtonSize.medium => _scaledButton(tokens.buttonPrimary, height: tokens.buttonPrimary.heightCompact),
          EcoCastButtonSize.small => _scaledButton(tokens.buttonPrimary, height: tokens.buttonPrimary.heightMini),
        };
      case EcoCastButtonVariant.secondary:
        return switch (size) {
          EcoCastButtonSize.large => tokens.buttonSecondary,
          EcoCastButtonSize.medium => _scaledButton(tokens.buttonSecondary, height: tokens.buttonSecondary.heightCompact),
          EcoCastButtonSize.small => _scaledButton(tokens.buttonSecondary, height: tokens.buttonSecondary.heightMini),
        };
      case EcoCastButtonVariant.tertiary:
        return switch (size) {
          EcoCastButtonSize.large => tokens.buttonTertiary,
          EcoCastButtonSize.medium => _scaledButton(tokens.buttonTertiary, height: tokens.buttonTertiary.heightCompact),
          EcoCastButtonSize.small => _scaledButton(tokens.buttonTertiary, height: tokens.buttonTertiary.heightMini),
        };
      case EcoCastButtonVariant.destructive:
        return switch (size) {
          EcoCastButtonSize.large => tokens.buttonDestructive,
          EcoCastButtonSize.medium => _scaledButton(tokens.buttonDestructive, height: tokens.buttonDestructive.heightCompact),
          EcoCastButtonSize.small => _scaledButton(tokens.buttonDestructive, height: tokens.buttonDestructive.heightMini),
        };
    }
  }

  _ButtonVariantTokens _scaledButton(_ButtonVariantTokens base, {required double height}) {
    return _ButtonVariantTokens(
      height: height,
      heightCompact: height,
      heightMini: height,
      paddingHorizontal: base.paddingHorizontal,
      paddingHorizontalCompact: base.paddingHorizontalCompact,
      borderRadius: base.borderRadius,
      fontSize: base.fontSize * 0.9,
      fontWeight: base.fontWeight,
      letterSpacing: base.letterSpacing,
      defaultColor: base.defaultColor,
      defaultTextColor: base.defaultTextColor,
      borderColor: base.borderColor,
      hoverColor: base.hoverColor,
      pressedColor: base.pressedColor,
      disabledColor: base.disabledColor,
      disabledTextColor: base.disabledTextColor,
      disabledBorderColor: base.disabledBorderColor,
      borderWidth: base.borderWidth,
      elevation: base.elevation,
      hoverElevation: base.hoverElevation,
      shadowColor: base.shadowColor,
      iconSize: base.iconSize,
      iconSizeCompact: base.iconSizeCompact,
      iconSizeMini: base.iconSizeMini,
    );
  }

  Color _resolveBgColor(SemanticTokens semantic, _ButtonVariantTokens btn, bool disabled, bool pressed, bool hovered) {
    if (disabled) return btn.disabledColor;
    if (pressed) return btn.pressedColor;
    if (hovered) return btn.hoverColor;
    return btn.defaultColor;
  }

  Color _resolveFgColor(SemanticTokens semantic, _ButtonVariantTokens btn, bool disabled) {
    if (disabled) return btn.disabledTextColor;
    return btn.defaultTextColor;
  }

  Color? _resolveBorderColor(SemanticTokens semantic, _ButtonVariantTokens btn, bool disabled) {
    if (disabled && btn.disabledBorderColor != null) return btn.disabledBorderColor;
    return btn.borderColor;
  }
}

enum EcoCastIconPosition { leading, trailing }

/// Internal button token class matching ComponentTokens
class _ButtonVariantTokens {
  const _ButtonVariantTokens({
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
}