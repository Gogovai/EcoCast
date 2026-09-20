import 'dart:ui';

/// Glass/blur visual primitives — stubbed out.
///
/// EcoCast uses a flat, opaque design language. The blur & saturation
/// utilities from the old glass system are retained only as no-op stubs so
/// call sites that reference `AppGlass` keep compiling during the migration.
abstract final class AppGlass {
  static const double blurRadius = 0;
  static const double saturation = 1.0;

  static ImageFilter blur(double sigma) =>
      ImageFilter.blur(sigmaX: 0, sigmaY: 0);

  static ColorFilter saturationFilter(double s) {
    return ColorFilter.matrix(<double>[
      1, 0, 0, 0, 0,
      0, 1, 0, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 0, 1, 0,
    ]);
  }
}
