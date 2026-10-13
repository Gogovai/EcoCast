import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/ecocast_icon.dart';
import '../../data/ecocast.dart';
import '../../features/home/home_data.dart' show Podcast;
import '../../features/home/home_models.dart' show HomeLiveRoom;
import '../../features/podcast/podcast_data.dart' show Episode;

/// Base card dimensions for discovery grid
class DiscoveryCardDimensions {
  static const double cardWidth = 274;
  static const double coverSize = 274;
  static const double metadataHeight = 144;
  static const double totalHeight = coverSize + metadataHeight;
  static const double radius = 20;
}

/// A square discovery card with cover art and metadata — matches Spotify/Apple Podcasts style
class DiscoveryCard extends StatelessWidget {
  const DiscoveryCard({
    super.key,
    required this.coverUrl,
    required this.title,
    required this.subtitle,
    this.metadata,
    this.onTap,
    this.badge,
    this.width = DiscoveryCardDimensions.cardWidth,
    this.showPlayButton = false,
    this.isPlaying = false,
  });

  final String coverUrl;
  final String title;
  final String subtitle;
  final String? metadata;
  final VoidCallback? onTap;
  final String? badge;
  final double width;
  final bool showPlayButton;
  final bool isPlaying;

  static const _background = Color(0xFF191B24);
  static const _border = Color(0xFF49303B);
  static const _muted = Color(0xFF9298AA);

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      label: '$title, $subtitle',
      child: SizedBox(
        width: width,
        child: Material(
          color: _background,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: _border, width: 1.4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: width,
                    width: width,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(19)),
                          child: AppNetworkImage(
                            url: artworkUrl(coverUrl, width: 500),
                            fit: BoxFit.cover,
                          ),
                        ),
                        if (badge != null)
                          Positioned(
                            left: 12,
                            bottom: 12,
                            child: Container(
                              constraints: BoxConstraints(maxWidth: width - 24),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xE60D0F14),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: const Color(0xFF373944)),
                              ),
                              child: Text(
                                badge!.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  letterSpacing: .6,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        if (showPlayButton)
                          Positioned(
                            right: 12,
                            bottom: 12,
                            child: Material(
                              color: Colors.white,
                              shape: const CircleBorder(),
                              child: SizedBox(
                                width: 38,
                                height: 38,
                                child: Icon(
                                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: AppColors.accent,
                                  size: 25,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 20,
                            fontWeight: FontWeight.w750,
                            height: 1.25,
                            color: Color(0xFFF3F3F7),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: _muted,
                          ),
                        ),
                        if (metadata != null && metadata!.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            metadata!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: _muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Episode card with progress bar and duration — for "Continue Listening" and "New Episodes"
class EpisodeCard extends ConsumerWidget {
  const EpisodeCard({
    super.key,
    required this.episode,
    this.podcast,
    this.progress,
    this.onTap,
    this.width = DiscoveryCardDimensions.cardWidth,
    this.compact = false,
  });

  final Episode episode;
  final Podcast? podcast;
  final double? progress; // 0.0 to 1.0
  final VoidCallback? onTap;
  final double width;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasProgress = progress != null && progress! > 0;
    final durationText = _formatDuration(episode.durationSeconds ?? 0);

    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.m),
          child: SizedBox(
            width: compact ? 132 : width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: AppNetworkImage(
                          url: artworkUrl(
                            episode.artworkUrl ?? podcast?.cover ?? '',
                            width: 400,
                          ),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    if (hasProgress)
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.only(
                              bottomLeft: Radius.circular(AppRadius.m),
                              bottomRight: Radius.circular(AppRadius.m),
                            ),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: progress!.clamp(0.0, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.evergreen,
                                borderRadius: BorderRadius.only(
                                  bottomLeft: Radius.circular(AppRadius.m),
                                  bottomRight: Radius.circular(AppRadius.m),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (!compact)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(AppRadius.s),
                          ),
                          child: Text(
                            durationText,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  episode.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 12 : AppTypography.cardTitle,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: AppColors.textPrimary,
                    letterSpacing: AppTypography.trackingTightSmall,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  podcast?.title ?? 'Unknown Podcast',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 10 : AppTypography.caption,
                    fontWeight: FontWeight.w400,
                    color: AppColors.textTertiary,
                    height: 1.3,
                  ),
                ),
                if (!compact && hasProgress) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        _formatProgress(
                          progress!,
                          episode.durationSeconds ?? 0,
                        ),
                        style: TextStyle(
                          fontSize: AppTypography.micro,
                          fontWeight: FontWeight.w500,
                          color: AppColors.evergreen,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        durationText,
                        style: TextStyle(
                          fontSize: AppTypography.micro,
                          fontWeight: FontWeight.w400,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _formatDuration(int seconds) {
    if (seconds <= 0) return '--:--';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0)
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  static String _formatProgress(double progress, int totalSeconds) {
    if (totalSeconds <= 0) return '0:00';
    final current = (totalSeconds * progress).round();
    final m = current ~/ 60;
    final s = current % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

/// Podcast/Show card with episode count and creator info
class PodcastCard extends StatelessWidget {
  const PodcastCard({
    super.key,
    required this.podcast,
    this.onTap,
    this.width = DiscoveryCardDimensions.cardWidth,
    this.showEpisodeCount = true,
  });

  final Podcast podcast;
  final VoidCallback? onTap;
  final double width;
  final bool showEpisodeCount;

  @override
  Widget build(BuildContext context) {
    final episodeText = showEpisodeCount && podcast.episodes > 0
        ? '${podcast.episodes} episode${podcast.episodes == 1 ? '' : 's'}'
        : podcast.creator;

    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.m),
          child: SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.m),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: AppNetworkImage(
                      url: artworkUrl(podcast.cover, width: 400),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  podcast.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppTypography.cardTitle,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: AppColors.textPrimary,
                    letterSpacing: AppTypography.trackingTightSmall,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  podcast.creator,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w400,
                    color: AppColors.textTertiary,
                    height: 1.3,
                  ),
                ),
                if (showEpisodeCount) ...[
                  const SizedBox(height: 2),
                  Text(
                    episodeText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textTertiary,
                      height: 1.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Live room card with listener count and live indicator — grid style for responsive layout
class LiveRoomCard extends StatelessWidget {
  const LiveRoomCard({
    super.key,
    required this.room,
    this.onTap,
    this.width = 180,
    this.compact = false,
  });

  final HomeLiveRoom room;
  final VoidCallback? onTap;
  final double width;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.l),
          child: SizedBox(
            width: width,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.l),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Cover image with status badge
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(AppRadius.l),
                          topRight: Radius.circular(AppRadius.l),
                        ),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: room.coverUrl?.isNotEmpty == true
                              ? AppNetworkImage(
                                  url: artworkUrl(room.coverUrl!, width: 400),
                                  fit: BoxFit.cover,
                                )
                              : ColoredBox(
                                  color: AppColors.surfaceSubtle,
                                  child: Center(
                                    child: EcoCastIcon(
                                      EcoCastIconType.live,
                                      size: 40,
                                      color: AppColors.evergreen,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      // LIVE badge
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.red,
                            borderRadius: BorderRadius.circular(AppRadius.s),
                          ),
                          child: const Text(
                            'LIVE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                      // Category badge
                      Positioned(
                        bottom: 10,
                        left: 10,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 140),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(AppRadius.s),
                          ),
                          child: Text(
                            room.category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  // Content
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      13,
                      compact ? 8 : 12,
                      13,
                      compact ? 8 : 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          room.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 13 : AppTypography.cardTitle,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                            height: 1.25,
                          ),
                        ),
                        SizedBox(height: compact ? 3 : 5),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                room.hostName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: compact ? 11 : AppTypography.caption,
                                  color: AppColors.textTertiary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.people_outline_rounded,
                              size: compact ? 11 : 13,
                              color: AppColors.textTertiary,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              _formatListeners(room.listeners),
                              style: TextStyle(
                                fontSize: compact ? 10 : AppTypography.micro,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: compact ? 6 : 10),
                        // Join action
                        Row(
                          children: [
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: compact ? 13 : 15,
                              color: AppColors.evergreenBright,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Join room',
                              style: TextStyle(
                                fontSize: compact ? 11 : AppTypography.caption,
                                fontWeight: FontWeight.w700,
                                color: AppColors.evergreenBright,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _formatListeners(int listeners) {
    if (listeners >= 1000) {
      return '${(listeners / 1000).toStringAsFixed(1)}K';
    }
    return listeners.toString();
  }
}

class LiveDot extends StatelessWidget {
  const LiveDot({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 7,
    height: 7,
    child: DecoratedBox(
      decoration: BoxDecoration(color: AppColors.red, shape: BoxShape.circle),
    ),
  );
}

/// Grid layout for discovery cards — responsive column count
class DiscoveryGrid extends StatelessWidget {
  const DiscoveryGrid({
    super.key,
    required this.children,
    this.spacing = 14,
    this.runSpacing = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final List<Widget> children;
  final double spacing;
  final double runSpacing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Wrap(spacing: spacing, runSpacing: runSpacing, children: children),
    );
  }
}

/// Horizontal rail for discovery cards (legacy horizontal scroll)
class DiscoveryRail extends StatelessWidget {
  const DiscoveryRail({
    super.key,
    required this.children,
    this.height = DiscoveryCardDimensions.totalHeight,
    this.spacing = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final List<Widget> children;
  final double height;
  final double spacing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        padding: padding,
        scrollDirection: Axis.horizontal,
        itemCount: children.length,
        separatorBuilder: (_, _) => SizedBox(width: spacing),
        itemBuilder: (_, i) => children[i],
      ),
    );
  }
}

/// Section header with "See all" action
class DiscoverySectionHeader extends StatelessWidget {
  const DiscoverySectionHeader({
    super.key,
    required this.title,
    this.onSeeAll,
    this.leading,
    this.trailing,
  });

  final String title;
  final VoidCallback? onSeeAll;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Text(
            title,
            style: TextStyle(
              fontSize: AppTypography.section,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              letterSpacing: AppTypography.trackingTightSmall,
            ),
          ),
          const Spacer(),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'See all',
                style: TextStyle(
                  fontSize: AppTypography.label,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                  letterSpacing: AppTypography.trackingWide,
                ),
              ),
            ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// Empty state for discovery sections
class DiscoveryEmptyState extends StatelessWidget {
  const DiscoveryEmptyState({
    super.key,
    this.icon = Icons.search_off_rounded,
    this.title = 'Nothing to discover',
    this.subtitle = 'New content will appear here soon.',
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.textDim),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: AppTypography.titleM,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTypography.bodyS,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
