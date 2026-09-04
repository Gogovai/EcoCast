import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart';
import '../features/player/player_provider.dart';
import '../features/podcast/podcast_data.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Arguments for opening the full player with a specific episode. Travels in
/// GoRouter `extra` so the `/player` route can actually start the pushed
/// episode (audit §15: the route previously ignored `extra`).
class PlayerRouteArgs {
  const PlayerRouteArgs({required this.podcast, required this.episode});

  final Podcast podcast;
  final Episode episode;
}

/// Full-screen player. Reads the shared [playerProvider] so playback (real
/// audio via just_audio/audio_service, or the simulated transport) is
/// rendered live: artwork, title, creator, progress, transport controls.
///
/// When opened with a [podcast]/[episode] (e.g. from an episode row) it
/// starts that episode; opened without arguments it shows whatever is
/// currently loaded (or an idle state).
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, this.podcast, this.episode});

  final Podcast? podcast;
  final Episode? episode;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  static const _speeds = [1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    final podcast = widget.podcast;
    final episode = widget.episode;
    if (podcast != null && episode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final current = ref.read(playerProvider).episode;
        if (current?.id != episode.id) {
          ref.read(playerProvider.notifier).start(podcast, episode);
        }
      });
    }
  }

  void _cycleSpeed() {
    final notifier = ref.read(playerProvider.notifier);
    final current = ref.read(playerProvider).speed;
    final i = _speeds.indexWhere((s) => (s - current).abs() < 0.01);
    final next = _speeds[(i + 1) % _speeds.length];
    notifier.setSpeed(next);
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final episode = player.episode;
    final podcast = player.podcast;

    final title = episode?.title ?? 'Nothing playing';
    final creator = podcast?.creator ?? 'EchoCast';
    final artwork = artworkUrl(podcast?.cover ?? '', width: 496);
    final position = clockLabel(player.positionSeconds);
    final duration = clockLabel(player.durationSeconds);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.3,
            colors: [Color(0x26A855F7), AppColors.background],
            stops: [0.0, 0.72],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: ResponsiveFrame(
            maxWidth: AppResponsive.maxColumnWidth,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GlassIconButton(
                        icon: Icons.keyboard_arrow_down,
                        iconSize: 24,
                        color: AppColors.textPrimary,
                        onTap: () => context.pop(),
                      ),
                      Column(
                        children: [
                          Text(
                            'NOW PLAYING',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                              color: AppColors.zinc500,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'EchoCast Original',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.zinc300,
                            ),
                          ),
                        ],
                      ),
                      GlassIconButton(
                        icon: Icons.more_vert,
                        color: AppColors.textPrimary,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(32, 24, 32, 120),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: AppColors.glassBorder,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.purpleDark.withValues(
                                      alpha: 0.2,
                                    ),
                                    blurRadius: 32,
                                    offset: const Offset(0, 16),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: artwork.isEmpty
                                    ? ColoredBox(
                                        color: AppColors.zinc900,
                                      )
                                    : Image.network(
                                        artwork,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            ColoredBox(
                                              color: AppColors.zinc900,
                                            ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                          letterSpacing: -0.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () {
                          final username = podcast?.creatorUsername;
                          if (username != null && username.isNotEmpty) {
                            context.push(
                              AppRoutes.publicProfile.replaceFirst(
                                ':username',
                                username,
                              ),
                            );
                          }
                        },
                        child: Text(
                          creator,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.purpleLight,
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      // Progress + seek
                      Slider(
                        value: player.durationSeconds == 0
                            ? 0
                            : (player.positionSeconds /
                                    player.durationSeconds)
                                .clamp(0.0, 1.0),
                        activeColor: AppColors.purple,
                        inactiveColor: AppColors.zinc800,
                        onChanged: episode == null
                            ? null
                            : (v) => ref
                                .read(playerProvider.notifier)
                                .seek(v),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            position,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: AppColors.zinc500,
                            ),
                          ),
                          Text(
                            duration,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: AppColors.zinc500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 40),
                      // Main controls
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Icon(
                            Icons.shuffle,
                            size: 20,
                            color: player.shuffle
                                ? AppColors.purple
                                : AppColors.zinc500,
                          ),
                          Row(
                            children: [
                              GestureDetector(
                                onTap: episode == null
                                    ? null
                                    : () => ref
                                        .read(playerProvider.notifier)
                                        .skipBack(),
                                child: Icon(
                                  Icons.skip_previous_rounded,
                                  size: 32,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 32),
                              GestureDetector(
                                onTap: episode == null
                                    ? null
                                    : () => ref
                                        .read(playerProvider.notifier)
                                        .togglePlay(),
                                child: Container(
                                  width: 80,
                                  height: 80,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black26,
                                        blurRadius: 20,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    player.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 36,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 32),
                              GestureDetector(
                                onTap: episode == null
                                    ? null
                                    : () => ref
                                        .read(playerProvider.notifier)
                                        .skipForward(),
                                child: Icon(
                                  Icons.skip_next_rounded,
                                  size: 32,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          Icon(
                            Icons.repeat,
                            size: 20,
                            color: player.repeat != PlayerRepeatMode.off
                                ? AppColors.purple
                                : AppColors.zinc500,
                          ),
                        ],
                      ),
                      const SizedBox(height: 40),
                      // Speed + secondary controls
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onTap: episode == null ? null : _cycleSpeed,
                            child: Text(
                              '${player.speed.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}x',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.zinc500,
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Icon(
                                player.repeat == PlayerRepeatMode.one
                                    ? Icons.repeat_one
                                    : Icons.repeat,
                                size: 20,
                                color: player.repeat != PlayerRepeatMode.off
                                    ? AppColors.purple
                                    : AppColors.zinc400,
                              ),
                              const SizedBox(width: 24),
                              Icon(
                                Icons.queue_music,
                                size: 20,
                                color: AppColors.zinc400,
                              ),
                              const SizedBox(width: 24),
                              Icon(
                                Icons.favorite_border,
                                size: 20,
                                color: AppColors.zinc400,
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),
                      // About this episode
                      GlassPanel(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'About this Episode',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              podcast?.description.isNotEmpty == true
                                  ? podcast!.description
                                  : 'In this episode, $creator takes you through the story behind '
                                      '$title — available now on EchoCast.',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.5,
                                color: AppColors.zinc400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
