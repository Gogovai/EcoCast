import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/cover.dart';
import '../home_data.dart';

/// Artwork-led show tile based on the FortifyCast reference: square poster,
/// rounded corners, a compact Trending chip on the artwork, then a bold
/// two-line title and muted creator line. Artwork is still Hero-tagged so
/// existing uploaded podcasts animate into their detail page.
class PodcastCard extends StatelessWidget {
  const PodcastCard({
    super.key,
    required this.podcast,
    required this.onTap,
    this.onPlay,
    this.isTrending = true,
  });

  final Podcast podcast;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final bool isTrending;

  static const double _width = 274;
  static const double _radius = 18;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _width,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _width,
              height: _width,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(_radius),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Hero(
                      tag: 'podcast-cover-${podcast.id}',
                      child: Cover(
                        photoId: podcast.cover,
                        size: _width,
                        radius: _radius,
                      ),
                    ),
                    if (isTrending)
                      Positioned(
                        top: 12,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xD92B2D35),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.local_fire_department_rounded, size: 16, color: Color(0xFFFFA34D)),
                              SizedBox(width: 4),
                              Text(
                                'Trending',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (podcast.isLive)
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE73342),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'LIVE',
                            style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onPlay ?? onTap,
                          child: const SizedBox(
                            width: 38,
                            height: 38,
                            child: Icon(Icons.play_arrow_rounded, size: 25, color: AppColors.accent),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sPlus),
            Text(
              podcast.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 20,
                fontWeight: FontWeight.w750,
                height: 1.25,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              podcast.creator,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Color(0xFF9298AA),
              ),
            ),
            if (podcast.duration.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                podcast.duration,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Color(0xFF777D8E)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
