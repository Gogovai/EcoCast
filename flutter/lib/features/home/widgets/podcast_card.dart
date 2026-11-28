import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/cover.dart';
import '../home_data.dart';

/// FortifyCast reference-style show card: square artwork, rounded outer frame,
/// compact artwork badges, and a separate dark metadata panel. The card is
/// shared by the home/trending shelves so existing uploaded podcasts use the
/// same presentation as newly published shows.
class PodcastCard extends StatelessWidget {
  const PodcastCard({
    super.key,
    required this.podcast,
    required this.onTap,
    this.onPlay,
    this.isTrending = true,
    this.rank,
  });

  final Podcast podcast;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final bool isTrending;
  final int? rank;

  static const double _width = 274;
  static const double _artworkHeight = 274;
  static const double _metadataHeight = 96;
  static const double _radius = 20;
  static const Color _cardBackground = Color(0xFF191B24);
  static const Color _cardBorder = Color(0xFF49303B);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _width,
      child: Semantics(
        button: true,
        label: '${podcast.title}, by ${podcast.creator}',
        child: Material(
          color: _cardBackground,
          borderRadius: BorderRadius.circular(_radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_radius),
                border: Border.all(color: _cardBorder, width: 1.4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: _width,
                    height: _artworkHeight,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(_radius - 1),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Hero(
                            tag: 'podcast-cover-${podcast.id}',
                            child: Cover(
                              photoId: podcast.cover,
                              size: _artworkHeight,
                              radius: _radius - 1,
                            ),
                          ),
                          if (isTrending)
                            Positioned(
                              top: 12,
                              right: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xD92B2D35),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.local_fire_department_rounded,
                                      size: 16,
                                      color: Color(0xFFFFA34D),
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Trending',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (rank != null)
                            Positioned(
                              left: 14,
                              bottom: 8,
                              child: Text(
                                '$rank',
                                style: const TextStyle(
                                  fontSize: 58,
                                  height: 1,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -2,
                                  color: Color(0xFFFFA34D),
                                  shadows: [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 8,
                                      offset: Offset(0, 2),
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE73342),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Text(
                                  'LIVE',
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: .8,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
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
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    size: 25,
                                    color: AppColors.accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    height: _metadataHeight,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          Text(
                            podcast.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                              color: Color(0xFFF3F3F7),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            podcast.creator,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF9298AA),
                            ),
                          ),
                          if (podcast.duration.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              podcast.duration,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF777D8E),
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
      ),
    );
  }
}
