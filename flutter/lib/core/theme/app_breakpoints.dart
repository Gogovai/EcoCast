import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

/// Device tiers used for responsive layout decisions.
enum EcocastScreenType { phone, tablet, desktop }

/// Responsive breakpoint tokens.
/// The app shell mirrors React's fixed 430px phone frame (`AppConstants`);
/// beyond the tablet breakpoint the shell may expand or switch to a wider
/// layout.
abstract final class AppBreakpoints {
  /// React phone-shell width (`AppConstants.phoneShellMaxWidth`).
  static const double shellWidth = AppConstants.phoneShellMaxWidth;

  static const double tablet = 768;
  static const double desktop = 1024;

  /// The device tier for the given context.
  static EcocastScreenType screenTypeOf(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return switch (width) {
      >= desktop => EcocastScreenType.desktop,
      >= tablet => EcocastScreenType.tablet,
      _ => EcocastScreenType.phone,
    };
  }

  static bool isTabletOrWider(BuildContext context) =>
      screenTypeOf(context) != EcocastScreenType.phone;

  static bool isDesktop(BuildContext context) =>
      screenTypeOf(context) == EcocastScreenType.desktop;
}
