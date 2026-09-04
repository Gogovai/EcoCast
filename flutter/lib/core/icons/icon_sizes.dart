/// Icon size tokens (React source of truth: inline SVG `width`/`height`).
///
/// The 22 custom EcoCast icons (IconHome, IconMic, …) will be ported from
/// `src/App.tsx` during the implementation phase.
abstract final class AppIconSizes {
  static const double nav = 22; // bottom nav + top-bar actions
  static const double action = 20; // search, gift, heart
  static const double compact = 18; // bookmark, share, close
  static const double chevron = 16;
  static const double verified = 15;
  static const double transport = 26; // skip back / forward
  static const double playInline = 13; // play buttons inside cards
  static const double playCompact = 14; // row play buttons
  static const double playPrimary = 24; // player main button
  static const double logo = 42; // splash
  static const double logoLarge = 46; // auth
}
