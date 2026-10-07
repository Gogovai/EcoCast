import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Bottom Sheet — Standard, Modal variants
enum EcoCastBottomSheetVariant { standard, modal }

class EcoCastBottomSheet extends StatelessWidget {
  const EcoCastBottomSheet({
    super.key,
    required this.child,
    this.variant = EcoCastBottomSheetVariant.standard,
    this.title,
    this.subtitle,
    this.showDragHandle = true,
    this.isDismissible = true,
    this.enableDrag = true,
    this.onClosing,
    this.maxHeightRatio = 0.88,
    this.shape,
  });

  final Widget child;
  final EcoCastBottomSheetVariant variant;
  final String? title;
  final String? subtitle;
  final bool showDragHandle;
  final bool isDismissible;
  final bool enableDrag;
  final VoidCallback? onClosing;
  final double maxHeightRatio;
  final ShapeBorder? shape;

  @override
  Widget build(BuildContext context) {
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final sheetTokens = _getSheetTokens(variant);

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * maxHeightRatio,
        ),
        decoration: BoxDecoration(
          color: semantic.bgSurface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(sheetTokens.borderRadiusTop)),
          boxShadow: DesignTokens.elevation.level4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDragHandle) _buildDragHandle(isDark),
            if (title != null || subtitle != null) _buildHeader(isDark),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: spacing.xl),
                child: child,
              ),
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + spacing.lg),
          ],
        ),
      ),
    );
  }

  Widget _buildDragHandle(bool isDark) {
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;

    return Container(
      margin: EdgeInsets.only(top: spacing.xs),
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: semantic.textQuaternary.withValues(alpha: isDark ? 0.3 : 0.5),
          borderRadius: BorderRadius.circular(radius.hairline),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    final spacing = DesignTokens.spacing;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.xl,
        spacing.md,
        spacing.xl,
        spacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: DesignTokens.typography.titleLarge.copyWith(
                      fontWeight: FontWeight.w800,
                      color: DesignTokens.semantic.textPrimary,
                    ),
                  ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: DesignTokens.typography.captionMedium.copyWith(
                      color: DesignTokens.semantic.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  SheetTokens _getSheetTokens(EcoCastBottomSheetVariant variant) {
    final tokens = DesignTokens.components;
    switch (variant) {
      case EcoCastBottomSheetVariant.standard:
        return tokens.bottomSheet;
      case EcoCastBottomSheetVariant.modal:
        return tokens.modalSheet;
    }
  }
}
