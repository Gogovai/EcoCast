/// Share Content Preview Widget.
///
/// Displays a compact preview of the content being shared.
library;

import 'package:flutter/material.dart';

import '../../../core/share/share.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_network_image.dart';

/// Compact preview of shareable content.
class ShareContentPreview extends StatelessWidget {
  const ShareContentPreview({
    super.key,
    required this.content,
    this.positionSeconds,
    this.compact = false,
  });

  final ShareContent content;
  final int? positionSeconds;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.l,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Thumbnail
          _buildThumbnail(isDark),
          const SizedBox(width: AppSpacing.m),
          // Content info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Type badge
                _TypeBadge(type: content.type, isLive: content.isLive),
                const SizedBox(height: AppSpacing.xs),
                // Title
                Text(
                  content.title,
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: compact ? AppTypography.meta : AppTypography.body,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (content.creatorName != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Row(
                    children: [
                      if (content.creatorAvatarUrl != null)
                        _CreatorAvatar(avatarUrl: content.creatorAvatarUrl!),
                      if (content.creatorAvatarUrl != null)
                        const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          content.creatorName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: compact ? AppTypography.micro : AppTypography.meta,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      if (content.creatorHandle != null) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          content.creatorHandle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: compact ? AppTypography.micro : AppTypography.meta,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                // Timestamp for episodes
                if (content.type == ShareContentType.episode &&
                    content.positionSeconds != null &&
                    content.positionSeconds! > 0) ...[
                  const SizedBox(height: AppSpacing.xs),
                  _TimestampLabel(positionSeconds: content.positionSeconds!),
                ],
                // Live indicator
                if (content.isLive) ...[
                  const SizedBox(height: AppSpacing.xs),
                  _LiveIndicator(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(bool isDark) {
    final size = compact ? 56.0 : 72.0;
    final radius = compact ? AppRadius.s : AppRadius.m;

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: content.thumbnailUrl != null && content.thumbnailUrl!.isNotEmpty
            ? AppNetworkImage(
                url: content.thumbnailUrl!,
                fit: BoxFit.cover,
              )
            : _buildPlaceholder(isDark, size),
      ),
    );
  }

  Widget _buildPlaceholder(bool isDark, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      ),
      child: Center(
        child: Icon(
          content.type == ShareContentType.podcast
              ? Icons.podcasts_rounded
              : content.type == ShareContentType.episode
                  ? Icons.music_note_rounded
                  : content.type == ShareContentType.liveRoom
                      ? Icons.graphic_eq_rounded
                      : content.type == ShareContentType.creatorProfile
                          ? Icons.person_rounded
                          : Icons.playlist_play_rounded,
          size: size * 0.4,
          color: AppColors.textTertiary,
        ),
      ),
    );
  }
}

/// Type badge showing content type and live status.
class _TypeBadge extends StatelessWidget {
  const _TypeBadge({
    required this.type,
    required this.isLive,
  });

  final ShareContentType type;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (type) {
      ShareContentType.podcast => ('Podcast', AppColors.indigo),
      ShareContentType.episode => ('Episode', AppColors.violet),
      ShareContentType.creatorProfile => ('Creator', AppColors.gold),
      ShareContentType.liveRoom => ('Live', AppColors.red),
      ShareContentType.playlist => ('Playlist', AppColors.emerald),
      ShareContentType.audiobook => ('Audiobook', AppColors.amber),
      ShareContentType.communityPost => ('Post', AppColors.sky),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.xs),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLive) ...[
            Container(
              width: 5,
              height: 5,
              decoration: const BoxDecoration(
                color: AppColors.red,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              'LIVE',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 8,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: AppColors.red,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Creator avatar in preview.
class _CreatorAvatar extends StatelessWidget {
  const _CreatorAvatar({required this.avatarUrl});

  final String avatarUrl;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        width: 16,
        height: 16,
        child: AppNetworkImage(
          url: avatarUrl,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

/// Timestamp label for episode sharing.
class _TimestampLabel extends StatelessWidget {
  const _TimestampLabel({required this.positionSeconds});

  final int positionSeconds;

  @override
  Widget build(BuildContext context) {
    final h = positionSeconds ~/ 3600;
    final m = (positionSeconds % 3600) ~/ 60;
    final s = positionSeconds % 60;
    final timeStr = h > 0 ? '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}' : '$m:${s.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.eco.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 10,
            color: AppColors.ecoLight,
          ),
          const SizedBox(width: 4),
          Text(
            'Start at $timeStr',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: AppColors.ecoLight,
            ),
          ),
        ],
      ),
    );
  }
}

/// Live indicator badge.
class _LiveIndicator extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.xs),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.red,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'LIVE NOW',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: AppColors.red,
            ),
          ),
        ],
      ),
    );
  }
}