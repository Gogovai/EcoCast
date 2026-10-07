/// Border radius tokens — exact Audiomack spec.
///
/// Audiomack uses minimal radii: 4px thumbnails, 8px cards, 12px genre cards,
/// pill (50%) for all buttons/chips/avatars. No glass/blur containers.
abstract final class AppRadius {
  static const double micro = 2;
  static const double dot = 3;
  static const double xs = 4;      // thumbnails
  static const double tiny = 4;
  static const double s = 8;       // cards, banners, player art
  static const double sm = 8;
  static const double control = 8;
  static const double thumb = 4;
  static const double m = 8;       // cards, buttons
  static const double button = 26; // full pill buttons
  static const double l = 12;      // genre cards, large containers
  static const double group = 12;
  static const double xl = 12;
  static const double xxl = 12;
  static const double navCapsule = 20;
  static const double tile = 12;
  static const double circle = 999; // avatars, play FABs
  static const double badge = xs;
  static const double input = sm;
}
