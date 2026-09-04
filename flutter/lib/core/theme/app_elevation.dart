/// Elevation levels for Material widgets, derived from the React shadow set.
/// React has no native elevation; this scale is the Flutter mapping
/// (see docs/design-system.md, section 11).
abstract final class AppElevation {
  static const double flat = 0;
  static const double card = 1; // list rows
  static const double cardRaised = 2; // cards, search bar
  static const double button = 4; // role toggles, wallet buttons
  static const double buttonPrimary = 6; // primary CTAs
  static const double logo = 8; // splash / auth logo tiles
  static const double artwork = 12; // player disc
  static const double nav = 16; // floating nav + mini player
  static const double sheet = 24; // gift bottom sheet
}
