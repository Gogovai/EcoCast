import 'package:flutter/material.dart';

/// Shadow tokens — a restrained, neutral elevation system.
///
/// Elevation is expressed with soft neutral shadows (light mode) and hairline
/// borders (dark mode). Decorative colored glows have been removed: color is
/// carried by fills and tints, never by shadow halos.
abstract final class AppShadows {
  // ── Neutral (light-mode surfaces) ──────────────────────────────────
  /// `0 3px 12px rgba(0,0,0,0.05)` — list rows.
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0D000000), blurRadius: 12, offset: Offset(0, 3)),
  ];

  /// `0 4px 16px rgba(0,0,0,0.06)` — raised cards.
  static const List<BoxShadow> cardRaised = [
    BoxShadow(color: Color(0x0F000000), blurRadius: 16, offset: Offset(0, 4)),
  ];

  /// `0 4px 20px rgba(0,0,0,0.07)` — search bar / hover.
  static const List<BoxShadow> cardHover = [
    BoxShadow(color: Color(0x12000000), blurRadius: 20, offset: Offset(0, 4)),
  ];

  /// `0 2px 8px rgba(0,0,0,0.06)` — resting filter chips (light).
  static const List<BoxShadow> chipRest = [
    BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2)),
  ];

  // ── Floating chrome ────────────────────────────────────────────────
  /// `0 8px 40px rgba(0,0,0,0.14)` — floating nav (light).
  static const List<BoxShadow> navLight = [
    BoxShadow(color: Color(0x24000000), blurRadius: 40, offset: Offset(0, 8)),
  ];

  /// `0 8px 40px rgba(0,0,0,0.50)` — floating nav (dark).
  static const List<BoxShadow> navDark = [
    BoxShadow(color: Color(0x80000000), blurRadius: 40, offset: Offset(0, 8)),
  ];

  /// `0 4px 16px rgba(0,0,0,0.12)` — the floating nav active capsule
  /// (a quiet neutral shadow — the selection accent is drawn by the icon
  /// color and capsule tint, never a colored glow).
  static const List<BoxShadow> navCapsule = [
    BoxShadow(color: Color(0x1F000000), blurRadius: 16, offset: Offset(0, 4)),
  ];

  /// Splash logo — a soft neutral drop shadow (no colored glow).
  static const List<BoxShadow> logo = [
    BoxShadow(color: Color(0x29000000), blurRadius: 40, offset: Offset(0, 16)),
  ];

  /// Auth logo — a soft neutral drop shadow (no colored glow).
  static const List<BoxShadow> logoLarge = [
    BoxShadow(color: Color(0x33000000), blurRadius: 48, offset: Offset(0, 18)),
  ];

  /// Player artwork — a soft neutral drop shadow (no colored rings).
  static const List<BoxShadow> disc = [
    BoxShadow(color: Color(0x59000000), blurRadius: 64, offset: Offset(0, 24)),
  ];

  /// Avatar ring — a quiet neutral ring (no amber halo).
  static const List<BoxShadow> avatarRing = [
    BoxShadow(color: Color(0x2E000000), spreadRadius: 3),
  ];

  /// Settings switch knob `0 2px 6px rgba(0,0,0,0.2)`.
  static const List<BoxShadow> toggleKnob = [
    BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
  ];

  // ── Legacy glow API — now resolves to neutral shadows ─────────────
  /// Generic shadow — `0 10px 28px` at neutral black `alpha`.
  /// The [color] parameter is ignored so legacy call sites keep compiling
  /// while rendering a quiet neutral shadow.
  static List<BoxShadow> glow(
    Color color, {
    double alpha = 0.4,
    double blur = 28,
    Offset offset = const Offset(0, 10),
  }) =>
      [
        BoxShadow(
          color: Colors.black.withValues(alpha: alpha * 0.35),
          blurRadius: blur,
          offset: offset,
        ),
      ];

  /// `0 10px 28px` neutral — primary buttons.
  static List<BoxShadow> buttonPrimary(Color color) =>
      glow(color, alpha: 0.4, blur: 28);

  /// `0 12px 32px` neutral — strong CTAs, player main button.
  static List<BoxShadow> buttonStrong(Color color) =>
      glow(color, alpha: 0.45, blur: 32, offset: const Offset(0, 12));

  /// `0 8px 24px` neutral — role toggles, wallet buttons, live buttons.
  static List<BoxShadow> buttonMedium(Color color) =>
      glow(color, alpha: 0.4, blur: 24, offset: const Offset(0, 8));

  /// `0 6px 16px` neutral — chips, follow button.
  static List<BoxShadow> buttonSmall(Color color) =>
      glow(color, alpha: 0.35, blur: 16, offset: const Offset(0, 6));

  /// `0 6px 20px` neutral — hero carousel play button.
  static List<BoxShadow> heroPlay(Color color) =>
      glow(color, alpha: 0.5, blur: 20, offset: const Offset(0, 6));

  /// `0 40px 80px` neutral — onboarding illustration.
  static List<BoxShadow> onboarding(Color color) =>
      glow(color, alpha: 0.25, blur: 80, offset: const Offset(0, 40));
}
