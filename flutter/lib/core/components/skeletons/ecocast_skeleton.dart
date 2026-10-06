import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../../theme/design_tokens.dart';

/// EcoCast Skeleton — Block, Card, List, Avatar, Text variants
enum EcoCastSkeletonVariant { block, card, list, avatar, text, circular }

class EcoCastSkeleton extends StatelessWidget {
  const EcoCastSkeleton({
    super.key,
    this.variant = EcoCastSkeletonVariant.block,
    this.width,
    this.height,
    this.borderRadius,
    this.count = 1,
    this.spacing = 12,
    this.showAnimation = true,
  });

  final EcoCastSkeletonVariant variant;
  final double? width;
  final double? height;
  final double? borderRadius;
  final int count;
  final double spacing;
  final bool showAnimation;

  @override
  Widget build(BuildContext context) {
    final semantic = DesignTokens.semantic;
    final radius = DesignTokens.radius;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final baseColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.06);
    final highlightColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);

    Widget skeleton = _buildSkeleton(baseColor, highlightColor, isDark);

    if (count > 1) {
      return Column(
        children: List.generate(count, (i) => Padding(
          padding: EdgeInsets.only(bottom: i == count - 1 ? 0 : spacing),
          child: skeleton,
        )),
      );
    }

    return skeleton;
  }

  Widget _buildSkeleton(Color baseColor, Color highlightColor, bool isDark) {
    final radius = DesignTokens.radius;

    switch (variant) {
      case EcoCastSkeletonVariant.block:
        return Container(
          width: width ?? double.infinity,
          height: height ?? 20,
          decoration: BoxDecoration(
            color: baseColor,
            borderRadius: BorderRadius.circular(borderRadius ?? radius.card),
          ),
        );
      case EcoCastSkeletonVariant.card:
        return Container(
          width: width ?? double.infinity,
          height: height ?? 180,
          decoration: BoxDecoration(
            color: baseColor,
            borderRadius: BorderRadius.circular(borderRadius ?? radius.card),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
              width: 0.5,
            ),
          ),
        );
      case EcoCastSkeletonVariant.list:
        return Row(
          children: [
            Container(
              width: height ?? 56,
              height: height ?? 56,
              decoration: BoxDecoration(
                color: baseColor,
                borderRadius: BorderRadius.circular(borderRadius ?? radius.thumb),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    height: 16,
                    decoration: BoxDecoration(
                      color: baseColor,
                      borderRadius: BorderRadius.circular(radius.xs),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 120,
                    height: 12,
                    decoration: BoxDecoration(
                      color: baseColor,
                      borderRadius: BorderRadius.circular(radius.xs),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      case EcoCastSkeletonVariant.avatar:
        return Container(
          width: width ?? 48,
          height: height ?? 48,
          decoration: BoxDecoration(
            color: baseColor,
            shape: BoxShape.circle,
          ),
        );
      case EcoCastSkeletonVariant.text:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: width ?? 200,
              height: 16,
              decoration: BoxDecoration(
                color: baseColor,
                borderRadius: BorderRadius.circular(radius.xs),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: width != null ? width! * 0.7 : 160,
              height: 12,
              decoration: BoxDecoration(
                color: baseColor,
                borderRadius: BorderRadius.circular(radius.xs),
              ),
            ),
          ],
        );
      case EcoCastSkeletonVariant.circular:
        return Container(
          width: width ?? 40,
          height: height ?? 40,
          decoration: BoxDecoration(
            color: baseColor,
            shape: BoxShape.circle,
          ),
        );
    }
  }
}

/// Shimmer wrapper for animated skeletons
class EcoCastShimmer extends StatelessWidget {
  const EcoCastShimmer({
    super.key,
    required this.child,
    this.enabled = true,
    this.period = const Duration(milliseconds: 1500),
    this.angle = 0.5,
  });

  final Widget child;
  final bool enabled;
  final Duration period;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.06);
    final highlightColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);

    if (!enabled) return child;

    return Shimmer.fromColors(
      baseColor: baseColor,
      highlightColor: highlightColor,
      period: period,
      direction: ShimmerDirection.ltr,
      child: child,
    );
  }
}