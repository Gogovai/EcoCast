/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Breakpoint Tokens — Responsive Layout System
///
/// Mobile-first breakpoints. Desktop adapts from mobile hierarchy.
/// ════════════════════════════════════════════════════════════════════════════

library;

class BreakpointTokens {
  const BreakpointTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // BREAKPOINT VALUES (max-width inclusive)
  // ════════════════════════════════════════════════════════════════════════════
  /// Phone — < 480px
  double get phone => 479;

  /// Small Phone / Large Phone boundary
  double get phoneSmall => 375;
  double get phoneLarge => 428;

  /// Tablet Portrait — 480px to 768px
  double get tabletPortrait => 768;

  /// Tablet Landscape / Small Desktop — 768px to 1024px
  double get tabletLandscape => 1024;

  /// Desktop — 1024px to 1440px
  double get desktop => 1440;

  /// Large Desktop / Wide — 1440px+
  double get desktopLarge => 1920;

  /// Ultra-wide — 1920px+
  double get ultraWide => 2560;

  // ════════════════════════════════════════════════════════════════════════════
  // SEMANTIC BREAKPOINTS
  // ════════════════════════════════════════════════════════════════════════════
  /// Mobile phones (portrait)
  double get mobile => phone;

  /// Tablets (portrait + landscape)
  double get tablet => tabletLandscape;

  /// Desktop and above
  double get desktopMin => tabletLandscape;

  /// Maximum content width for centered layouts
  double get maxContentWidth => 1200;

  /// Maximum width for phone-shell constrained layouts
  double get phoneShellMaxWidth => 430;

  /// Maximum width for tablet-shell constrained layouts
  double get tabletShellMaxWidth => 768;

  /// Side panel width on tablet/desktop
  double get sidePanelWidth => 320;

  /// Modal max width on desktop
  double get modalMaxWidth => 560;

  /// Sheet max width on tablet/desktop
  double get sheetMaxWidth => 720;

  // ════════════════════════════════════════════════════════════════════════════
  // GRID COLUMNS
  // ════════════════════════════════════════════════════════════════════════════
  int get gridColumnsMobile => 4;
  int get gridColumnsTablet => 8;
  int get gridColumnsDesktop => 12;

  double get gridGutterMobile => 16;
  double get gridGutterTablet => 24;
  double get gridGutterDesktop => 32;

  double get gridMarginMobile => 16;
  double get gridMarginTablet => 24;
  double get gridMarginDesktop => 32;

  // ════════════════════════════════════════════════════════════════════════════
  // RESPONSIVE HELPERS
  // ════════════════════════════════════════════════════════════════════════════
  bool isMobile(double width) => width <= mobile;
  bool isTablet(double width) => width > mobile && width <= tablet;
  bool isDesktop(double width) => width > tablet;

  int gridColumns(double width) {
    if (isMobile(width)) return gridColumnsMobile;
    if (isTablet(width)) return gridColumnsTablet;
    return gridColumnsDesktop;
  }

  double gridGutter(double width) {
    if (isMobile(width)) return gridGutterMobile;
    if (isTablet(width)) return gridGutterTablet;
    return gridGutterDesktop;
  }

  double gridMargin(double width) {
    if (isMobile(width)) return gridMarginMobile;
    if (isTablet(width)) return gridMarginTablet;
    return gridMarginDesktop;
  }

  double maxContentWidthFor(double width) {
    if (isMobile(width)) return width;
    if (isTablet(width)) return maxContentWidth;
    return maxContentWidth;
  }
}