import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';

/// Shared EcoCast surface for grouped content and interactive cards.
///
/// The component intentionally stays quiet: surface contrast and spacing do
/// most of the work, while borders and hover feedback remain subtle.
class SurfaceCard extends StatefulWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.radius = AppRadius.l,
    this.padding,
    this.color,
    this.shadow,
    this.hoverable = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final List<BoxShadow>? shadow;
  final bool hoverable;

  @override
  State<SurfaceCard> createState() => _SurfaceCardState();
}

class _SurfaceCardState extends State<SurfaceCard> {
  bool _hovered = false;

  bool get _interactive => widget.onTap != null || widget.onLongPress != null;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(widget.radius);
    final restingShadow = isDark
        ? const <BoxShadow>[]
        : (widget.shadow ?? AppShadows.card);

    final decoration = BoxDecoration(
      color: widget.color ?? AppColors.surface,
      borderRadius: radius,
      border: Border.all(color: AppColors.cardBorder),
      boxShadow: _hovered ? AppShadows.cardHover : restingShadow,
    );

    Widget surface = Ink(
      decoration: decoration,
      child: ClipRRect(
        borderRadius: radius,
        child: widget.padding == null
            ? widget.child
            : Padding(padding: widget.padding!, child: widget.child),
      ),
    );

    if (_interactive) {
      surface = Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          borderRadius: radius,
          hoverColor: AppColors.evergreenBright.withValues(alpha: 0.045),
          splashColor: AppColors.evergreenBright.withValues(alpha: 0.08),
          child: surface,
        ),
      );
    }

    if (widget.hoverable && _interactive) {
      surface = MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          if (mounted) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (mounted) setState(() => _hovered = false);
        },
        child: AnimatedScale(
          scale: _hovered ? 1.006 : 1.0,
          duration: AppAnimations.hover,
          curve: Curves.easeOut,
          child: surface,
        ),
      );
    }

    if (_interactive) {
      surface = Semantics(
        button: true,
        child: surface,
      );
    }

    return surface;
  }
}
