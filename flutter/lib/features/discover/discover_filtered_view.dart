import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../data/ecocast.dart';
import '../../features/home/home_data.dart';
import '../../repositories/follow_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../../responsive/responsive.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

final _filteredTrendingProvider = FutureProvider<List<Podcast>>((ref) {
  return ref.watch(podcastRepositoryProvider).getTrendingPodcasts(limit: 30);
});

final _filteredCreatorsProvider = FutureProvider<List<Creator>>((ref) {
  return ref.watch(podcastRepositoryProvider).getPopularCreators();
});

/// Focused listing opened by the Home “See All” buttons: a back header plus
/// the full set of items for the requested filter (real backend data).
/// Supported keys: `trending`, `creators`.
class DiscoverFilteredView extends ConsumerWidget {
  const DiscoverFilteredView({super.key, required this.filter});

  final String filter;

  String get _title => switch (filter) {
        'trending' => 'Trending Podcasts',
        'creators' => 'Popular Creators',
        _ => 'Discover',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCreators = filter == 'creators';
    final trending =
        ref.watch(_filteredTrendingProvider).value ?? const <Podcast>[];
    final creators =
        ref.watch(_filteredCreatorsProvider).value ?? const <Creator>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          child: Column(
            children: [
              _FilteredHeader(
                title: _title,
                onSearch: () => context.push(AppRoutes.search),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 132),
                  children: [
                    if (isCreators)
                      for (final c in creators) ...[
                        _CreatorListCard(creator: c),
                        const SizedBox(height: 12),
                      ]
                    else if (trending.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Text(
                          'No trending podcasts yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.zinc500,
                          ),
                        ),
                      )
                    else
                      for (final p in trending) ...[
                        _PodcastListCard(
                          podcast: p,
                          onTap: () => context.push(
                            AppRoutes.podcast.replaceFirst(
                              ':id',
                              '${p.id}',
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilteredHeader extends StatelessWidget {
  const _FilteredHeader({required this.title, required this.onSearch});

  final String title;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Row(
        children: [
          GlassIconButton(
            icon: Icons.chevron_left,
            iconSize: 20,
            color: AppColors.zinc300,
            onTap: () => context.canPop()
                ? context.pop()
                : context.go(AppRoutes.home),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          GlassIconButton(
            icon: Icons.search,
            onTap: onSearch,
          ),
        ],
      ),
    );
  }
}

class _PodcastListCard extends StatelessWidget {
  const _PodcastListCard({required this.podcast, required this.onTap});

  final Podcast podcast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassPanel(
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ArtworkImage(
              url: artworkUrl(podcast.cover, width: 100),
              width: 56,
              height: 56,
              radius: 12,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    podcast.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    podcast.category,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.zinc500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${podcast.creator} • ${podcast.plays} plays',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.zinc500,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.zinc500,
            ),
          ],
        ),
      ),
    );
  }
}

class _CreatorListCard extends ConsumerWidget {
  const _CreatorListCard({required this.creator});

  final Creator creator;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final username = creator.handle.replaceFirst('@', '');
    return GestureDetector(
      onTap: () => context.push(
        AppRoutes.publicProfile.replaceFirst(':username', username),
      ),
      child: GlassPanel(
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipOval(
              child: Image.network(
                avatarUrl(creator.avatar, width: 150),
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => SizedBox(
                  width: 52,
                  height: 52,
                  child: ColoredBox(color: AppColors.zinc900),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          creator.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (creator.verified) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 14,
                          color: AppColors.purple,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    creator.followers.isEmpty
                        ? creator.category
                        : '${creator.followers} followers',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.zinc500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            CreatorFollowButton(creatorId: creator.id, verified: creator.verified),
          ],
        ),
      ),
    );
  }
}

/// Per-creator Follow button — follows only the tapped creator. The card's
/// outer tap still opens the creator's profile; this button's own gesture
/// wins for taps on the button itself.
class CreatorFollowButton extends ConsumerStatefulWidget {
  const CreatorFollowButton({
    super.key,
    required this.creatorId,
    required this.verified,
  });

  final int creatorId;
  final bool verified;

  @override
  ConsumerState<CreatorFollowButton> createState() =>
      _CreatorFollowButtonState();
}

class _CreatorFollowButtonState extends ConsumerState<CreatorFollowButton> {
  bool? _following;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(followRepositoryProvider);
    final value = await repo.isFollowing(widget.creatorId);
    if (mounted) setState(() => _following = value);
  }

  Future<void> _toggle() async {
    final repo = ref.read(followRepositoryProvider);
    final next = _following != true;
    setState(() => _following = next);
    try {
      if (next) {
        await repo.follow(widget.creatorId);
      } else {
        await repo.unfollow(widget.creatorId);
      }
    } catch (_) {
      if (mounted) setState(() => _following = !next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final following = _following ?? false;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _following == null ? null : _toggle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: following ? AppColors.purpleDark : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          following ? 'Following' : 'Follow',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: following ? Colors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
