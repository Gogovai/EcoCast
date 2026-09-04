import 'package:flutter/material.dart';

import '../theme/app_blur.dart';
import '../theme/app_glass.dart';

/// Reusable glassmorphism container mirroring the React `.glass-*` recipes.
///
/// Paints blur + saturation behind a tinted, bordered surface with an optional
/// corner radius, padding, and shadow. Defaults to the nav recipe for the
/// current brightness; pass [spec] to pick another recipe explicitly.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.spec,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.padding,
  });

  final Widget child;

  /// Recipe to use; defaults to the nav variant for the current brightness.
  final GlassSpec? spec;

  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final glass = spec ?? AppGlass.navFor(Theme.of(context).brightness);

    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        color: glass.background,
        border: Border.all(color: glass.borderColor),
        borderRadius: borderRadius,
      ),
      child: Padding(
        padding: padding ?? EdgeInsets.zero,
        child: child,
      ),
    );

    surface = ColorFiltered(
      colorFilter: AppBlur.saturation(glass.saturation),
      child: surface,
    );

    surface = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: AppBlur.blur(glass.blurSigma),
        child: surface,
      ),
    );

    if (glass.shadows.isEmpty) return surface;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: glass.shadows,
      ),
      child: surface,
    );
  }
}
