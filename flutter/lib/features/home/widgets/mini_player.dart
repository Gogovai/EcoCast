import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/icons/icon_sizes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/cover.dart';
import '../../../core/widgets/waveform_bars.dart';
import '../../player/player_provider.dart';

/// Audiomack-style full-width mini player bar.
///
/// Driven entirely by [playerProvider]: it renders ONLY while the player
/// holds a podcast (playing / paused / buffering) and disappears once
/// playback stops or finishes. Tapping the bar opens the full player; the
/// close button stops playback so the bar hides itself — no local state, so
/// it stays in sync across every tab and navigation.
///
/// Visual language matches the flat bottom nav: a solid near-black bar
/// (`#111111`) with a hairline top border, compact 56px height, white
/// title + muted gray creator line, a gold play/pause button, and a thin
/// gold progress line along the top edge. Springs in when it appears and
/// pulses the waveform while audio advances.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key, required this.onOpen, required this.onClose});

  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final podcast = player.podcast;
    // Hide when nothing is playing/paused — no fallback placeholder.
    if (podcast == null) return const SizedBox.shrink();
    final isPlaying = player.isPlaying;

    // Thin progress line: real engine duration when streaming, otherwise the
    // simulated transport (so it advances even with placeholder URLs).
    final engineSeconds = player.engineDurationSeconds ?? 0;
    final totalSeconds = engineSeconds > 0
        ? engineSeconds
        : player.durationSeconds;
    final progress = totalSeconds > 0
        ? (player.positionSeconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    return TweenAnimationBuilder<double>(
      // Spring in from the dock position each time the bar appears.
      tween: Tween(begin: 0.9, end: 1.0),
      duration: AppAnimations.slideUp,
      curve: AppAnimations.springOut,
      builder: (context, scale, child) => Transform.scale(
        scale: scale,
        alignment: Alignment.bottomCenter,
        child: child,
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onOpen,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.navBarBackground,
              // Audiomack's flat chrome: a hairline separates the bar from
              // the content scrolling beneath it (matches the bottom nav).
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Live progress line (top edge of the bar) ─
                SizedBox(
                  height: 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Hairline track keeps the empty state subtle and the
                      // gold fill reads as a real progress indicator.
                      ColoredBox(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          child: const ColoredBox(color: AppColors.accent),
                        ),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: SizedBox(
                    height: 56,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.mPlus,
                      ),
                      child: Row(
                        children: [
                          Cover(photoId: podcast.cover, size: 44, radius: 10),
                          const SizedBox(width: AppSpacing.m),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  podcast.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AppTypography.fontFamily,
                                    fontSize: AppTypography.meta,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.darkTextPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  podcast.creator,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AppTypography.fontFamily,
                                    fontSize: AppTypography.micro,
                                    color: AppColors.darkTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.m),
                          WaveformBars(
                            count: 8,
                            height: 20,
                            minimal: true,
                            playing: isPlaying,
                          ),
                          const SizedBox(width: AppSpacing.m),
                          // ── Play / pause (gold) ──────────────
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref.read(playerProvider.notifier).togglePlay();
                            },
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: AppIconSizes.playCompact,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s),
                          // ── Close (stops playback, hides bar) ─
                          GestureDetector(
                            onTap: onClose,
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                              child: Icon(
                                Icons.close_rounded,
                                color: AppColors.darkTextTertiary,
                                size: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
