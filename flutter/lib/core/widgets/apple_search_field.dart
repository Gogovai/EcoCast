import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../icons/icon_sizes.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Apple Music–style search field shared by Home, Discover and Live.
///
/// A soft glass pill with a thin border (no thick outline) that morphs on
/// focus: the border quietly turns the selection accent and the pill lifts a
/// hair. Supports an optional clear button, an inline loading indicator, and
/// an optional [onTap] (used for read-only pills that open a full search
/// surface). Every color resolves from the active theme — nothing is
/// hard-coded, so light and dark both stay legible.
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

  /// Shared externally; the widget owns the controller when null.
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// When provided the field behaves as a read-only pill that opens a search
  /// surface (Home → universal search overlay).
  final VoidCallback? onTap;

  /// Extra callback fired when the clear button is pressed.
  final VoidCallback? onClear;

  final bool autoFocus;
  final bool loading;
  final bool readOnly;

  /// Optional trailing widget (e.g. the voice-search mic) rendered after the
  /// clear button.
  final Widget? trailing;

  @override
  State<AppleSearchField> createState() => _AppleSearchFieldState();
}

class _AppleSearchFieldState extends State<AppleSearchField> {
  late final TextEditingController _controller;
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
  }

  @override
  void didUpdateWidget(covariant AppleSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onTextChanged);
      _controller.removeListener(_onTextChanged);
      // Dispose the previously owned controller (only when it was ours).
      if (oldWidget.controller == null) _controller.dispose();
      _controller = widget.controller ?? TextEditingController();
      _controller.addListener(_onTextChanged);
    }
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
    if (focused != _focused) setState(() => _focused = focused);
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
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
              Icon(
                Icons.search_rounded,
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
              // ── Loading / clear ──────────────────────────────
              if (widget.loading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.accent,
                  ),
                )
              else if (_hasText)
                GestureDetector(
                  onTap: _clear,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.surfaceSoft,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: textSecondary,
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
