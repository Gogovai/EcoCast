import 'dart:ui';

/// Blur & saturation utilities extracted from the React source of truth
/// (`backdrop-filter: blur() saturate()` in `src/index.css` and the inline
/// `blur(20px)` gift sheet in `src/App.tsx`).
abstract final class AppBlur {
  // ── Blur radii (px) ────────────────────────────────────────────────
  static const double glass = 24;
  static const double nav = 40;
  static const double sheet = 20;

  // ── Saturation multipliers (CSS 160% → 1.6) ────────────────────────
  static const double saturationGlass = 1.6;
  static const double saturationGlassLight = 1.8;
  static const double saturationNav = 2.0;

  /// Equivalent of CSS `blur(sigma px)`.
  static ImageFilter blur(double sigma) =>
      ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);

  /// Equivalent of CSS `saturate(percent)`. The standard luminance-preserving
  /// saturation matrix.
  static ColorFilter saturation(double s) {
    const r = 0.213, g = 0.715, b = 0.072;
    final sr = (1 - s) * r;
    final sg = (1 - s) * g;
    final sb = (1 - s) * b;
    return ColorFilter.matrix(<double>[
      sr + s, sg, sb, 0, 0,
      sr, sg + s, sb, 0, 0,
      sr, sg, sb + s, 0, 0,
      0, 0, 0, 1, 0,
    ]);
  }
}
