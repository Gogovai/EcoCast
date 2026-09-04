import 'package:flutter/material.dart';

/// Breakpoints and sizing tokens for the responsive EcoCast experience.
///
/// The design is phone-first, so every layout is fluid. On tablets and
/// desktops the content is centered and capped at a comfortable width so
/// nothing stretches across the whole viewport, while grids gain columns.
class AppResponsive {
  AppResponsive._();

  /// Tablets and above.
  static const double tablet = 640;

  /// Desktops and above.
  static const double desktop = 1024;

  /// Max width of the content column for feed-style screens (tabs).
  static const double maxContentWidth = 1100;

  /// Comfortable max width for column-based detail screens.
  static const double maxColumnWidth = 800;

  /// Max width for focused single-purpose screens (live room).
  static const double maxNarrowWidth = 720;

  /// Max width of the floating mini player.
  static const double maxMiniPlayerWidth = 560;

  /// Max width of the centered bottom-navigation items.
  static const double maxNavWidth = 640;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktop;

  static bool isTablet(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= tablet && w < desktop;
  }

  static bool isPhone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < tablet;
}

/// Centers a screen's content and caps its width on large displays so rows
/// and grids never stretch across the whole viewport. On phones the content
/// simply fills the screen, identical to the original web design.
class ResponsiveFrame extends StatelessWidget {
  const ResponsiveFrame({
    super.key,
    required this.child,
    this.maxWidth = AppResponsive.maxContentWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
