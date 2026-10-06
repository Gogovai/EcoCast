/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Spacing Tokens — 4px Base Unit Grid
///
/// All spacing derives from 4px base. No arbitrary values.
/// Scale: 0, 2, 4, 8, 12, 16, 20, 24, 32, 40, 48, 56, 64, 80, 96, 128
/// ════════════════════════════════════════════════════════════════════════════

library;

class SpacingTokens {
  const SpacingTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // BASE SCALE (4px unit)
  // ════════════════════════════════════════════════════════════════════════════
  double get zero => 0;
  double get xxxs => 2;      // 0.5× — Tight inline gaps
  double get xxs => 4;       // 1× — Icon-text gaps, tight stacks
  double get xs => 8;        // 2× — Standard inline, chip gaps
  double get sm => 12;       // 3× — Component internal padding
  double get md => 16;       // 4× — Standard container padding
  double get lg => 20;       // 5× — Generous component padding
  double get xl => 24;       // 6× — Section spacing, card gaps
  double get xxl => 32;      // 8× — Major section breaks
  double get xxxl => 40;     // 10× — Hero sections, page margins
  double get huge => 48;     // 12× — Large layout gaps
  double get massive => 64;  // 16× — Full-screen breaks
  double get giant => 80;    // 20× — Extreme spacing
  double get colossal => 96; // 24× — Max layout spacing
  double get monumental => 128; // 32× — Monumental

  // ════════════════════════════════════════════════════════════════════════════
  // SEMANTIC ALIASES — Use these in components for clarity
  // ════════════════════════════════════════════════════════════════════════════
  double get iconGap => xs;           // 8 — Icon to text
  double get inlineGap => xs;         // 8 — Inline element gaps
  double get stackGap => sm;          // 12 — Vertical stack gaps
  double get componentPadding => md;  // 16 — Standard container padding
  double get sectionGap => xl;        // 24 — Between sections
  double get pageMargin => xl;        // 24 — Page horizontal margins
  double get cardGap => xl;           // 24 — Card to card
  double get screenEdge => xl;        // 24 — Screen edge inset

  // ════════════════════════════════════════════════════════════════════════════
  // COMPONENT-SPECIFIC SIZES
  // ════════════════════════════════════════════════════════════════════════════
  double get buttonHeightPrimary => 48;
  double get buttonHeightSecondary => 44;
  double get buttonHeightCompact => 36;
  double get buttonHeightMini => 32;

  double get inputHeight => 48;
  double get inputHeightCompact => 40;

  double get iconButtonSize => 44;    // Touch target minimum
  double get iconButtonSizeCompact => 36;
  double get iconButtonSizeMini => 28;

  double get avatarXs => 24;
  double get avatarSm => 32;
  double get avatarMd => 40;
  double get avatarLg => 48;
  double get avatarXl => 56;
  double get avatarXxl => 72;
  double get avatarHero => 96;

  double get listItemHeight => 72;
  double get listItemHeightCompact => 56;
  double get listItemHeightDense => 48;

  double get chipHeight => 32;
  double get chipHeightCompact => 28;

  double get tabHeight => 48;
  double get bottomNavHeight => 72;
  double get bottomNavHeightWithMini => 128;

  double get miniPlayerHeight => 64;
  double get playerArtworkSm => 56;
  double get playerArtworkMd => 64;
  double get playerArtworkLg => 280;

  double get searchBarHeight => 44;
  double get headerHeight => 56;
  double get headerHeightCompact => 44;

  // ════════════════════════════════════════════════════════════════════════════
  // INSETS & SAFE AREAS
  // ════════════════════════════════════════════════════════════════════════════
  double get safeTopMin => 44;        // Minimum top safe area
  double get safeBottomMin => 34;     // Minimum bottom safe area (home indicator)
  double get keyboardOffset => 16;    // Space above keyboard
}