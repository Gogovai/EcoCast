/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Border Radius Tokens — Consistent Rounding System
///
/// Minimal, purposeful radii. No arbitrary values.
/// Scale: 2, 4, 8, 12, 16, 20, 24, 28, 999 (circle)
/// ════════════════════════════════════════════════════════════════════════════

library;

class RadiusTokens {
  const RadiusTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // BASE SCALE
  // ════════════════════════════════════════════════════════════════════════════
  double get none => 0;
  double get hairline => 2;   // 2px — Fine dividers, subtle accents
  double get xs => 4;         // 4px — Thumbnails, badges, chips
  double get sm => 8;         // 8px — Cards, buttons, inputs, tiles
  double get md => 12;        // 12px — Large cards, sheets, modals
  double get lg => 16;        // 16px — Major containers, bottom sheets
  double get xl => 20;        // 20px — Hero cards, feature panels
  double get xxl => 24;       // 24px — Full-screen modals, hero sections
  double get xxxl => 28;      // 28px — Immersive containers
  double get circle => 999;   // Full pill — Avatars, FABs, pills

  // ════════════════════════════════════════════════════════════════════════════
  // SEMANTIC ALIASES
  // ════════════════════════════════════════════════════════════════════════════
  double get badge => xs;           // 4 — Badges, pills, small chips
  double get chip => xs;            // 4 — Filter chips, tags
  double get button => 24;          // 24 — Full pill buttons (primary/secondary)
  double get buttonCompact => 20;   // 20 — Compact buttons
  double get buttonMini => 16;      // 16 — Mini/icon buttons
  double get input => sm;           // 8 — Text fields, search bars
  double get card => sm;            // 8 — Standard cards
  double get cardLarge => md;       // 12 — Large/elevated cards
  double get sheet => lg;           // 16 — Bottom sheets, modals
  double get sheetLarge => xl;      // 20 — Large sheets
  double get modal => xl;           // 20 — Full-screen modals
  double get tooltip => xs;         // 4 — Tooltips
  double get popover => md;         // 12 — Popovers, dropdowns
  double get navCapsule => 20;      // 20 — Bottom nav active indicator
  double get avatar => circle;      // 999 — Avatars
  double get fab => 16;             // 16 — Floating action buttons
  double get thumbnail => xs;       // 4 — Image thumbnails
  double get artwork => sm;         // 8 — Player artwork, podcast covers
  double get artworkLarge => md;    // 12 — Large artwork
}