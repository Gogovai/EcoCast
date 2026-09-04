import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';

/// The standard premium card surface used across every screen.
///
/// Consolidates the app's repeated card recipe — surface tint, hairline
/// border, resting shadow (light mode), rounded corners, and anti-aliased
/// content clipping — into one widget so every card reads identically.
///
/// When [onTap] (or [onLongPress]) is provided the card becomes interactive:
/// - **Ripple (Android/Material):** painted by the `InkWell` over the `Ink`
///   decoration, so the splash reads clearly on every surface.
/// - **Hover (Web/Desktop):** the card lifts with a subtle scale + shadow
///   change and a pointer cursor.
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

  /// Tap handler — when provided the card gets ripple + hover feedback.
  final VoidCallback? onTap;

  final VoidCallback? onLongPress;

  /// Corner radius (defaults to the standard card radius `AppRadius.l`).
  final double radius;

  /// Inner padding applied around [child].
  final EdgeInsetsGeometry? padding;

  /// Overrides the surface tint for the current brightness (defaults to
  /// `darkSurface` / `lightSurface`).
  final Color? color;

  /// Overrides the resting shadow (defaults to [AppShadows.card] in light
  /// mode, none in dark mode — dark surfaces lean on borders).
  final List<BoxShadow>? shadow;

  /// Enables hover feedback on pointer devices (desktop/web). Defaults true.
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

    // Dark surfaces lean on hairline borders, never shadows (consistent with
    // the app's dark recipe); light surfaces rest on a soft card shadow.
    final restingShadow = isDark
        ? const <BoxShadow>[]
        : (widget.shadow ?? AppShadows.card);

    final decoration = BoxDecoration(
      color:
          widget.color ?? (AppColors.surface),
      borderRadius: radius,
      border: Border.all(
        color: AppColors.cardBorder,
      ),
      // Cards lift on hover (desktop/web).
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
          hoverColor: AppColors.eco.withValues(alpha: 0.06),
          child: surface,
        ),
      );
    }

    // Hover lift + pointer cursor only make sense on pointer devices, and
    // `MouseRegion` hover events never fire from touch, so this is naturally
    // desktop/web-only.
    if (widget.hoverable && _interactive) {
      surface = MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedScale(
          scale: _hovered ? 1.012 : 1.0,
          duration: AppAnimations.hover,
          curve: Curves.easeOut,
          child: surface,
        ),
      );
    }

    // Wrap interactive cards in semantics so screen readers announce them
    // as tappable buttons.
    if (_interactive) {
      surface = Semantics(
        button: true,
        child: surface,
      );
    }

    return surface;
  }
}
