import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/player/player_provider.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Standard mini player shown on pushed detail screens (anchored above the
/// bottom of the screen, mirroring the fixed bottom-[88px] position).
///
/// Reads the shared [playerProvider]: hidden while nothing is loaded, and
/// reflects the real episode / artwork / progress / playing state.
class MiniPlayerOverlay extends ConsumerWidget {
  const MiniPlayerOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final episode = player.episode;
    final podcast = player.podcast;
    if (episode == null || podcast == null) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: 0,
      right: 0,
      bottom: 12,
      child: Align(
        alignment: Alignment.center,
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppResponsive.maxMiniPlayerWidth,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: MiniPlayer(
              title: episode.title,
              subtitle: podcast.title,
              artworkUrl: artworkUrl(podcast.cover, width: 100),
              progress: player.progress,
            ),
          ),
        ),
      ),
    );
  }
}

/// Small circular icon button used for the mini-player transport controls.
class _MiniControl extends StatelessWidget {
  const _MiniControl({
    required this.icon,
    required this.size,
    required this.onTap,
  });

  final IconData icon;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Full-height hit area: 64dp bar − 2×4dp padding = 56dp, comfortably
    // above the 48dp minimum touch target while the glyph stays at [size].
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 48,
        height: double.infinity,
        child: Center(
          child: Icon(icon, size: size, color: AppColors.zinc300),
        ),
      ),
    );
  }
}

/// Floating mini player: artwork, title / creator, skip-back / play-pause /
/// skip-forward transport, a close button and a purple progress line at the
/// bottom (from the EcoCast MiniPlayer component).
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({
    super.key,
    required this.title,
    required this.subtitle,
    required this.artworkUrl,
    this.progress = 0.75,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final String artworkUrl;
  final double progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap:
            onTap ??
            () {
              if (player.episode != null) context.push(AppRoutes.player);
            },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 64,
          // Tighter vertical padding so the full-height transport controls
          // keep a ≥48dp hit area (bar height 64 − 2×4 = 56dp).
          padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.cardBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            children: [
              Row(
                children: [
                  ArtworkImage(
                    url: artworkUrl,
                    width: 40,
                    height: 40,
                    radius: 8,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.zinc400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Playback controls: skip back 15s, play/pause, skip fwd.
                  _MiniControl(
                    icon: Icons.skip_previous_rounded,
                    size: 16,
                    onTap: () => ref.read(playerProvider.notifier).skipBack(),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => ref.read(playerProvider.notifier).togglePlay(),
                    child: SizedBox(
                      width: 48,
                      height: double.infinity,
                      child: Center(
                        child: Icon(
                          player.isPlaying
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_filled,
                          size: 28,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  _MiniControl(
                    icon: Icons.skip_next_rounded,
                    size: 16,
                    onTap: () =>
                        ref.read(playerProvider.notifier).skipForward(),
                  ),
                  // Close: stops playback and hides the mini player.
                  _MiniControl(
                    icon: Icons.close_rounded,
                    size: 18,
                    onTap: () => ref.read(playerProvider.notifier).stop(),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(16),
                  ),
                  child: SizedBox(
                    height: 2,
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      backgroundColor: Colors.transparent,
                      color: AppColors.amber,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
