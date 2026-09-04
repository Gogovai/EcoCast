/// Spacing & dimension tokens extracted from the React source of truth
/// (inline `gap` / `padding` / `height` values in `src/App.tsx`).
abstract final class AppSpacing {
  // ── Scale ──────────────────────────────────────────────────────────
  static const double xxs = 3;
  static const double xxsPlus = 5;
  static const double xs = 4;
  static const double xsPlus = 6;
  static const double s = 8;
  static const double sPlus = 10;
  static const double m = 12;
  static const double mPlus = 14;
  static const double l = 16;
  static const double xl = 20; // page horizontal padding
  static const double xxl = 24;
  static const double section = 28; // vertical rhythm between sections
  static const double xxxl = 32;
  static const double hero = 36;
  static const double heroL = 40;
  static const double page = 48;

  // ── Screen insets ──────────────────────────────────────────────────
  /// Status-bar inset used by every top app bar (React `padding: '52px …'`).
  static const double pageTop = 52;
  /// Content bottom padding when the nav bar is visible.
  static const double navBottom = 92;
  /// Content bottom padding when the mini player is also visible.
  static const double navBottomWithMiniPlayer = 160;

  // ── Component sizes ────────────────────────────────────────────────
  static const double primaryButtonHeight = 56;
  static const double authButtonHeight = 54;
  static const double secondaryButtonHeight = 48;
  static const double iconButtonSize = 40;
  static const double navTabWidth = 60;
  static const double navTabHeight = 52;
  static const double logoSize = 80;
}
