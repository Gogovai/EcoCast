import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart';
import '../features/player/player_provider.dart';
import '../features/podcast/podcast_data.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';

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
  bool _showChapters = false;
  bool _showNotes = false;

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
    final creator = podcast?.creator ?? 'EchoCast';
    final artwork = artworkUrl(podcast?.cover ?? '', width: 496);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          maxWidth: AppResponsive.maxColumnWidth,
          child: Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 120),
                  children: [
                    _buildArtwork(artwork),
                    const SizedBox(height: 28),
                    _buildTitleRow(title, creator, podcast, episode),
                    const SizedBox(height: 24),
                    _buildSeekBar(player, episode),
                    const SizedBox(height: 20),
                    _buildTransportControls(player, episode),
                    const SizedBox(height: 16),
                    _buildSecondaryControls(player, episode),
                    const SizedBox(height: 24),
                    _buildActionButtons(context, player, episode, podcast),
                    const SizedBox(height: 24),
                    if (_showChapters) _buildChaptersSection(),
                    if (_showNotes) _buildShowNotesSection(podcast, creator, title),
                  ],
                ),
              ),
            ],
          ),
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
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: AppColors.textDim,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'EchoCast',
                style: TextStyle(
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 40,
                  offset: const Offset(0, 20),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: artwork.isEmpty
                  ? ColoredBox(color: AppColors.surfaceSubtle)
                  : Image.network(
                      artwork,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: AppColors.surfaceSubtle,
                        child: Icon(
                          Icons.podcasts,
                          size: 64,
                          color: AppColors.textDim,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleRow(
    String title,
    String creator,
    Podcast? podcast,
    Episode? episode,
  ) {
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontSize: 22,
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
                AppRoutes.publicProfile.replaceFirst(':username', username),
              );
            }
          },
          child: Text(
            creator,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.accent,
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
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textDim,
                ),
              ),
              Text(
                duration,
                style: TextStyle(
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
        IconButton(
          icon: Icon(
            Icons.shuffle,
            size: 20,
            color: player.shuffle ? AppColors.accent : AppColors.textDim,
          ),
          onPressed: episode == null ? null : () => ref.read(playerProvider.notifier).toggleShuffle(),
        ),
        const SizedBox(width: 12),
        IconButton(
          icon: const Icon(Icons.skip_previous_rounded, size: 32),
          color: AppColors.textPrimary,
          onPressed: episode == null ? null : () => ref.read(playerProvider.notifier).skipBack(),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: episode == null ? null : () => ref.read(playerProvider.notifier).togglePlay(),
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
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.skip_next_rounded, size: 32),
          color: AppColors.textPrimary,
          onPressed: episode == null ? null : () => ref.read(playerProvider.notifier).skipForward(),
        ),
        const SizedBox(width: 12),
        IconButton(
          icon: Icon(
            player.repeat == PlayerRepeatMode.one ? Icons.repeat_one : Icons.repeat,
            size: 20,
            color: player.repeat != PlayerRepeatMode.off ? AppColors.accent : AppColors.textDim,
          ),
          onPressed: episode == null ? null : () => ref.read(playerProvider.notifier).cycleRepeat(),
        ),
      ],
    );
  }

  Widget _buildSecondaryControls(PlayerState player, Episode? episode) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildSpeedButton(player, episode),
        _buildVolumeButton(episode),
        _buildSleepTimerButton(player, episode),
        _buildQueueButton(episode),
      ],
    );
  }

  Widget _buildSpeedButton(PlayerState player, Episode? episode) {
    return GestureDetector(
      onTap: episode == null ? null : () => _showSpeedSheet(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.speed, size: 20, color: AppColors.textSecondary),
          const SizedBox(height: 4),
          Text(
            '${player.speed.toStringAsFixed(player.speed == player.speed.roundToDouble() ? 1 : 2)}x',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVolumeButton(Episode? episode) {
    return GestureDetector(
      onTap: episode == null ? null : () => _showVolumeSheet(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.volume_up, size: 20, color: AppColors.textSecondary),
          const SizedBox(height: 4),
          Text(
            'Volume',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSleepTimerButton(PlayerState player, Episode? episode) {
    final hasTimer = player.sleepMinutes != null;
    return GestureDetector(
      onTap: episode == null ? null : () => _showSleepTimerSheet(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.timer_outlined,
            size: 20,
            color: hasTimer ? AppColors.accent : AppColors.textSecondary,
          ),
          const SizedBox(height: 4),
          Text(
            hasTimer
                ? (player.sleepMinutes == -1 ? 'End' : '${player.sleepMinutes}m')
                : 'Sleep',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: hasTimer ? AppColors.accent : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueButton(Episode? episode) {
    return GestureDetector(
      onTap: episode == null ? null : () => _showQueueSheet(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.queue_music, size: 20, color: AppColors.textSecondary),
          const SizedBox(height: 4),
          Text(
            'Queue',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    PlayerState player,
    Episode? episode,
    Podcast? podcast,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildActionButton(
          icon: Icons.timer_outlined,
          label: 'Sleep',
          isActive: player.sleepMinutes != null,
          onTap: episode == null ? null : () => _showSleepTimerSheet(context),
        ),
        _buildActionButton(
          icon: Icons.share_outlined,
          label: 'Share',
          onTap: episode == null ? null : () => _shareEpisode(episode, podcast),
        ),
        _buildActionButton(
          icon: Icons.bookmark_border,
          label: 'Save',
          onTap: episode == null ? null : () => _toggleBookmark(episode),
        ),
        _buildActionButton(
          icon: Icons.podcasts,
          label: 'Podcast',
          onTap: podcast == null ? null : () => context.push(AppRoutes.podcast.replaceFirst(':id', podcast.id.toString())),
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
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isActive ? AppColors.accent : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChaptersSection() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Chapters',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() => _showChapters = false),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'No chapters available for this episode.',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShowNotesSection(Podcast? podcast, String creator, String title) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Show Notes',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() => _showNotes = false),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            podcast?.description.isNotEmpty == true
                ? podcast!.description
                : 'In this episode, $creator takes you through the story behind '
                    '$title — available now on EchoCast.',
            style: TextStyle(
              fontSize: 14,
              height: 1.6,
              color: AppColors.textSecondary,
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

  void _showVolumeSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _VolumeBottomSheet(),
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
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
                  _showVolumeSheet(context);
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

  void _shareEpisode(Episode? episode, Podcast? podcast) {
    if (episode == null) return;
    final podcastTitle = podcast?.title ?? 'EchoCast';
    final text = 'Listen to "${episode.title}" on $podcastTitle — EchoCast';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Link copied to clipboard'),
        duration: Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _toggleBookmark(Episode episode) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved "${episode.title}"'),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  BOTTOM SHEETS
// ═══════════════════════════════════════════════════════════════════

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

  static const _presets = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];

  @override
  void initState() {
    super.initState();
    _selectedSpeed = widget.currentSpeed;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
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
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.accent : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${speed}x',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isSelected ? Colors.white : AppColors.textSecondary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => widget.onSpeedSelected(_selectedSpeed),
                child: const Text('Apply'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VolumeBottomSheet extends StatefulWidget {
  const _VolumeBottomSheet();

  @override
  State<_VolumeBottomSheet> createState() => _VolumeBottomSheetState();
}

class _VolumeBottomSheetState extends State<_VolumeBottomSheet> {
  double _volume = 1.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
              'Volume Boost',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Boost audio volume beyond normal levels',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textTertiary,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Icon(Icons.volume_down, color: AppColors.textSecondary),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: AppColors.accent,
                      inactiveTrackColor: AppColors.surfaceSubtle,
                      thumbColor: AppColors.accent,
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                    ),
                    child: Slider(
                      value: _volume,
                      min: 0.0,
                      max: 2.0,
                      divisions: 40,
                      onChanged: (v) => setState(() => _volume = v),
                    ),
                  ),
                ),
                Icon(Icons.volume_up, color: AppColors.textSecondary),
              ],
            ),
            Center(
              child: Text(
                '${(_volume * 100).round()}%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 16),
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
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
                title: Text('Turn Off Timer', style: TextStyle(color: AppColors.red)),
                onTap: () => onSelected(null),
              ),
            ..._presets.map((preset) {
              final isActive = currentMinutes == preset.$1;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  isActive ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: isActive ? AppColors.accent : AppColors.textDim,
                ),
                title: Text(preset.$2),
                onTap: () => onSelected(preset.$1),
              );
            }),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                currentMinutes == -1 ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: currentMinutes == -1 ? AppColors.accent : AppColors.textDim,
              ),
              title: const Text('End of Episode'),
              onTap: () => onSelected(-1),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueBottomSheet extends ConsumerWidget {
  const _QueueBottomSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final queue = ref.read(playerProvider.notifier).queue;

    return Container(
      height: MediaQuery.of(context).size.height * 0.6,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
                'Up Next',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (queue.isNotEmpty)
                TextButton(
                  onPressed: () => ref.read(playerProvider.notifier).clearQueue(),
                  child: Text('Clear', style: TextStyle(color: AppColors.red)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (player.episode != null)
            _buildQueueItem(context, ref, player.episode!, 'Now Playing', true),
          if (queue.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  'No upcoming episodes',
                  style: TextStyle(color: AppColors.textTertiary),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                itemCount: queue.length,
                itemBuilder: (ctx, i) => _buildQueueItem(
                  ctx,
                  ref,
                  queue[i],
                  'Episode ${i + 1}',
                  false,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQueueItem(
    BuildContext context,
    WidgetRef ref,
    Episode episode,
    String subtitle,
    bool isPlaying,
  ) {
    return ListTile(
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
          fontSize: 14,
          fontWeight: isPlaying ? FontWeight.w600 : FontWeight.w500,
          color: isPlaying ? AppColors.accent : AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
      ),
      trailing: isPlaying
          ? null
          : IconButton(
              icon: Icon(Icons.close, size: 18, color: AppColors.textDim),
              onPressed: () => ref.read(playerProvider.notifier).removeFromQueue(episode),
            ),
    );
  }
}
