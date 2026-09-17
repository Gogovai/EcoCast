import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/player/player_provider.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import 'common.dart';

class MiniPlayerOverlay extends ConsumerWidget {
  const MiniPlayerOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final episode = player.episode;
    final podcast = player.podcast;
    if (episode == null || podcast == null) return const SizedBox.shrink();

    return Positioned(
      left: 0,
      right: 0,
      bottom: 12,
      child: Align(
        alignment: Alignment.center,
        heightFactor: 1,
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 42,
        height: 48,
        child: Center(
          child: Icon(icon, size: size, color: AppColors.zinc300),
        ),
      ),
    );
  }
}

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
        onTap: onTap ?? () {
          if (player.episode != null) context.push(AppRoutes.player);
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 68,
          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Stack(
            children: [
              Row(
                children: [
                  ArtworkImage(
                    url: artworkUrl,
                    width: 48,
                    height: 48,
                    radius: 6,
                  ),
                  const SizedBox(width: 10),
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
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.zinc400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _MiniControl(
                    icon: Icons.replay_10_rounded,
                    size: 19,
                    onTap: () => ref.read(playerProvider.notifier).skipBack(),
                  ),
                  InkWell(
                    onTap: () => ref.read(playerProvider.notifier).togglePlay(),
                    borderRadius: BorderRadius.circular(24),
                    child: SizedBox(
                      width: 44,
                      height: 48,
                      child: Center(
                        child: Icon(
                          player.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 30,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  _MiniControl(
                    icon: Icons.forward_10_rounded,
                    size: 19,
                    onTap: () => ref.read(playerProvider.notifier).skipForward(),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(10),
                  ),
                  child: SizedBox(
                    height: 2,
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      backgroundColor: Colors.transparent,
                      color: AppColors.evergreenBright,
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
