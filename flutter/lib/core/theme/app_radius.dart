/// Corner-radius tokens tightened to Audiomack's compact feel (cards 8–14px,
/// controls ~10px) while preserving the original token names so every
/// reference stays intact.
abstract final class AppRadius {
  static const double micro = 2; // progress bars
  static const double dot = 3; // dots / indicators
  static const double xs = 4;
  static const double tiny = 6;
  static const double s = 8; // chips, badges, card tiles
  static const double sm = 10; // icon wells
  static const double control = 10; // back / icon buttons
  static const double thumb = 12; // thumbnails, episode numbers
  static const double m = 12; // buttons, stat cards, inputs
  static const double button = 14; // wide buttons, rows
  static const double l = 10; // compact podcast cards, list rows
  static const double group = 14; // settings groups, mini player
  static const double xl = 18; // wallet card, logo tile
  static const double xxl = 18; // hero carousel, splash tile
  static const double navCapsule = 24; // legacy floating nav pill
  static const double tile = 60; // onboarding illustration tile
  static const double circle = 999; // avatars, play FABs
}
