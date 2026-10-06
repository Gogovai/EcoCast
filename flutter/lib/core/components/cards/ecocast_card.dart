import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Card — Default, Elevated, Interactive, Media variants
enum EcoCastCardVariant { default_, elevated, interactive, media }

class EcoCastCard extends StatelessWidget {
  const EcoCastCard({
    super.key,
    required this.child,
    this.variant = EcoCastCardVariant.default_,
    this.onTap,
    this.onLongPress,
    this.padding,
    this.margin = EdgeInsets.zero,
    this.clipBehavior = Clip.antiAlias,
    this.semanticLabel,
  });

  final Widget child;
  final EcoCastCardVariant variant;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry margin;
  final Clip clipBehavior;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTokens.components;
    final semantic = DesignTokens.semantic;
    final radius = DesignTokens.radius;
    final elevation = DesignTokens.elevation;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final cardTokens = _getCardTokens(variant);
    final bgColor = _resolveBgColor(semantic, cardTokens, isDark);
    final borderColor = _resolveBorderColor(semantic, cardTokens, isDark);
    final shadows = _resolveShadows(elevation, cardTokens, isDark);

    final card = Semantics(
      label: semanticLabel,
      button: onTap != null,
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(cardTokens.borderRadius),
        elevation: 0,
        shadowColor: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(cardTokens.borderRadius),
          splashColor: cardTokens.hoverColor,
          highlightColor: cardTokens.pressedColor,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(cardTokens.borderRadius),
              border: Border.all(color: borderColor, width: cardTokens.borderWidth),
              boxShadow: shadows,
            ),
            child: Padding(
              padding: padding ?? EdgeInsets.all(cardTokens.padding),
              child: child,
            ),
          ),
        ),
      ),
    );

    return Container(margin: margin, child: card);
  }

  _CardVariantTokens _getCardTokens(EcoCastCardVariant variant) {
    final tokens = DesignTokens.components;
    switch (variant) {
      case EcoCastCardVariant.default_:
        return tokens.cardDefault;
      case EcoCastCardVariant.elevated:
        return tokens.cardElevated;
      case EcoCastCardVariant.interactive:
        return tokens.cardInteractive;
      case EcoCastCardVariant.media:
        return tokens.cardMedia;
    }
  }

  Color _resolveBgColor(SemanticTokens semantic, _CardVariantTokens tokens, bool isDark) {
    return tokens.backgroundColor;
  }

  Color _resolveBorderColor(SemanticTokens semantic, _CardVariantTokens tokens, bool isDark) {
    return tokens.borderColor;
  }

  List<BoxShadow> _resolveShadows(ElevationTokens elevation, _CardVariantTokens tokens, bool isDark) {
    if (tokens.elevation == 0) return [];
    if (tokens.elevation == 1) return elevation.level1;
    if (tokens.elevation == 2) return elevation.level2;
    if (tokens.elevation == 3) return elevation.level3;
    return elevation.level2;
  }
}

/// EcoCast Media Card — For podcast/episode artwork with content overlay
class EcoCastMediaCard extends StatelessWidget {
  const EcoCastMediaCard({
    super.key,
    required this.imageUrl,
    required this.title,
    this.subtitle,
    this.badge,
    this.onTap,
    this.aspectRatio = 1.0,
    this.borderRadius,
  });

  final String imageUrl;
  final String title;
  final String? subtitle;
  final Widget? badge;
  final VoidCallback? onTap;
  final double aspectRatio;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final semantic = DesignTokens.semantic;
    final radius = DesignTokens.radius;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Semantics(
        label: title,
        button: onTap != null,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(borderRadius ?? radius.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(borderRadius ?? radius.card),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: isDark ? DesignTokens.colors.surfaceSubtle : Colors.grey[200],
                            child: Icon(PhosphorIcons.image, color: semantic.textQuaternary, size: 40),
                          ),
                        )
                      : Container(
                          color: isDark ? DesignTokens.colors.surfaceSubtle : Colors.grey[200],
                          child: Icon(PhosphorIcons.image, color: semantic.textQuaternary, size: 40),
                        ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.7)],
                      ),
                    ),
                  ),
                  if (badge != null)
                    Positioned(
                      top: DesignTokens.spacing.s,
                      left: DesignTokens.spacing.s,
                      child: badge!,
                    ),
                  Positioned(
                    bottom: DesignTokens.spacing.s,
                    left: DesignTokens.spacing.s,
                    right: DesignTokens.spacing.s,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DesignTokens.typography.titleSmall.copyWith(
                            color: semantic.onImagePrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DesignTokens.typography.captionMedium.copyWith(
                              color: semantic.onImageSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardVariantTokens {
  const _CardVariantTokens({
    required this.backgroundColor,
    required this.borderColor,
    required this.borderWidth,
    required this.borderRadius,
    required this.padding,
    required this.elevation,
    required this.hoverElevation,
    required this.hoverColor,
    required this.pressedColor,
  });

  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final double borderRadius;
  final double padding;
  final int elevation;
  final int hoverElevation;
  final Color hoverColor;
  final Color pressedColor;
}