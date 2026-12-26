import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/cover.dart';
import '../../player/player_provider.dart';

/// Podbean-style mini player — 56px height, #1E1E1E bg,
/// 40×40px album art, play/pause (24px amber), next (20px white),
/// 2px amber progress line at bottom.
///
/// Tap to expand to full player. Use X or swipe down to dismiss.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key, required this.onOpen, required this.onClose});

  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final podcast = player.podcast;
    if (podcast == null) return const SizedBox.shrink();

    final episodeTitle = player.episode?.title.trim() ?? '';
    final title = episodeTitle.isNotEmpty
        ? episodeTitle
        : podcast.id == 0 ? podcast.creator : podcast.title;
    final isPlaying = player.isPlaying;
    final engineSeconds = player.engineDurationSeconds ?? 0;
    final totalSeconds = engineSeconds > 0
        ? engineSeconds
        : player.durationSeconds;
    final progress = totalSeconds > 0
        ? (player.positionSeconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    return Dismissible(
      key: const Key('home_mini_player'),
      direction: DismissDirection.down,
      onDismissed: (_) => onClose(),
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
          height: 56,
          decoration: const BoxDecoration(color: AppColors.surface),
          child: Column(
            children: [
              // ── Player content ──────────────────────────────
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      // ── Album art (40×40, 4px radius) ────────
                      Cover(
                        photoId: podcast.cover,
                        size: 40,
                        radius: AppRadius.xs,
                      ),
                      const SizedBox(width: 10),
                      // ── Title + artist ───────────────────────
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            LiveIdentity(
                              podcast.creatorId,
                              Text(
                                podcast.creator,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  color: Color(0xFFA0A0A0),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // ── Play/Pause (24px, amber when playing) ──
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref.read(playerProvider.notifier).togglePlay();
                        },
                        child: Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 24,
                          color: isPlaying ? AppColors.amber : Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // ── Next (20px, white) ───────────────────
                      Semantics(
                        button: true,
                        label: 'Next episode',
                        onLongPressHint: 'Skip forward 15 seconds',
                        child: InkResponse(
                          radius: 22,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref.read(playerProvider.notifier).nextEpisode();
                          },
                          onLongPress: () {
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).skipForward();
                          },
                          child: const SizedBox(
                            width: 40, height: 44,
                            child: Icon(Icons.skip_next_rounded, size: 22, color: Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      // A visible dismiss action must also work on desktop:
                      // swipe-down dismissal alone is not discoverable.
                      IconButton(
                        key: const Key('mini_player_close_button'),
                        tooltip: 'Close mini player',
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          onClose();
                        },
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 44,
                        ),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // ── Progress line at bottom (2px) ──────────────
              SizedBox(
                height: 2,
                child: Row(
                  children: [
                    Expanded(
                      flex: (progress * 1000).toInt(),
                      child: Container(color: AppColors.amber),
                    ),
                    Expanded(
                      flex: 1000 - (progress * 1000).toInt(),
                      child: Container(color: AppColors.pillBorder),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
