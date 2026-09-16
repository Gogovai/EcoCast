import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/animations/app_animations.dart';
import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/theme/app_blur.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_glass.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/glass_container.dart';
import '../../core/widgets/platform_icon.dart';
import '../../core/widgets/sheet_chrome.dart';
import '../../core/widgets/waveform_bars.dart';
import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart';
import '../podcast/podcast_data.dart';
import 'player_provider.dart';

final _playerPodcastsProvider = FutureProvider.autoDispose<List<Podcast>>((ref) {
  return ref.read(podcastRepositoryProvider).getPodcasts();
});

final _playerEpisodesProvider = FutureProvider.autoDispose<List<Episode>>((ref) async {
  final podcasts = await ref.watch(_playerPodcastsProvider.future);
  final first = podcasts.firstOrNull;
  if (first == null) return const [];
  return ref.read(podcastRepositoryProvider).getEpisodes(first.id);
});

/// Pixel-faithful port of the React `PlayerScreen` (`src/App.tsx`).
///
/// Now Playing header → rotating disc artwork (shared hero with the podcast
/// detail cover) → title / episode / creator + favorite → animated waveform →
/// progress slider with times → transport controls → glass utility tiles
/// (speed, queue, sleep, download, share). Playback state lives in
/// [playerProvider] so the floating mini player stays in sync. UI only — no
/// audio engine connected yet.
class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage>
    with SingleTickerProviderStateMixin {
  /// 10s-per-turn disc spin, running while playing (React `.spin-disc`).
  late final AnimationController _spin;

  bool _downloaded = false;
  bool _liked = false;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(vsync: this, duration: AppAnimations.spinSlow);
    if (ref.read(playerProvider).isPlaying) _spin.repeat();
    _loadEngagement();
  }

  /// Loads the real episode engagement state (like + download) so the
  /// heart and download tiles reflect persisted state.
  Future<void> _loadEngagement() async {
    final episodeId = ref.read(playerProvider).episode?.id;
    if (episodeId == null) return;
    try {
      final repo = ref.read(podcastRepositoryProvider);
      final results = await Future.wait([
        repo.isEpisodeLiked(episodeId),
        repo.isDownloaded(episodeId),
      ]);
      if (!mounted) return;
      setState(() {
        _liked = results[0];
        _downloaded = results[1];
      });
    } catch (_) {
      // Engagement is best-effort — keep the local defaults on failure.
    }
  }

  Future<void> _toggleLike() async {
    final episodeId = ref.read(playerProvider).episode?.id;
    if (episodeId == null) return;
    setState(() => _liked = !_liked);
    try {
      await ref.read(podcastRepositoryProvider).toggleEpisodeLike(episodeId);
    } catch (_) {
      if (mounted) setState(() => _liked = !_liked);
    }
  }

  Future<void> _toggleDownload() async {
    final episodeId = ref.read(playerProvider).episode?.id;
    if (episodeId == null) return;
    setState(() => _downloaded = !_downloaded);
    try {
      await ref.read(podcastRepositoryProvider).toggleDownload(episodeId);
    } catch (_) {
      if (mounted) setState(() => _downloaded = !_downloaded);
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  static String _fmt(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  static String _fmtSpeed(double speed) =>
      '${(speed * 100).round() / 100}×';

  String get _sleepLabel {
    final minutes = ref.read(playerProvider).sleepMinutes;
    return switch (minutes) {
      null => 'Sleep',
      -1 => 'End',
      final m => '${m}m',
    };
  }

  void _onShare() {
    final player = ref.read(playerProvider);
    final episode = player.episode;
    if (episode == null) return;
    final url = 'https://ecocast.vercel.app/episode/${episode.id}';
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Episode link copied'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final podcastsAsync = ref.watch(_playerPodcastsProvider);
    final episodesAsync = ref.watch(_playerEpisodesProvider);
    final fallbackPodcast = podcastsAsync.asData?.value.firstOrNull;
    final fallbackEpisode = episodesAsync.asData?.value.firstOrNull;
    final podcast = player.podcast ?? fallbackPodcast;
    final episode = player.episode ?? fallbackEpisode;
    if (podcast == null || episode == null) return const SizedBox.shrink();

    // Keep the disc spinning only while playing.
    if (player.isPlaying && !_spin.isAnimating) _spin.repeat();
    if (!player.isPlaying && _spin.isAnimating) _spin.stop();

    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return FocusTraversalGroup(
      child: Scaffold(
        backgroundColor:
            AppColors.background,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.phoneShellMaxWidth,
            ),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xl + 4,
                MediaQuery.paddingOf(context).top + AppSpacing.m,
                AppSpacing.xl + 4,
                AppSpacing.xxxl,
              ),
              child: Column(
                children: [
                  _buildHeader(isDark, text, muted, podcast.category),
                  const SizedBox(height: AppSpacing.hero),
                  _buildArtwork(podcast, player.isPlaying),
                  const SizedBox(height: AppSpacing.hero),
                  _buildInfo(text, muted, podcast.title, episode, podcast.creator),
                  const SizedBox(height: AppSpacing.l),
                  _buildWaveform(player.isPlaying),
                  const SizedBox(height: AppSpacing.xsPlus),
                  _buildSlider(isDark, player.progress),
                  const SizedBox(height: AppSpacing.xsPlus),
                  _buildTimes(muted, player.positionSeconds, player.durationSeconds),
                  const SizedBox(height: AppSpacing.mPlus),
                  _buildControls(isDark, player.isPlaying),
                  const SizedBox(height: AppSpacing.xxl),
                  _buildExtras(isDark, muted, player.speed),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Header ──────────────────────────────────────────────────────────

  Widget _buildHeader(
    bool isDark,
    Color text,
    Color muted,
    String category,
  ) {
    return Row(
      children: [
        Semantics(
          label: 'Back',
          button: true,
          child: _GlassControlTile(
            size: 40,
            onTap: () => context.pop(),
            child: Icon(
              Icons.arrow_back_rounded,
              color: AppColors.textPrimary,
              size: AppIconSizes.nav,
            ),
          ),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                'Now Playing',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: AppColors.eco,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  color: muted,
                ),
              ),
            ],
          ),
        ),
        Semantics(
          label: 'More options',
          button: true,
          child: _GlassControlTile(
            size: 40,
            onTap: _showMoreSheet,
            child: Icon(
              Icons.more_horiz_rounded,
              color: AppColors.textTertiary,
              size: AppIconSizes.action,
            ),
          ),
        ),
      ],
    );
  }

  // ── Artwork ─────────────────────────────────────────────────────────

  Widget _buildArtwork(Podcast podcast, bool isPlaying) {
    return Center(
      child: Hero(
        // Shared with the podcast detail cover — the artwork flies in when
        // the player is opened from a podcast.
        tag: 'player-art-${podcast.id}',
        // RepaintBoundary isolates the rotating artwork layer so the disc
        // spins without repainting the rest of the player page.
        child: RepaintBoundary(
          child: Container(
            width: 248,
            height: 248,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: AppShadows.disc,
            ),
            child: ClipOval(
              child: RotationTransition(
                turns: _spin,
                child: AppNetworkImage(
                  url:
                      'https://images.unsplash.com/photo-${podcast.cover}?w=496&h=496&fit=crop&auto=format',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Info + favorite ─────────────────────────────────────────────────

  Widget _buildInfo(
    Color text,
    Color muted,
    String title,
    Episode episode,
    String creator,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.titleM,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: text,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                episode.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.cardTitle,
                  fontWeight: FontWeight.w600,
                  color: AppColors.eco,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                creator,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w500,
                  color: muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.m),
        // React: 44×44 `${CORAL}18` heart.
        Semantics(
          label: _liked ? 'Remove from favorites' : 'Add to favorites',
          button: true,
          child: GestureDetector(
            onTap: _toggleLike,
            child: AnimatedContainer(
              duration: AppAnimations.toggle,
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.coral.withValues(alpha: 0x18 / 255),
              ),
              child: Icon(
                _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: AppColors.coral,
                size: AppIconSizes.action,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Waveform ────────────────────────────────────────────────────────

  Widget _buildWaveform(bool isPlaying) {
    return Center(
      child: WaveformBars(
        count: 44,
        color: AppColors.accent,
        height: 28,
        playing: isPlaying,
        minimal: true,
      ),
    );
  }

  // ── Slider + times ─────────────────────────────────────────────────

  Widget _buildSlider(bool isDark, double progress) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 4,
        activeTrackColor: AppColors.accent,
        inactiveTrackColor: isDark
            ? Colors.white.withValues(alpha: 0.12)
            : Colors.black.withValues(alpha: 0.10),
        thumbColor: AppColors.accent,
        overlayColor: AppColors.accent.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      ),
      child: Slider(
        value: progress.clamp(0.0, 1.0),
        onChanged: (value) =>
            ref.read(playerProvider.notifier).seek(value),
      ),
    );
  }

  Widget _buildTimes(Color muted, int positionSeconds, int totalSeconds) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            _fmt(positionSeconds),
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: muted,
            ),
          ),
          Text(
            _fmt(totalSeconds),
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }

  // ── Transport controls ──────────────────────────────────────────────

  Widget _buildControls(bool isDark, bool isPlaying) {
    final notifier = ref.read(playerProvider.notifier);
    final player = ref.read(playerProvider);
    final iconColor = AppColors.textTertiary;
    final accent = AppColors.accent;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        Semantics(
          label: player.shuffle ? 'Shuffle off' : 'Shuffle on',
          button: true,
          child: _TransportButton(
            onTap: notifier.toggleShuffle,
            child: PlatformIcon(
              icon: const AppIcon(
                Icons.shuffle_rounded,
                cupertino: CupertinoIcons.shuffle,
              ),
              size: AppIconSizes.transport,
              color: player.shuffle ? accent : iconColor,
            ),
          ),
        ),
        // React's placeholders restart (0) and jump +15%; we use the standard
        // ±15s skip for both — layout matches the reference exactly.
        Semantics(
          label: 'Skip back 15 seconds',
          button: true,
          child: _TransportButton(
            onTap: notifier.skipBack,
            child: Icon(
              Icons.skip_previous_rounded,
              color: iconColor,
              size: AppIconSizes.transport,
            ),
          ),
        ),
        // React: 68px gradient play circle with eco glow.
        Semantics(
          label: isPlaying ? 'Pause' : 'Play',
          button: true,
          child: GestureDetector(
            onTap: notifier.togglePlay,
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                gradient: AppGradients.primary,
                shape: BoxShape.circle,
                boxShadow: AppShadows.buttonStrong(AppColors.accent),
              ),
              child: Icon(
                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: AppIconSizes.playPrimary,
              ),
            ),
          ),
        ),
        Semantics(
          label: 'Skip forward 15 seconds',
          button: true,
          child: _TransportButton(
            onTap: notifier.skipForward,
            child: Icon(
              Icons.skip_next_rounded,
              color: iconColor,
              size: AppIconSizes.transport,
            ),
          ),
        ),
        Semantics(
          label: 'Repeat: ${player.repeat.name}',
          button: true,
          child: _TransportButton(
            onTap: notifier.cycleRepeat,
            child: PlatformIcon(
              icon: AppIcon(
                player.repeat == PlayerRepeatMode.one
                    ? Icons.repeat_one_rounded
                    : Icons.repeat_rounded,
                cupertino: player.repeat == PlayerRepeatMode.one
                    ? CupertinoIcons.repeat
                    : CupertinoIcons.repeat,
              ),
              size: AppIconSizes.transport,
              color: player.repeat == PlayerRepeatMode.off ? iconColor : accent,
            ),
          ),
        ),
      ],
    );
  }

  // ── Extra glass controls ────────────────────────────────────────────

  Widget _buildExtras(bool isDark, Color muted, double speed) {
    final accentColor = AppColors.eco;
    final sleepMinutes = ref.watch(playerProvider).sleepMinutes;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _ExtraControl(
          label: _fmtSpeed(speed),
          isDark: isDark,
          muted: muted,
          onTap: _showSpeedSheet,
          child: Icon(
            Icons.speed_rounded,
            color: speed == 1.0 ? muted : accentColor,
            size: AppIconSizes.action,
          ),
        ),
        _ExtraControl(
          label: 'Queue',
          isDark: isDark,
          muted: muted,
          onTap: _showQueueSheet,
          child: Icon(
            Icons.queue_music_rounded,
            color: muted,
            size: AppIconSizes.action,
          ),
        ),
        _ExtraControl(
          label: _sleepLabel,
          isDark: isDark,
          muted: muted,
          onTap: _showSleepSheet,
          child: Icon(
            Icons.nightlight_round,
            color: sleepMinutes == null ? muted : accentColor,
            size: AppIconSizes.action,
          ),
        ),
        _ExtraControl(
          label: _downloaded ? 'Saved' : 'Download',
          isDark: isDark,
          muted: muted,
          onTap: _toggleDownload,
          child: Icon(
            _downloaded ? Icons.download_done_rounded : Icons.download_rounded,
            color: _downloaded ? accentColor : muted,
            size: AppIconSizes.action,
          ),
        ),
        _ExtraControl(
          label: 'Share',
          isDark: isDark,
          muted: muted,
          onTap: _onShare,
          child: Icon(
            Icons.ios_share_rounded,
            color: muted,
            size: AppIconSizes.action,
          ),
        ),
      ],
    );
  }

  // ── Sheets ──────────────────────────────────────────────────────────

  static const List<String> _speedOptions = [
    '0.75×',
    '1.0×',
    '1.25×',
    '1.5×',
    '2.0×',
  ];

  static const List<(String, int?)> _sleepOptions = [
    ('Off', null),
    ('15 min', 15),
    ('30 min', 30),
    ('45 min', 45),
    ('60 min', 60),
    ('End of episode', -1),
  ];

  void _showSpeedSheet() {
    final current = _fmtSpeed(ref.read(playerProvider).speed);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (context) => OptionSheet(
        title: 'Playback Speed',
        options: _speedOptions,
        selected: current,
        onSelect: (option) {
          ref
              .read(playerProvider.notifier)
              .setSpeed(double.parse(option.replaceFirst('×', '')));
          Navigator.of(context).pop();
        },
      ),
    );
  }

  void _showSleepSheet() {
    final current = ref.read(playerProvider).sleepMinutes;
    final selected = switch (current) {
      null => 'Off',
      -1 => 'End of episode',
      final m => '$m min',
    };
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (context) => OptionSheet(
        title: 'Sleep Timer',
        options: _sleepOptions.map((o) => o.$1).toList(growable: false),
        selected: selected,
        onSelect: (option) {
          for (final o in _sleepOptions) {
            if (o.$1 == option) {
              ref.read(playerProvider.notifier).setSleepTimer(o.$2);
              break;
            }
          }
          Navigator.of(context).pop();
        },
      ),
    );
  }

  void _showQueueSheet() {
    final player = ref.read(playerProvider);
    final podcastsAsync = ref.read(_playerPodcastsProvider);
    final episodesAsync = ref.read(_playerEpisodesProvider);
    final fallbackPodcast = podcastsAsync.asData?.value.firstOrNull;
    final fallbackEpisode = episodesAsync.asData?.value.firstOrNull;
    final current = player.episode?.number ?? fallbackEpisode?.number ?? 0;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (context) => _QueueSheet(
        podcastTitle: player.podcast?.title ?? fallbackPodcast?.title ?? '',
        episodes: episodesAsync.asData?.value ?? [fallbackEpisode ?? player.episode!].whereType<Episode>().toList(),
        currentEpisode: current,
        onSelect: (episode) {
          ref.read(playerProvider.notifier).setEpisode(episode);
          Navigator.of(context).pop();
        },
      ),
    );
  }

  void _showMoreSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tileColor = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.05);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (sheetContext) => SheetChrome(
        title: 'More',
        children: [
          _SheetAction(
            icon: _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: AppColors.coral,
            label: _liked ? 'Remove from Favorites' : 'Add to Favorites',
            background: tileColor,
            onTap: () {
              Navigator.of(sheetContext).pop();
              _toggleLike();
            },
          ),
          _SheetAction(
            icon:
                _downloaded ? Icons.download_done_rounded : Icons.download_rounded,
            color: AppColors.eco,
            label: _downloaded ? 'Downloaded' : 'Download',
            background: tileColor,
            onTap: () {
              Navigator.of(sheetContext).pop();
              _toggleDownload();
            },
          ),
          _SheetAction(
            icon: Icons.ios_share_rounded,
            color: AppColors.eco,
            label: 'Share',
            background: tileColor,
            onTap: () {
              Navigator.of(sheetContext).pop();
              _onShare();
            },
          ),
        ],
      ),
    );
  }
}

// ── Glass header tiles ───────────────────────────────────────────────

/// Frosted square button (React `rgba(255,255,255,0.08)` / `rgba(0,0,0,0.06)`
/// chips) with a real blur pass for the glass look.
class _GlassControlTile extends StatelessWidget {
  const _GlassControlTile({
    required this.size,
    required this.onTap,
    required this.child,
  });

  final double size;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Tooltip(
      message: 'Back',
      triggerMode: TooltipTriggerMode.longPress,
      child: GestureDetector(
        onTap: onTap,
        child: GlassContainer(
          spec: GlassSpec(
            background: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            blurSigma: AppBlur.glass,
            saturation: AppBlur.saturationGlass,
            borderColor: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.05),
          ),
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: SizedBox(width: size, height: size, child: child),
        ),
      ),
    );
  }
}

// ── Transport buttons ────────────────────────────────────────────────

class _TransportButton extends StatelessWidget {
  const _TransportButton({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(child: child),
      ),
    );
  }
}

// ── Extra glass control (speed / queue / sleep / download / share) ───

class _ExtraControl extends StatelessWidget {
  const _ExtraControl({
    required this.label,
    required this.isDark,
    required this.muted,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool isDark;
  final Color muted;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassContainer(
              spec: GlassSpec(
                background: isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.05),
                blurSigma: AppBlur.glass,
                saturation: AppBlur.saturationGlass,
                borderColor: isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.04),
              ),
              borderRadius: BorderRadius.circular(AppRadius.thumb),
              child: SizedBox(width: 42, height: 42, child: child),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Row action used by the "more" sheet.
class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.color,
    required this.label,
    required this.background,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.s),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: AppIconSizes.action),
            const SizedBox(width: AppSpacing.m),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w600,
                color: text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Queue sheet ──────────────────────────────────────────────────────

class _QueueSheet extends StatelessWidget {
  const _QueueSheet({
    required this.podcastTitle,
    required this.episodes,
    required this.currentEpisode,
    required this.onSelect,
  });

  final String podcastTitle;
  final List<Episode> episodes;
  final int currentEpisode;
  final ValueChanged<Episode> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return SheetChrome(
      title: 'Queue',
      children: [
        Text(
          podcastTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.meta,
            color: muted,
          ),
        ),
        const SizedBox(height: AppSpacing.sPlus),
        for (final episode in episodes)
          GestureDetector(
            onTap: () => onSelect(episode),
            child: Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.s),
              padding: const EdgeInsets.all(AppSpacing.m),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(AppRadius.l),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.eco.withValues(alpha: 0x18 / 255),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      '#${episode.number}',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w800,
                        color: AppColors.eco,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          episode.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.cardTitle,
                            fontWeight: episode.number == currentEpisode
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: episode.number == currentEpisode
                                ? AppColors.eco
                                : text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          episode.duration,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.caption,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    episode.number == currentEpisode
                        ? Icons.graphic_eq_rounded
                        : Icons.play_arrow_rounded,
                    color: AppColors.eco,
                    size: AppIconSizes.action,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
