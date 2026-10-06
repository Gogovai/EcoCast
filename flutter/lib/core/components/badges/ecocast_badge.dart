import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Badge — Status, Count, Label variants
enum EcoCastBadgeVariant { status, count, label }

class EcoCastBadge extends StatelessWidget {
  const EcoCastBadge({
    super.key,
    required this.text,
    this.variant = EcoCastBadgeVariant.status,
    this.color,
    this.textColor,
    this.icon,
    this.size = EcoCastBadgeSize.medium,
    this.maxCharacters,
  });

  final String text;
  final EcoCastBadgeVariant variant;
  final Color? color;
  final Color? textColor;
  final IconData? icon;
  final EcoCastBadgeSize size;
  final int? maxCharacters;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTokens.components;
    final semantic = DesignTokens.semantic;
    final spacing = DesignTokens.spacing;
    final radius = DesignTokens.radius;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final badgeTokens = tokens.badge;
    final displayText = maxCharacters != null && text.length > maxCharacters!
        ? '${text.substring(0, maxCharacters!)}…'
        : text;

    final bgColor = color ?? _resolveBgColor(semantic, variant);
    final fgColor = textColor ?? _resolveFgColor(semantic, variant);
    final fontSize = _resolveFontSize(size);
    final padding = _resolvePadding(size);
    final minHeight = _resolveMinHeight(size);

    return Container(
      constraints: BoxConstraints(minWidth: minHeight, minHeight: minHeight),
      padding: EdgeInsets.symmetric(horizontal: padding, vertical: size == EcoCastBadgeSize.small ? 1 : 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(badgeTokens.borderRadius),
        border: Border.all(
          color: badgeTokens.borderColor,
          width: badgeTokens.borderWidth,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize, color: fgColor),
            SizedBox(width: spacing.xxs),
          ],
          Flexible(
            child: Text(
              displayText,
              style: DesignTokens.typography.captionLarge.copyWith(
                fontSize: fontSize,
                fontWeight: badgeTokens.fontWeight,
                color: fgColor,
                height: 1,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Color _resolveBgColor(SemanticTokens semantic, EcoCastBadgeVariant variant) {
    switch (variant) {
      case EcoCastBadgeVariant.status:
        return semantic.statusError;
      case EcoCastBadgeVariant.count:
        return semantic.actionSecondary;
      case EcoCastBadgeVariant.label:
        return semantic.actionPrimary.withValues(alpha: 0.15);
    }
  }

  Color _resolveFgColor(SemanticTokens semantic, EcoCastBadgeVariant variant) {
    switch (variant) {
      case EcoCastBadgeVariant.status:
        return Colors.white;
      case EcoCastBadgeVariant.count:
        return semantic.textOnAccent;
      case EcoCastBadgeVariant.label:
        return semantic.actionPrimary;
    }
  }

  double _resolveFontSize(EcoCastBadgeSize size) {
    switch (size) {
      case EcoCastBadgeSize.small:
        return 8;
      case EcoCastBadgeSize.medium:
        return 9;
      case EcoCastBadgeSize.large:
        return 10;
    }
  }

  double _resolvePadding(EcoCastBadgeSize size) {
    switch (size) {
      case EcoCastBadgeSize.small:
        return 4;
      case EcoCastBadgeSize.medium:
        return 5;
      case EcoCastBadgeSize.large:
        return 6;
    }
  }

  double _resolveMinHeight(EcoCastBadgeSize size) {
    switch (size) {
      case EcoCastBadgeSize.small:
        return 14;
      case EcoCastBadgeSize.medium:
        return 17;
      case EcoCastBadgeSize.large:
        return 20;
    }
  }
}

enum EcoCastBadgeSize { small, medium, large }