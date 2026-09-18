import 'package:flutter/material.dart';
import '../theme/app_glass.dart';

/// Flat surface primitive retained under the legacy name so existing widgets
/// keep compiling while EcoCast uses a non-glass visual language.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.spec,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.padding,
  });

  final Widget child;
  final GlassSpec? spec;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: borderRadius,
      ),
      padding: padding,
      child: child,
    );
  }
}
