import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/platform_icon.dart';

// ═══════════════════════════════════════════════════════════════════
// Live-room reaction types + events.
//
// Every reaction is a typed, timestamped event produced by the
// `ReactionRepository` (mock-batched today, Supabase Realtime tomorrow).
// Icons are Material Symbols / SF-symbol pairs — never emoji.
// ═══════════════════════════════════════════════════════════════════

/// The reaction types supported in live rooms.
enum ReactionType { heart, love, thumbsUp }

/// A single reaction event in a live room.
class LiveReaction {
  const LiveReaction({
    required this.id,
    required this.type,
    required this.timestamp,
  });

  /// Monotonically increasing per-room sequence id. The floating layer uses
  /// it to coalesce batches (spawn each reaction exactly once).
  final int id;

  final ReactionType type;
  final DateTime timestamp;
}

extension ReactionTypeX on ReactionType {
  /// Platform-paired glyph (Material Symbols + SF-symbol equivalent).
  AppIcon get icon => switch (this) {
        ReactionType.heart => const AppIcon(
          Icons.favorite_rounded,
          cupertino: CupertinoIcons.heart_fill,
        ),
        ReactionType.love => const AppIcon(
          Icons.volunteer_activism_rounded,
          cupertino: CupertinoIcons.heart_circle_fill,
        ),
        ReactionType.thumbsUp => const AppIcon(
          Icons.thumb_up_alt_rounded,
          cupertino: CupertinoIcons.hand_thumbsup_fill,
        ),
      };

  /// Accent color for the floating bubble and the tray button.
  Color get color => switch (this) {
        // Gold is EcoCast's signature — the primary heart reaction carries
        // the brand while love/thumbs-up keep their own hues for contrast.
        ReactionType.heart => const Color(0xFFE63946),
        ReactionType.love => AppColors.rose,
        ReactionType.thumbsUp => AppColors.sky,
      };

  /// Human label (tooltip / semantics).
  String get label => switch (this) {
        ReactionType.heart => 'Heart',
        ReactionType.love => 'Love',
        ReactionType.thumbsUp => 'Thumbs up',
      };
}
