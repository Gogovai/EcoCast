import '../live/widgets/live_identity.dart';

import 'package:ecocast/core/widgets/creator_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/ecocast_icon.dart';
import '../../data/ecocast.dart';
import '../../features/home/home_data.dart' show Podcast;
import '../../features/home/home_models.dart' show HomeLiveRoom;
import '../../features/podcast/podcast_data.dart' show Episode;

/// Shared responsive sizing for every left-aligned discovery grid. Keep the
/// breakpoints and gutters identical across podcasts, episodes, creators and
/// live rooms so shelves never drift out of alignment.
class DiscoveryGridMetrics {
  static const double horizontalPadding = 20;
  static const double spacing = 14;

  static int columnsFor(double availableWidth) => availableWidth >= 1050
      ? 5
      : availableWidth >= 760
      ? 4
      : availableWidth >= 500
      ? 3
      : 2;

  static double cardWidthFor(double maxWidth) {
    final available = (maxWidth - horizontalPadding * 2)
        .clamp(0.0, double.infinity)
        .toDouble();
    final columns = columnsFor(available);
    return ((available - spacing * (columns - 1)) / columns)
        .clamp(112.0, 220.0)
        .toDouble();
  }
}

/// Base card dimensions for discovery grid
class DiscoveryCardDimensions {
  static const double cardWidth = 150;
  static const double coverSize = 150;
  static const double metadataHeight = 96;
  static const double totalHeight = coverSize + metadataHeight;
  static const double radius = 14;

  /// Fixed heights for metadata lines to ensure consistent card sizing
  static const double titleMaxLines = 1;
  static const double subtitleMaxLines = 1;
  static const double metadataMaxLines = 1;
}

/// The portrait and follow control are separate accessible actions.
class CreatorDiscoveryCard extends StatelessWidget {
  const CreatorDiscoveryCard({
    super.key,
    required this.userId,
    required this.name,
    required this.avatar,
    required this.followers,
    required this.verified,
    required this.width,
    this.onTap,
    this.following,
    this.onFollow,
    this.retry = false,
  });
  final String name, userId, avatar, followers;
  final bool verified, retry;
  final bool? following;
  final double width;
  final VoidCallback? onTap, onFollow;

  @override
  Widget build(BuildContext context) {
    final active = following == true;
    final accent = AppColors.evergreenBright;
    final label = name.trim().isEmpty ? 'Creator' : name.trim();
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            child: InkWell(
              onTap: onTap,
              customBorder: const StadiumBorder(),
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipOval(
                        child: Avatar(
                          photoId: avatar.trim(),
                          size: width.clamp(72.0, 96.0).toDouble(),
                        ),
                      ),
                      if (verified)
                        Positioned(
                          bottom: 0,
                          right: 9,
                          child: CreatorCheck(userId, size: 19),
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  // Give moderately long names a little extra space without
                  // allowing unbounded shrinking or overriding large text.
                  SizedBox(
                    height: MediaQuery.textScalerOf(context)
                        .scale(width < 160 ? 19 : 22),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth:
                              width *
                              (MediaQuery.textScalerOf(context).scale(16) > 18
                                  ? 1.0
                                  : 1.2),
                        ),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: width < 160 ? 14 : 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${followers.isEmpty ? '0' : followers} ${followers == '1' ? 'Follower' : 'Followers'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: width < 160 ? 12 : 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (userId.isNotEmpty)
            Semantics(
              label: retry
                  ? 'Retry follow status'
                  : active
                  ? 'Unfollow $label'
                  : 'Follow $label',
              child: OutlinedButton(
                onPressed: onFollow,
                style: OutlinedButton.styleFrom(
                  backgroundColor: active ? Colors.transparent : accent,
                  foregroundColor: active ? accent : AppColors.background,
                  disabledForegroundColor: active
                      ? AppColors.background
                      : AppColors.textSecondary,
                  side: BorderSide(color: accent, width: 1.6),
                  shape: const StadiumBorder(),
                  minimumSize: const Size(90, 36),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                ),
                child: Text(
                  retry
                      ? 'RETRY'
                      : following == null
                      ? '…'
                      : active
                      ? 'Unfollow'
                      : 'Follow',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A square discovery card with cover art and metadata — matches Spotify/Apple Podcasts style
class DiscoveryCard extends StatelessWidget {
  const DiscoveryCard({
    super.key,
    required this.coverUrl,
    required this.title,
    required this.subtitle,
    this.creatorId = '',
    this.description,
    this.metadata,
    this.onTap,
    this.badge,
    this.width = DiscoveryCardDimensions.cardWidth,
    this.showPlayButton = false,
    this.isPlaying = false,
  });

  final String coverUrl;
  final String title;
  final String creatorId;
  final String subtitle;

  /// Optional real episode summary / show notes.
  final String? description;
  final String? metadata;
  final VoidCallback? onTap;
  final String? badge;
  final double width;
  final bool showPlayButton;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    final cover = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.m),
      child: AspectRatio(
        aspectRatio: 1,
        child: AppNetworkImage(
          url: artworkUrl(coverUrl, width: 400),
          fit: BoxFit.cover,
        ),
      ),
    );

    final playOverlay = showPlayButton
        ? Positioned.fill(
            child: Material(
              color: Colors.black.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(AppRadius.m),
              child: Center(
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.evergreen,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: AppColors.onAccent,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
          )
        : const SizedBox.shrink();

    final badgeWidget = badge != null
        ? Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.evergreen,
                borderRadius: BorderRadius.circular(AppRadius.s),
              ),
              child: Text(
                badge!,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onAccent,
                ),
              ),
            ),
          )
        : const SizedBox.shrink();

    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.m),
          child: Container(
            width: width,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.m),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(children: [cover, playOverlay, badgeWidget]),
                SizedBox(
                  height: DiscoveryCardDimensions.metadataHeight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: DiscoveryCardDimensions.titleMaxLines
                              .toInt(),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppTypography.cardTitle,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: AppColors.textPrimary,
                            letterSpacing: AppTypography.trackingTightSmall,
                          ),
                        ),
                        if (description?.trim().isNotEmpty == true) ...[
                          const SizedBox(height: 3),
                          Text(
                            description!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                              height: 1.25,
                            ),
                          ),
                        ],
                        const SizedBox(height: 3),
                        LiveIdentity(
                          creatorId,
                          Text(
                            subtitle,
                            maxLines: DiscoveryCardDimensions.subtitleMaxLines
                                .toInt(),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppTypography.caption,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textTertiary,
                              height: 1.3,
                            ),
                          ),
                        ),
                        if (metadata != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            metadata!,
                            maxLines: DiscoveryCardDimensions.metadataMaxLines
                                .toInt(),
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
              ],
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
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.m),
          child: Container(
            width: compact ? 132 : width,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.m),
              border: Border.all(color: AppColors.border),
            ),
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
                SizedBox(
                  height: compact
                      ? null
                      : DiscoveryCardDimensions.metadataHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        Text(
                          episode.title,
                          maxLines: 1,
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
                        LiveIdentity(
                          podcast?.creatorId ?? '',
                          Text(
                            podcast?.creator ?? 'Unknown creator',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 10 : AppTypography.caption,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textTertiary,
                              height: 1.3,
                            ),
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

/// Podcast card used by discovery shelves and Supabase-uploaded shows.
/// Artwork, category badge and text metadata stay in one consistent bordered
/// card, regardless of whether the show is seeded or uploaded by a creator.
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
    final radius = BorderRadius.circular(14);
    final episodeText = showEpisodeCount && podcast.episodes > 0
        ? '${podcast.episodes} episode${podcast.episodes == 1 ? '' : 's'}'
        : podcast.creator;

    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      child: Material(
        color: AppColors.surface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            width: width,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(13),
                        ),
                        child: AppNetworkImage(
                          url: artworkUrl(podcast.cover, width: 500),
                          fit: BoxFit.cover,
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0x99000000)],
                            stops: [0.48, 1],
                          ),
                        ),
                      ),
                      if (podcast.isLive)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.red,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'LIVE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: Container(
                          constraints: BoxConstraints(maxWidth: width - 16),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xD9101218),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            podcast.category.isEmpty
                                ? 'PODCAST'
                                : podcast.category.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: DiscoveryCardDimensions.metadataHeight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        Text(
                          podcast.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppTypography.cardTitle,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: AppColors.textPrimary,
                            letterSpacing: AppTypography.trackingTightSmall,
                          ),
                        ),
                        if (podcast.description.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            podcast.description.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              height: 1.25,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        LiveIdentity(
                          podcast.creatorId,
                          Text(
                            podcast.creator,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppTypography.caption,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ),
                        if (showEpisodeCount && podcast.episodes > 0) ...[
                          const SizedBox(height: 2),
                          Text(
                            episodeText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppTypography.micro,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
                      ],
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

                        if (room.description.trim().isNotEmpty) ...[
                          SizedBox(height: compact ? 3 : 5),
                          Text(
                            room.description.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 10 : 11,
                              height: 1.3,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                        SizedBox(height: compact ? 3 : 5),
                        Row(
                          children: [
                            Expanded(
                              child: LiveIdentity(
                                room.hostId,
                                Text(
                                  room.hostName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: compact
                                        ? 11
                                        : AppTypography.caption,
                                    color: AppColors.textTertiary,
                                  ),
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
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth;
          final columns = DiscoveryGridMetrics.columnsFor(availableWidth);
          final maxRowWidth = columns * 220.0 + spacing * (columns - 1);
          // Cap the grid to the selected number of card columns. Without this
          // constraint, a Wrap could fit a sixth card on wide monitors even
          // though the responsive width calculation was designed for five.
          return Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: availableWidth.clamp(0.0, maxRowWidth).toDouble(),
              child: Wrap(
                alignment: WrapAlignment.start,
                runAlignment: WrapAlignment.start,
                crossAxisAlignment: WrapCrossAlignment.start,
                spacing: spacing,
                runSpacing: runSpacing,
                children: children,
              ),
            ),
          );
        },
      ),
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
