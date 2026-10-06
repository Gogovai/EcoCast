import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Dialog — Standard, Confirmation, Action variants
enum EcoCastDialogVariant { standard, confirmation, action }

class EcoCastDialog extends StatelessWidget {
  const EcoCastDialog({
    super.key,
    required this.child,
    this.variant = EcoCastDialogVariant.standard,
    this.title,
    this.icon,
    this.actions = const [],
    this.onClose,
    this.maxWidth = 560,
  });

  final Widget child;
  final EcoCastDialogVariant variant;
  final String? title;
  final IconData? icon;
  final List<Widget> actions;
  final VoidCallback? onClose;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTokens.components;
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final dialogTokens = _getDialogTokens(variant);

    return Dialog(
      backgroundColor: semantic.bgSurfaceElevated,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.35 : 0.16),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(dialogTokens.borderRadius),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null || icon != null) _buildHeader(isDark, icon),
            Flexible(child: SingleChildScrollView(padding: EdgeInsets.all(spacing.xl), child: child)),
            if (actions.isNotEmpty) _buildActions(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark, IconData? icon) {
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;

    return Container(
      padding: EdgeInsets.fromLTRB(spacing.xl, spacing.xl, spacing.xl, spacing.m),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              padding: const EdgeInsets.all(spacing.s),
              decoration: BoxDecoration(
                color: DesignTokens.colors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(DesignTokens.radius.l),
              ),
              child: Icon(icon, color: DesignTokens.colors.primaryLight, size: 24),
            ),
            SizedBox(width: spacing.m),
          ],
          if (title != null)
            Expanded(
              child: Text(
                title!,
                style: DesignTokens.typography.titleLarge.copyWith(
                  fontWeight: FontWeight.w800,
                  color: semantic.textPrimary,
                ),
              ),
            ),
          if (onClose != null)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: onClose,
              tooltip: 'Close',
            ),
        ],
      ),
    );
  }

  Widget _buildActions(bool isDark) {
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;

    return Container(
      padding: EdgeInsets.fromLTRB(spacing.xl, spacing.m, spacing.xl, spacing.xl),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) SizedBox(width: spacing.s),
            actions[i],
          ],
        ],
      ),
    );
  }

  _DialogVariantTokens _getDialogTokens(EcoCastDialogVariant variant) {
    final tokens = DesignTokens.components;
    return tokens.dialogDefault; // All variants use same base for now
  }
}

class _DialogVariantTokens {
  const _DialogVariantTokens({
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

  final Color backgroundColor;
  final double borderRadius;
  final double padding;
  final String titleStyle;
  final String contentStyle;
  final double actionSpacing;
  final MainAxisAlignment actionAlignment;
  final int elevation;
  final Color scrimColor;
}