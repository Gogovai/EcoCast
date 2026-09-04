import 'package:flutter/material.dart';

/// Shadow tokens extracted from the React source of truth
/// (inline `boxShadow` values in `src/App.tsx`).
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
  /// color and capsule tint, never a green glow).
  static const List<BoxShadow> navCapsule = [
    BoxShadow(color: Color(0x1F000000), blurRadius: 16, offset: Offset(0, 4)),
  ];

  /// Splash logo glow `0 20px 50px` at gold 38%.
  static const List<BoxShadow> logo = [
    BoxShadow(color: Color(0x61FFB300), blurRadius: 50, offset: Offset(0, 20)),
  ];

  /// Auth logo glow `0 24px 56px` at gold 40%.
  static const List<BoxShadow> logoLarge = [
    BoxShadow(color: Color(0x66FFB300), blurRadius: 56, offset: Offset(0, 24)),
  ];

  /// Player disc `0 28px 72px` black 40% + two gold rings.
  static const List<BoxShadow> disc = [
    BoxShadow(color: Color(0x66000000), blurRadius: 72, offset: Offset(0, 28)),
    BoxShadow(color: Color(0x2EFFB300), spreadRadius: 8),
    BoxShadow(color: Color(0x14FFB300), spreadRadius: 16),
  ];

  /// Avatar ring `0 0 0 3px rgba(255,179,0,0.2)`.
  static const List<BoxShadow> avatarRing = [
    BoxShadow(color: Color(0x33FFB300), spreadRadius: 3),
  ];

  /// Settings switch knob `0 2px 6px rgba(0,0,0,0.2)`.
  static const List<BoxShadow> toggleKnob = [
    BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
  ];

  // ── Colored glows ──────────────────────────────────────────────────
  /// Generic colored glow — `0 10px 28px` at `alpha` of `color`.
  static List<BoxShadow> glow(
    Color color, {
    double alpha = 0.4,
    double blur = 28,
    Offset offset = const Offset(0, 10),
  }) =>
      [
        BoxShadow(
          color: color.withValues(alpha: alpha),
          blurRadius: blur,
          offset: offset,
        ),
      ];

  /// `0 10px 28px` at color 40% — primary buttons.
  static List<BoxShadow> buttonPrimary(Color color) =>
      glow(color, alpha: 0.4, blur: 28);

  /// `0 12px 32px` at color 45% — strong CTAs, player main button.
  static List<BoxShadow> buttonStrong(Color color) =>
      glow(color, alpha: 0.45, blur: 32, offset: const Offset(0, 12));

  /// `0 8px 24px` at color 40% — role toggles, wallet buttons, live buttons.
  static List<BoxShadow> buttonMedium(Color color) =>
      glow(color, alpha: 0.4, blur: 24, offset: const Offset(0, 8));

  /// `0 6px 16px` at color 35% — chips, follow button.
  static List<BoxShadow> buttonSmall(Color color) =>
      glow(color, alpha: 0.35, blur: 16, offset: const Offset(0, 6));

  /// `0 6px 20px` at color 50% — hero carousel play button.
  static List<BoxShadow> heroPlay(Color color) =>
      glow(color, alpha: 0.5, blur: 20, offset: const Offset(0, 6));

  /// `0 40px 80px` at color 25% — onboarding illustration.
  static List<BoxShadow> onboarding(Color color) =>
      glow(color, alpha: 0.25, blur: 80, offset: const Offset(0, 40));
}
