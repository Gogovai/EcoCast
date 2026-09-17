import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../icons/icon_sizes.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'ecocast_icon.dart';

/// Compact search field shared by Home, Discover and Live.
///
/// Uses the EcoCast icon language and a quiet surface treatment so the field
/// reads consistently in light and dark mode without becoming visually heavy.
class AppleSearchField extends StatefulWidget {
  const AppleSearchField({
    super.key,
    this.controller,
    this.hintText = 'Search',
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.onClear,
    this.autoFocus = false,
    this.loading = false,
    this.readOnly = false,
    this.trailing,
  });

  final TextEditingController? controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final bool autoFocus;
  final bool loading;
  final bool readOnly;
  final Widget? trailing;

  @override
  State<AppleSearchField> createState() => _AppleSearchFieldState();
}

class _AppleSearchFieldState extends State<AppleSearchField> {
  late TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _focused = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChanged);
    _controller.addListener(_onTextChanged);
    _hasText = _controller.text.trim().isNotEmpty;
  }

  @override
  void didUpdateWidget(covariant AppleSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;

    oldWidget.controller?.removeListener(_onTextChanged);
    if (oldWidget.controller == null) _controller.dispose();
    _controller = widget.controller ?? TextEditingController();
    _controller.addListener(_onTextChanged);
    _onTextChanged();
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    _controller.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    final focused = _focusNode.hasFocus;
    if (focused != _focused && mounted) setState(() => _focused = focused);
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText != _hasText && mounted) setState(() => _hasText = hasText);
  }

  void _clear() {
    _controller.clear();
    widget.onChanged?.call('');
    widget.onClear?.call();
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final textSecondary = AppColors.textSecondary;

    return AnimatedContainer(
      duration: AppAnimations.hover,
      curve: Curves.easeOut,
      height: 46,
      decoration: BoxDecoration(
        color: AppColors.containerFill,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: _focused ? AppColors.accentLine : AppColors.cardBorder,
          width: _focused ? 1.1 : 0.8,
        ),
        boxShadow: AppColors.isLight ? AppShadows.cardHover : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: Row(
            children: [
              const SizedBox(width: AppSpacing.m),
              EcoCastIcon(
                EcoCastIconType.search,
                size: AppIconSizes.action,
                color: textSecondary,
              ),
              const SizedBox(width: AppSpacing.sPlus),
              Expanded(
                child: IgnorePointer(
                  ignoring: widget.readOnly || widget.onTap != null,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    readOnly: widget.readOnly || widget.onTap != null,
                    autofocus: widget.autoFocus,
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                    textInputAction: TextInputAction.search,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      hintStyle: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: textSecondary,
                      ),
                      isCollapsed: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              if (widget.loading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (_hasText)
                Semantics(
                  button: true,
                  label: 'Clear search',
                  child: GestureDetector(
                    onTap: _clear,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.surfaceSoft,
                      ),
                      child: Center(
                        child: EcoCastIcon(
                          EcoCastIconType.close,
                          size: 16,
                          color: textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.trailing != null) ...[
                const SizedBox(width: AppSpacing.xs),
                widget.trailing!,
              ],
              const SizedBox(width: AppSpacing.m),
            ],
          ),
        ),
      ),
    );
  }
}
