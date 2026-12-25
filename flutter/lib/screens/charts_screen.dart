import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/widgets/skeleton.dart';
import '../features/home/home_data.dart';
import '../features/home/home_provider.dart';

/// Podbean-style Charts screen — trending podcasts ranked by popularity.
class ChartsScreen extends ConsumerWidget {
  const ChartsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trendingAsync = ref.watch(trendingProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
                child: Text(
                  'CHARTS',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    _FilterChip(label: 'All', selected: true, onTap: () {}),
                    const SizedBox(width: 8),
                    _FilterChip(label: 'Podcasts', selected: false, onTap: () {}),
                    const SizedBox(width: 8),
                    _FilterChip(label: 'Episodes', selected: false, onTap: () {}),
                  ],
                ),
              ),
            ),
            trendingAsync.when(
              loading: () => const SliverFillRemaining(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBlock(width: 140, height: 18),
                      SizedBox(height: 16),
                      SkeletonListRow(),
                      SkeletonListRow(),
                      SkeletonListRow(),
                      SkeletonListRow(),
                      SkeletonListRow(),
                      SkeletonListRow(),
                    ],
                  ),
                ),
              ),
              error: (e, _) => SliverFillRemaining(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.textTertiary, size: 48),
                      const SizedBox(height: 12),
                      Text('Failed to load charts', style: TextStyle(color: AppColors.textSecondary, fontFamily: AppTypography.fontFamily)),
                    ],
                  ),
                ),
              ),
              data: (trendingState) {
                final podcasts = trendingState.items;
                if (podcasts.isEmpty) {
                  return SliverFillRemaining(
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.leaderboard_outlined, color: AppColors.textTertiary, size: 64),
                          const SizedBox(height: 16),
                          Text('No charts yet', style: TextStyle(color: AppColors.textSecondary, fontFamily: AppTypography.fontFamily, fontSize: 16)),
                          const SizedBox(height: 8),
                          Text('Charts will appear once podcasts gain popularity', style: TextStyle(color: AppColors.textTertiary, fontFamily: AppTypography.fontFamily, fontSize: 13)),
                        ],
                      ),
                    ),
                  );
                }
                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final podcast = podcasts[index];
                      return _ChartTile(
                        rank: index + 1,
                        podcast: podcast,
                        onTap: () => context.push('/podcast/${podcast.id}'),
                      );
                    },
                    childCount: podcasts.length,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.amber : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.black : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ChartTile extends StatelessWidget {
  const _ChartTile({required this.rank, required this.podcast, required this.onTap});
  final int rank;
  final Podcast podcast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text(
                '$rank',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: rank <= 3 ? AppColors.amber : AppColors.textTertiary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(width: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 52,
                height: 52,
                child: podcast.cover.isNotEmpty
                    ? Image.network(podcast.cover, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: AppColors.surface, child: const Icon(Icons.podcasts, color: AppColors.textTertiary)))
                    : Container(color: AppColors.surface, child: const Icon(Icons.podcasts, color: AppColors.textTertiary)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    podcast.title,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  LiveIdentity(podcast.creatorId, Text(
                    podcast.creator,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )),
                ],
              ),
            ),
            Text(
              podcast.plays,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
