import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Opaque panel that uses [AppColors.surface] as a flat background.
///
/// Drop-in for [GlassContainer] — same constructor shape — so live-room
/// surfaces can swap without touching layout code.
class SolidPanel extends StatelessWidget {
  const SolidPanel({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.padding,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: borderRadius,
      ),
      child: Padding(
        padding: padding ?? EdgeInsets.zero,
        child: child,
      ),
    );
  }
}
