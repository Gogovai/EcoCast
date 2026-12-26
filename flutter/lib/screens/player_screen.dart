import 'package:ecocast/features/podcast/catalog_heart.dart';
import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/share/share_models.dart';
import '../features/share/widgets/universal_share_sheet.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart';
import '../features/player/player_provider.dart';
import '../features/podcast/podcast_data.dart';
import '../responsive/responsive.dart';

class PlayerRouteArgs {
  const PlayerRouteArgs({required this.podcast, required this.episode});

  final Podcast podcast;
  final Episode episode;
}

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, this.podcast, this.episode});

  final Podcast? podcast;
  final Episode? episode;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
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

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final episode = player.episode;
    final podcast = player.podcast;

    final title = episode?.title ?? 'Nothing playing';
    final description = episode?.description?.trim() ?? '';
    final creator = podcast?.creator ?? 'EcoCast';
    final artwork = artworkUrl(
      episode?.artworkUrl ?? podcast?.cover ?? '',
      width: 496,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          maxWidth: AppResponsive.maxColumnWidth,
          child: Column(
            children: [
              _buildDismissHandle(),
              _buildHeader(context),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 120),
                  children: [
                    _buildArtwork(artwork),
                    const SizedBox(height: 28),
                    _buildTitleSection(title, description, creator, podcast),
                    if (player.error != null) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          player.error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    _buildSeekBar(player, episode),
                    const SizedBox(height: 20),
                    _buildTransportControls(player, episode),
                    const SizedBox(height: 16),
                    _buildSecondaryControls(player, episode),
                    const SizedBox(height: 24),
                    _buildActionRow(context, player, episode, podcast),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDismissHandle() {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        margin: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(
          color: AppColors.border,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down, size: 28),
            color: AppColors.textPrimary,
            onPressed: () => context.pop(),
          ),
          Column(
            children: [
              Text(
                'NOW PLAYING',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: AppColors.textDim,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'EcoCast',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, size: 22),
            color: AppColors.textPrimary,
            onPressed: () => _showPlayerOptions(context),
          ),
        ],
      ),
    );
  }

  Widget _buildArtwork(String artwork) {
    return Center(
      child: SizedBox(
        width: 280,
        height: 280,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 40,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: artwork.isEmpty
                ? ColoredBox(color: AppColors.surfaceSubtle)
                : Image.network(
                    artwork,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ColoredBox(
                      color: AppColors.surfaceSubtle,
                      child: const Icon(
                        Icons.podcasts,
                        size: 64,
                        color: AppColors.textDim,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleSection(
    String title,
    String description,
    String creator,
    Podcast? podcast,
  ) {
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            height: 1.2,
            color: AppColors.textPrimary,
          ),
        ),
        if (description.isNotEmpty)
          _EpisodeDescription(key: ValueKey(description), text: description),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () {
            final username = podcast?.creatorUsername;
            if (username != null && username.isNotEmpty) {
              context.push(
                AppRoutes.publicProfile.replaceFirst(':username', username),
              );
            }
          },
          child: LiveIdentity(
            podcast?.creatorId ?? '',
            Text(
              creator,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textTertiary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSeekBar(PlayerState player, Episode? episode) {
    final progress = player.durationSeconds == 0
        ? 0.0
        : (player.positionSeconds / player.durationSeconds).clamp(0.0, 1.0);
    final position = clockLabel(player.positionSeconds);
    final duration = clockLabel(player.durationSeconds);

    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: AppColors.accent,
            inactiveTrackColor: AppColors.surfaceSubtle,
            thumbColor: AppColors.accent,
            overlayColor: AppColors.accent.withValues(alpha: 0.1),
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            value: progress,
            onChanged: episode == null
                ? null
                : (v) => ref.read(playerProvider.notifier).seek(v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                position,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textDim,
                ),
              ),
              Text(
                duration,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textDim,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTransportControls(PlayerState player, Episode? episode) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildSkipButton(
          label: '15',
          isRewind: true,
          onPressed: episode == null
              ? null
              : () => ref.read(playerProvider.notifier).skipBack(),
        ),
        const SizedBox(width: 20),
        GestureDetector(
          onTap: episode == null
              ? null
              : () => ref.read(playerProvider.notifier).togglePlay(),
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.accent,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.3),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Icon(
              player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 36,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 20),
        _buildSkipButton(
          label: '30',
          isRewind: false,
          onPressed: episode == null
              ? null
              : () => ref.read(playerProvider.notifier).skipForward(),
        ),
      ],
    );
  }

  Widget _buildSkipButton({
    required String label,
    required bool isRewind,
    VoidCallback? onPressed,
  }) {
    return GestureDetector(
      onTap: onPressed,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              isRewind ? Icons.rotate_left : Icons.rotate_right,
              size: 36,
              color: AppColors.textPrimary,
            ),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecondaryControls(PlayerState player, Episode? episode) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildSecondaryButton(
          icon: Icons.shuffle,
          label: 'Shuffle',
          isActive: player.shuffle,
          onTap: episode == null
              ? null
              : () => ref.read(playerProvider.notifier).toggleShuffle(),
        ),
        _buildSecondaryButton(
          icon: player.repeat == PlayerRepeatMode.one
              ? Icons.repeat_one
              : Icons.repeat,
          label: 'Repeat',
          isActive: player.repeat != PlayerRepeatMode.off,
          onTap: episode == null
              ? null
              : () => ref.read(playerProvider.notifier).cycleRepeat(),
        ),
        _buildSecondaryButton(
          icon: Icons.timer_outlined,
          label: 'Sleep',
          isActive: player.sleepMinutes != null,
          onTap: episode == null ? null : () => _showSleepTimerSheet(context),
        ),
        _buildSpeedButton(player, episode),
      ],
    );
  }

  Widget _buildSecondaryButton({
    required IconData icon,
    required String label,
    required bool isActive,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 20,
            color: isActive ? AppColors.accent : AppColors.textSecondary,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isActive ? AppColors.accent : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedButton(PlayerState player, Episode? episode) {
    final speedText = player.speed == player.speed.roundToDouble()
        ? '${player.speed.toStringAsFixed(1)}x'
        : '${player.speed}x';
    final isActive = player.speed != 1.0;
    return GestureDetector(
      onTap: episode == null ? null : () => _showSpeedSheet(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.speed,
            size: 20,
            color: isActive ? AppColors.accent : AppColors.textSecondary,
          ),
          const SizedBox(height: 4),
          Text(
            speedText,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isActive ? AppColors.accent : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionRow(
    BuildContext context,
    PlayerState player,
    Episode? episode,
    Podcast? podcast,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        CatalogHeart(item: episode?.id),
        _buildActionButton(
          icon: Icons.queue_music,
          label: 'Playlist',
          onTap: episode == null ? null : () => _showQueueSheet(context),
        ),
        _buildActionButton(
          icon: Icons.download_rounded,
          label: 'Download',
          onTap: episode == null ? null : () => _downloadEpisode(episode),
        ),
        _buildActionButton(
          icon: Icons.share_outlined,
          label: 'Share',
          onTap: episode == null ? null : () => _shareEpisode(episode, podcast),
        ),
        _buildActionButton(
          icon: Icons.more_horiz,
          label: 'More',
          onTap: episode == null ? null : () => _showPlayerOptions(context),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    bool isActive = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 22,
            color: isActive ? AppColors.accent : AppColors.textSecondary,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isActive ? AppColors.accent : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Bottom Sheets ──────────────────────────────────────────────

  void _showSpeedSheet(BuildContext context) {
    final notifier = ref.read(playerProvider.notifier);
    final current = ref.read(playerProvider).speed;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SpeedBottomSheet(
        currentSpeed: current,
        onSpeedSelected: (speed) {
          notifier.setSpeed(speed);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  void _showSleepTimerSheet(BuildContext context) {
    final notifier = ref.read(playerProvider.notifier);
    final current = ref.read(playerProvider).sleepMinutes;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SleepTimerBottomSheet(
        currentMinutes: current,
        onSelected: (minutes) {
          notifier.setSleepTimer(minutes);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  void _showQueueSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => const _QueueBottomSheet(),
    );
  }

  void _showPlayerOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: const Icon(Icons.speed),
                title: const Text('Playback Speed'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showSpeedSheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.volume_up),
                title: const Text('Volume Boost'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showSpeedSheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: const Text('Sleep Timer'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showSleepTimerSheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.queue_music),
                title: const Text('Up Next'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showQueueSheet(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _downloadEpisode(Episode episode) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Download started for "${episode.title}"'),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _shareEpisode(Episode? episode, Podcast? podcast) {
    if (episode == null || episode.id == null) return;
    showUniversalShare(
      context,
      content: ShareContent.episode(
        id: episode.id!.toString(),
        title: episode.title,
        description: episode.description,
        thumbnailUrl: episode.artworkUrl ?? podcast?.cover,
        creatorName: podcast?.creator,
        creatorHandle: podcast?.creatorUsername,
        durationSeconds: episode.durationSeconds,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  BOTTOM SHEETS
// ═══════════════════════════════════════════════════════════════════

const _sheetBg = AppColors.surface;

class _SpeedBottomSheet extends StatefulWidget {
  const _SpeedBottomSheet({
    required this.currentSpeed,
    required this.onSpeedSelected,
  });

  final double currentSpeed;
  final ValueChanged<double> onSpeedSelected;

  @override
  State<_SpeedBottomSheet> createState() => _SpeedBottomSheetState();
}

class _SpeedBottomSheetState extends State<_SpeedBottomSheet> {
  late double _selectedSpeed;

  static const _presets = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _selectedSpeed = widget.currentSpeed;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: _sheetBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Playback Speed',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: AppColors.accent,
                      inactiveTrackColor: AppColors.surfaceSubtle,
                      thumbColor: AppColors.accent,
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 8,
                      ),
                    ),
                    child: Slider(
                      value: _selectedSpeed,
                      min: 0.5,
                      max: 3.0,
                      divisions: 50,
                      onChanged: (v) => setState(() => _selectedSpeed = v),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 56,
                  child: Text(
                    '${_selectedSpeed.toStringAsFixed(_selectedSpeed == _selectedSpeed.roundToDouble() ? 1 : 2)}x',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presets.map((speed) {
                final isSelected = (_selectedSpeed - speed).abs() < 0.01;
                return GestureDetector(
                  onTap: () => setState(() => _selectedSpeed = speed),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.amber
                          : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${speed}x',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? Colors.black
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () => widget.onSpeedSelected(_selectedSpeed),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.amber,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                ),
                child: Text(
                  'Apply',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SleepTimerBottomSheet extends StatelessWidget {
  const _SleepTimerBottomSheet({
    required this.currentMinutes,
    required this.onSelected,
  });

  final int? currentMinutes;
  final ValueChanged<int?> onSelected;

  static const _presets = [
    (15, '15 minutes'),
    (30, '30 minutes'),
    (45, '45 minutes'),
    (60, '1 hour'),
    (90, '1.5 hours'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: _sheetBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Sleep Timer',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            if (currentMinutes != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.timer_off, color: AppColors.red),
                title: Text(
                  'Turn Off Timer',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    color: AppColors.red,
                  ),
                ),
                onTap: () => onSelected(null),
              ),
            ..._presets.map((preset) {
              final isActive = currentMinutes == preset.$1;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  isActive
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: isActive ? AppColors.accent : AppColors.textDim,
                ),
                title: Text(
                  preset.$2,
                  style: TextStyle(fontFamily: AppTypography.fontFamily),
                ),
                onTap: () => onSelected(preset.$1),
              );
            }),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                currentMinutes == -1
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: currentMinutes == -1
                    ? AppColors.accent
                    : AppColors.textDim,
              ),
              title: const Text(
                'End of Episode',
                style: TextStyle(fontFamily: AppTypography.fontFamily),
              ),
              onTap: () => onSelected(-1),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueBottomSheet extends ConsumerStatefulWidget {
  const _QueueBottomSheet();

  @override
  ConsumerState<_QueueBottomSheet> createState() => _QueueBottomSheetState();
}

class _QueueBottomSheetState extends ConsumerState<_QueueBottomSheet> {
  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final notifier = ref.read(playerProvider.notifier);
    final queue = notifier.queue;

    return Container(
      height: MediaQuery.of(context).size.height * 0.6,
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: _sheetBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'UP NEXT',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: AppColors.textSecondary,
                ),
              ),
              if (queue.isNotEmpty)
                TextButton(
                  onPressed: () => notifier.clearQueue(),
                  child: Text(
                    'Clear',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      color: AppColors.red,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (player.episode != null)
            _buildQueueItem(
              context,
              player.episode!,
              'Now Playing',
              true,
              null,
            ),
          if (queue.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  'No upcoming episodes',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    color: AppColors.textTertiary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ReorderableListView.builder(
                itemCount: queue.length,
                onReorderItem: (oldKey, newKey) {
                  final oldIndex = queue.indexWhere((e) => e.id == oldKey);
                  final newIndex = queue.indexWhere((e) => e.id == newKey);
                  if (oldIndex >= 0 && newIndex >= 0) {
                    notifier.moveInQueue(oldIndex, newIndex);
                  }
                },
                itemBuilder: (ctx, i) => _buildQueueItem(
                  ctx,
                  queue[i],
                  'Episode ${i + 1}',
                  false,
                  i,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQueueItem(
    BuildContext context,
    Episode episode,
    String subtitle,
    bool isPlaying,
    int? index,
  ) {
    return ListTile(
      key: ValueKey(episode.id),
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(8),
        ),
        child: isPlaying
            ? Icon(Icons.play_arrow, color: AppColors.accent)
            : Center(
                child: Text(
                  '${episode.number}',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDim,
                  ),
                ),
              ),
      ),
      title: Text(
        episode.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 14,
          fontWeight: isPlaying ? FontWeight.w600 : FontWeight.w500,
          color: isPlaying ? AppColors.accent : AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 12,
          color: AppColors.textTertiary,
        ),
      ),
      trailing: isPlaying
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(Icons.close, size: 18, color: AppColors.textDim),
                  onPressed: () => ref
                      .read(playerProvider.notifier)
                      .removeFromQueue(episode),
                ),
                const Icon(
                  Icons.drag_handle,
                  size: 20,
                  color: AppColors.textDim,
                ),
              ],
            ),
    );
  }
}

class _EpisodeDescription extends StatefulWidget {
  const _EpisodeDescription({super.key, required this.text});
  final String text;

  @override
  State<_EpisodeDescription> createState() => _EpisodeDescriptionState();
}

class _EpisodeDescriptionState extends State<_EpisodeDescription> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 14,
      height: 1.4,
      color: AppColors.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LayoutBuilder(builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 3,
        )..layout(maxWidth: constraints.maxWidth);
        final long = painter.didExceedMaxLines;
        painter.dispose();
        return Column(children: [
          Text(
            widget.text,
            textAlign: TextAlign.center,
            maxLines: expanded ? null : 3,
            overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: style,
          ),
          if (long)
            TextButton(
              onPressed: () => setState(() => expanded = !expanded),
              child: Text(expanded ? 'Show less' : 'Read more'),
            ),
        ]);
      }),
    );
  }
}
