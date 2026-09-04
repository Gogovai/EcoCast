import 'package:flutter/material.dart';

import '../../../core/icons/icon_sizes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_gradients.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/cover.dart';
import '../../../core/widgets/live_badge.dart';
import '../home_data.dart';

/// Mirrors the React `PodcastCard` (`src/App.tsx`): a 150px vertical card with
/// a 150×150 cover, bottom scrim + play button, optional LIVE badge, then
/// title / creator / duration text.
class PodcastCard extends StatelessWidget {
  const PodcastCard({
    super.key,
    required this.podcast,
    required this.onTap,
    this.onPlay,
  });

  final Podcast podcast;
  final VoidCallback onTap;

  /// Instant play: starts the latest episode in the mini player without
  /// leaving the current page (Apple Music behavior). Falls back to [onTap]
  /// when null.
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final titleColor = AppColors.textPrimary;
    final mutedColor = AppColors.textSecondary;
    final faintColor = AppColors.textDim;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 150,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Cover + scrim + play ─────────────────────────────
            SizedBox(
              width: 150,
              height: 150,
              child: Stack(
                children: [
                  // Shared hero tag with the Podcast Detail hero, so the cover
                  // artwork flies from the card into the detail screen.
                  Positioned.fill(
                    child: Hero(
                      tag: 'podcast-cover-${podcast.id}',
                      child: Cover(
                        photoId: podcast.cover,
                        size: 150,
                        radius: AppRadius.l,
                      ),
                    ),
                  ),
                  // React: bottom 55% scrim `to-top rgba(0,0,0,0.75)`.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 150 * 0.55,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppGradients.cardScrim,
                      ),
                    ),
                  ),
                  if (podcast.isLive)
                    const Positioned(top: 8, left: 8, child: LiveBadge()),
                  // React: 30px white play circle, eco icon. Tapping it plays
                  // instantly (mini player) — the card tap still opens detail.
                  Positioned(
                    right: AppSpacing.s,
                    bottom: AppSpacing.s,
                    child: GestureDetector(
                      onTap: onPlay ?? onTap,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.playCircleWhite,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: AppColors.accent,
                          size: AppIconSizes.playInline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.sPlus),

            // ── Text ─────────────────────────────────────────────
            Text(
              podcast.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w700,
                height: 1.3,
                color: titleColor,
              ),
            ),
            Text(
              podcast.creator,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w500,
                color: mutedColor,
              ),
            ),
            Text(
              podcast.duration,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: faintColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
