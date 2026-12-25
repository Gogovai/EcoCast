import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/widgets/skeleton.dart';
import '../features/home/home_data.dart';
import '../features/home/home_provider.dart';

/// Podbean-style Feed screen — social feed with podcast posts from followed
/// creators, episode releases, and suggested accounts.
class FeedScreen extends ConsumerWidget {
  const FeedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trendingAsync = ref.watch(trendingProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // Header
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 20, 16, 4),
                child: Text(
                  'FEED',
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

            // Accounts For You (suggested creators)
            SliverToBoxAdapter(
              child: _AccountsForYouSection(trendingAsync: trendingAsync),
            ),

            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
                child: Text(
                  'RECENT POSTS',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textTertiary,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),

            // Feed posts
            trendingAsync.when(
              loading: () => const SliverFillRemaining(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBlock(width: 160, height: 18),
                      SizedBox(height: 16),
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
                  child: Text('Failed to load feed', style: TextStyle(color: AppColors.textSecondary, fontFamily: AppTypography.fontFamily)),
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
                          const Icon(Icons.dynamic_feed_outlined, color: AppColors.textTertiary, size: 64),
                          const SizedBox(height: 16),
                          Text('Your feed is empty', style: TextStyle(color: AppColors.textSecondary, fontFamily: AppTypography.fontFamily, fontSize: 16)),
                          const SizedBox(height: 8),
                          Text('Follow podcasts to see their updates here', style: TextStyle(color: AppColors.textTertiary, fontFamily: AppTypography.fontFamily, fontSize: 13)),
                        ],
                      ),
                    ),
                  );
                }
                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final podcast = podcasts[index % podcasts.length];
                      return _FeedPostCard(podcast: podcast);
                    },
                    childCount: podcasts.length * 2,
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

class _AccountsForYouSection extends StatelessWidget {
  const _AccountsForYouSection({required this.trendingAsync});
  final AsyncValue<TrendingState> trendingAsync;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      child: trendingAsync.when(
        loading: () => const Center(child: SkeletonBusy()),
        error: (_, _) => const SizedBox.shrink(),
        data: (trendingState) {
          final podcasts = trendingState.items;
          if (podcasts.isEmpty) return const SizedBox.shrink();
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: podcasts.length.clamp(0, 8),
            itemBuilder: (context, index) {
              final podcast = podcasts[index];
              return _CreatorCard(
                podcast: podcast,
                onTap: () => context.push('/podcast/${podcast.id}'),
              );
            },
          );
        },
      ),
    );
  }
}

class _CreatorCard extends StatelessWidget {
  const _CreatorCard({required this.podcast, required this.onTap});
  final Podcast podcast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 110,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(
                width: 48,
                height: 48,
                child: podcast.cover.isNotEmpty
                    ? Image.network(podcast.cover, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: AppColors.surfaceSubtle, child: const Icon(Icons.person, color: AppColors.textTertiary)))
                    : Container(color: AppColors.surfaceSubtle, child: const Icon(Icons.person, color: AppColors.textTertiary)),
              ),
            ),
            const SizedBox(height: 8),
            LiveIdentity(podcast.creatorId, Text(
              podcast.creator,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            )),
            const SizedBox(height: 4),
            Text(
              podcast.plays,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 10,
                color: AppColors.textTertiary,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.amber,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'FOLLOW',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Colors.black,
                  letterSpacing: 0.5,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedPostCard extends StatelessWidget {
  const _FeedPostCard({required this.podcast});
  final Podcast podcast;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: podcast.cover.isNotEmpty
                      ? Image.network(podcast.cover, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: AppColors.surfaceSubtle, child: const Icon(Icons.person, size: 18, color: AppColors.textTertiary)))
                      : Container(color: AppColors.surfaceSubtle, child: const Icon(Icons.person, size: 18, color: AppColors.textTertiary)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LiveIdentity(podcast.creatorId, Text(
                      podcast.creator,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    )),
                    const Text(
                      'New episode',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 11,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.more_vert, color: AppColors.textTertiary, size: 20),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            podcast.title,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (podcast.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              podcast.description,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 10),
          if (podcast.cover.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: double.infinity,
                height: 160,
                child: Image.network(podcast.cover, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: AppColors.surfaceSubtle, child: const Center(child: Icon(Icons.podcasts, color: AppColors.textTertiary, size: 40)))),
              ),
            ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Icon(Icons.favorite_border, size: 20, color: AppColors.textTertiary),
              SizedBox(width: 16),
              Icon(Icons.chat_bubble_outline, size: 20, color: AppColors.textTertiary),
              SizedBox(width: 16),
              Icon(Icons.share_outlined, size: 20, color: AppColors.textTertiary),
            ],
          ),
        ],
      ),
    );
  }
}
