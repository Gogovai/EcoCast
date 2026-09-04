import 'package:flutter/material.dart';

import 'app_blur.dart';
import 'app_colors.dart';
import 'app_shadows.dart';

/// One glassmorphism recipe — mirrors a `.glass-*` class in `src/index.css`.
class GlassSpec {
  const GlassSpec({
    required this.background,
    required this.blurSigma,
    required this.saturation,
    required this.borderColor,
    this.shadows = const [],
  });

  final Color background;
  final double blurSigma;
  final double saturation;
  final Color borderColor;
  final List<BoxShadow> shadows;
}

/// The complete set of glass recipes from the React source of truth.
///
/// Specs are getters (not `static const`) because their background color
/// resolves to the current brightness mode at call time.
abstract final class AppGlass {
  /// `.glass-light` — hover surfaces (dark-only; mirrors `.glass-dark`).
  static GlassSpec get light => GlassSpec(
    background: AppColors.glassLightBackground,
    blurSigma: AppBlur.glass,
    saturation: AppBlur.saturationGlassLight,
    borderColor: const Color(0x1CFFFFFF),
  );

  /// `.glass-dark` — hover surfaces (blur 24, saturate 160%).
  static GlassSpec get dark => GlassSpec(
    background: AppColors.glassDarkBackground,
    blurSigma: AppBlur.glass,
    saturation: AppBlur.saturationGlass,
    borderColor: const Color(0x1CFFFFFF),
  );

  /// `.glass-nav-light` — legacy alias of the dark nav glass.
  static GlassSpec get navLight => GlassSpec(
    background: AppColors.glassNavLightBackground,
    blurSigma: AppBlur.nav,
    saturation: AppBlur.saturationNav,
    borderColor: const Color(0x1AFFFFFF),
    shadows: AppShadows.navLight,
  );

  /// `.glass-nav-dark` — nav + mini player (blur 40, saturate 180%).
  static GlassSpec get navDark => GlassSpec(
    background: AppColors.glassNavDarkBackground,
    blurSigma: AppBlur.nav,
    saturation: AppBlur.saturationNav,
    borderColor: const Color(0x1AFFFFFF),
    shadows: AppShadows.navDark,
  );

  /// Live-room gift sheet `rgba(13,13,13,0.95)` + `blur(20px)`.
  static GlassSpec get sheet => GlassSpec(
    background: AppColors.glassSheetBackground,
    blurSigma: AppBlur.sheet,
    saturation: AppBlur.saturationGlass,
    borderColor: const Color(0x1FFFFFFF),
  );

  /// The nav variant matching the current brightness.
  static GlassSpec navFor(Brightness brightness) =>
      brightness == Brightness.dark ? navDark : navLight;
}
