import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Text Field — Default, Search variants
/// All states: default, focused, error, disabled
enum EcoCastTextFieldVariant { default_, search }

class EcoCastTextField extends StatefulWidget {
  const EcoCastTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.enabled = true,
    this.readOnly = false,
    this.maxLines = 1,
    this.maxLength,
    this.autofillHints,
    this.variant = EcoCastTextFieldVariant.default_,
    this.semanticLabel,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final TextInputType keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final bool enabled;
  final bool readOnly;
  final int maxLines;
  final int? maxLength;
  final Iterable<String>? autofillHints;
  final EcoCastTextFieldVariant variant;
  final String? semanticLabel;

  @override
  State<EcoCastTextField> createState() => _EcoCastTextFieldState();
}

class _EcoCastTextFieldState extends State<EcoCastTextField> {
  late FocusNode _focusNode;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    setState(() => _isFocused = _focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTokens.components;
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDisabled = !widget.enabled;

    final inputTokens = _getInputTokens(widget.variant);
    final bgColor = _resolveBgColor(semantic, isDisabled);
    final borderColor = _resolveBorderColor(semantic, _isFocused, isDisabled);
    final focusedBorderColor = _resolveFocusedBorderColor(semantic, _isFocused);
    final errorBorderColor = semantic.borderError;

    final field = Semantics(
      label: widget.semanticLabel ?? widget.label ?? 'Text field',
      textField: true,
      enabled: widget.enabled,
      child: TextFormField(
        controller: widget.controller,
        focusNode: _focusNode,
        obscureText: widget.obscureText,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        onChanged: widget.onChanged,
        onFieldSubmitted: widget.onSubmitted,
        validator: widget.validator,
        enabled: widget.enabled,
        readOnly: widget.readOnly,
        maxLines: widget.maxLines,
        maxLength: widget.maxLength,
        autofillHints: widget.autofillHints,
        style: DesignTokens.typography.bodyLarge.copyWith(
          color: isDisabled ? semantic.textQuaternary : semantic.textPrimary,
        ),
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          hintStyle: DesignTokens.typography.bodyMedium.copyWith(
            color: semantic.textTertiary,
          ),
          labelStyle: DesignTokens.typography.bodyMedium.copyWith(
            color: _isFocused ? semantic.actionPrimary : semantic.textSecondary,
          ),
          floatingLabelStyle: DesignTokens.typography.labelMedium.copyWith(
            color: semantic.actionPrimary,
            fontWeight: FontWeight.w600,
          ),
          errorStyle: DesignTokens.typography.captionMedium.copyWith(
            color: semantic.statusError,
            fontWeight: FontWeight.w600,
          ),
          filled: true,
          fillColor: bgColor,
          contentPadding: EdgeInsets.symmetric(
            horizontal: inputTokens.paddingHorizontal,
            vertical: inputTokens.paddingVertical,
          ),
          prefixIcon: widget.prefixIcon != null
              ? Padding(
                  padding: EdgeInsets.only(
                    left: spacing.l,
                    right: spacing.s,
                  ),
                  child: Icon(
                    widget.prefixIcon,
                    size: 20,
                    color: _isFocused ? semantic.actionPrimary : semantic.textTertiary,
                  ),
                )
              : null,
          suffixIcon: widget.suffixIcon != null
              ? Padding(
                  padding: EdgeInsets.only(right: spacing.s),
                  child: IconTheme(
                    data: IconThemeData(
                      size: 20,
                      color: _isFocused ? semantic.actionPrimary : semantic.textTertiary,
                    ),
                    child: widget.suffixIcon!,
                  ),
                )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputTokens.borderRadius),
            borderSide: BorderSide(color: borderColor, width: inputTokens.borderWidth),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputTokens.borderRadius),
            borderSide: BorderSide(color: borderColor, width: inputTokens.borderWidth),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputTokens.borderRadius),
            borderSide: BorderSide(color: focusedBorderColor, width: inputTokens.focusBorderWidth),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputTokens.borderRadius),
            borderSide: BorderSide(color: errorBorderColor, width: inputTokens.borderWidth),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputTokens.borderRadius),
            borderSide: BorderSide(color: errorBorderColor, width: inputTokens.focusBorderWidth),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(inputTokens.borderRadius),
            borderSide: BorderSide(
              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
              width: inputTokens.borderWidth,
            ),
          ),
        ),
      ),
    );

    return field;
  }

  _InputVariantTokens _getInputTokens(EcoCastTextFieldVariant variant) {
    final tokens = DesignTokens.components;
    switch (variant) {
      case EcoCastTextFieldVariant.default_:
        return tokens.inputDefault;
      case EcoCastTextFieldVariant.search:
        return tokens.inputSearch;
    }
  }

  Color _resolveBgColor(SemanticTokens semantic, bool disabled) {
    if (disabled) return semantic.bgSurface.withValues(alpha: 0.5);
    return semantic.bgSurfaceSubtle;
  }

  Color _resolveBorderColor(SemanticTokens semantic, bool focused, bool disabled) {
    if (disabled) {
      return isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.06);
    }
    if (focused) return semantic.borderFocus;
    return semantic.borderDefault;
  }

  Color _resolveFocusedBorderColor(SemanticTokens semantic, bool focused) {
    return focused ? semantic.borderFocus : Colors.transparent;
  }

  bool get isDark => Theme.of(context).brightness == Brightness.dark;
}

class _InputVariantTokens {
  const _InputVariantTokens({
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
  });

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
}