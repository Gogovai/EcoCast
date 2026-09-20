import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Flat container — no glass/blur. Solid `#1E1E1E` background with a subtle
/// border. Drop-in replacement for the old `GlassContainer`.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.padding,
  });

  final Widget child;
  final Color? backgroundColor;
  final Color? borderColor;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surface,
        border: Border.all(
          color: borderColor ?? AppColors.border,
        ),
        borderRadius: borderRadius,
      ),
      child: Padding(
        padding: padding ?? EdgeInsets.zero,
        child: child,
      ),
    );
  }
}
