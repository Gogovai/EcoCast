import 'package:flutter/material.dart';

import '../../../core/icons/icon_sizes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/cover.dart';
import '../../../core/widgets/live_badge.dart';
import '../home_data.dart';

/// Editorial discovery card used for every podcast, including records loaded
/// from Supabase. The artwork, category label and metadata share one bordered
/// card so uploaded content follows the same layout as curated content.
class PodcastCard extends StatelessWidget {
  const PodcastCard({
    super.key,
    required this.podcast,
    required this.onTap,
    this.onPlay,
    this.width = 150,
  });

  final Podcast podcast;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final double width;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);

    return SizedBox(
      width: width,
      child: Material(
        color: AppColors.surface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: AppColors.coral.withValues(alpha: 0.24),
                width: 1,
              ),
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
                      Hero(
                        tag: 'podcast-cover-${podcast.id}',
                        child: Cover(
                          photoId: podcast.cover,
                          size: width,
                          radius: 0,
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
                        const Positioned(
                          top: 8,
                          left: 8,
                          child: LiveBadge(),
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
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Semantics(
                          label: 'Play ${podcast.title}',
                          button: true,
                          child: GestureDetector(
                            onTap: onPlay ?? onTap,
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: AppColors.accent,
                                size: AppIconSizes.playInline,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        podcast.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.cardTitle,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        podcast.creator,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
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
