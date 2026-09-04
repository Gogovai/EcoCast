import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/discover/discover_filtered_view.dart';
import '../features/discover/discover_models.dart';
import '../features/home/home_data.dart';
import '../features/podcast/podcast_data.dart';
import '../repositories/follow_repository.dart';
import '../repositories/podcast_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

final _popularCreatorsProvider = FutureProvider<List<Creator>>((ref) {
  return ref.watch(podcastRepositoryProvider).getPopularCreators();
});

final _trendingPodcastsProvider = FutureProvider<List<Podcast>>((ref) {
  return ref.watch(podcastRepositoryProvider).getTrendingPodcasts(limit: 6);
});

final _episodesForPodcastProvider =
    FutureProvider.family<List<Episode>, int>((ref, id) {
      return ref.watch(podcastRepositoryProvider).getEpisodes(id);
    });

final _collectionsProvider = FutureProvider<List<FeaturedCollection>>((ref) {
  return ref.watch(podcastRepositoryProvider).getFeaturedCollections();
});

/// Backend-driven browse categories (Sprint 3) — replaces the previously
/// hard-coded “Technology / Business / …” grid.
final _categoriesProvider = FutureProvider<List<DiscoverCategory>>((ref) {
  return ref.watch(podcastRepositoryProvider).getDiscoverCategories();
});

/// Backend-driven trending hashtags (Sprint 3) — replaces the previously
/// hard-coded “#AI Ethics / #MarketMeltdown / …” chips.
final _trendingHashtagsProvider = FutureProvider<List<DiscoverHashtag>>((ref) {
  return ref.watch(podcastRepositoryProvider).getTrendingHashtags(limit: 8);
});

class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key, this.initialFilter});

  /// When set (Home “See All” buttons), the screen opens directly on a
  /// focused listing for that filter instead of the full browse grid.
  /// Supported keys: `trending`, `creators`.
  final String? initialFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (initialFilter != null) {
      return DiscoverFilteredView(filter: initialFilter!);
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          child: Column(
            children: [
            _DiscoverHeader(
              onSearch: () => context.push(AppRoutes.search),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 132),
                children: [
                  const _Categories(),
                  const _FeaturedCollections(),
                  const _TrendingCreators(),
                  const _TrendingEpisodes(),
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

class _DiscoverHeader extends ConsumerWidget {
  const _DiscoverHeader({this.onSearch});

  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trendChips = ref.watch(_trendingHashtagsProvider).value ?? const [];
    final fallback = ['#AI Ethics', '#MarketMeltdown', '#HealthTech'];
    final labels = trendChips.isEmpty
        ? fallback
        : trendChips.map((h) => '#${h.tag}').toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Discover',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: onSearch,
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.zinc900.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.zinc800),
              ),
              child: Row(
                children: [
                  SizedBox(width: 16),
                  Icon(Icons.search, size: 18, color: AppColors.purple),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Search podcasts, creators...',
                      style: TextStyle(fontSize: 14, color: AppColors.zinc500),
                    ),
                  ),
                  Icon(Icons.mic_none, size: 18, color: AppColors.zinc500),
                  SizedBox(width: 16),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Trending:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                    color: AppColors.zinc500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 32,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final label in labels) ...[_TrendChip(label: label), const SizedBox(width: 8)],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrendChip extends StatelessWidget {
  const _TrendChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
      onTap: () => context.push(
        AppRoutes.search,
        extra: label.replaceFirst('#', ''),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.glassBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppColors.zinc300,
          ),
        ),
      ),
      ),
    );
  }
}

class _Categories extends ConsumerWidget {
  const _Categories();

  /// Fallback grid when the backend has no categories yet (e.g. demo mode).
  static const _categories = [
    (Icons.memory, AppColors.purpleLight, AppColors.purple, 'Technology', '1.2k shows'),
    (Icons.business_center_outlined, AppColors.blue, AppColors.blue, 'Business', '842 shows'),
    (Icons.sentiment_satisfied_alt, AppColors.orange, AppColors.orange, 'Comedy', '2.1k shows'),
    (Icons.monitor_heart_outlined, AppColors.green, AppColors.green, 'Health', '630 shows'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(_categoriesProvider).value ?? const [];
    final cards = backend.isEmpty
        ? [
            for (final c in _categories)
              _CategoryCard(
                icon: c.$1,
                iconColor: c.$2,
                hoverColor: c.$3,
                title: c.$4,
                subtitle: c.$5,
                onTap: () => context.push(
                  AppRoutes.search,
                  extra: c.$4,
                ),
              ),
          ]
        : [
            for (final c in backend)
              _CategoryCard(
                icon: _categoryIcon(c.icon),
                iconColor: c.color,
                hoverColor: c.color,
                title: c.name,
                subtitle: c.podcastCount > 0
                    ? '${_countLabel(c.podcastCount)} shows'
                    : c.description,
                onTap: () => context.push(
                  AppRoutes.search,
                  extra: c.name,
                ),
              ),
          ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: SectionHeader(title: 'Categories'),
          ),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisExtent: 124,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
            ),
            children: cards,
          ),
        ],
      ),
    );
  }

  static IconData _categoryIcon(String name) => switch (name) {
        'memory_rounded' => Icons.memory,
        'business_center_rounded' => Icons.business_center_outlined,
        'sentiment_satisfied_alt_rounded' => Icons.sentiment_satisfied_alt,
        'monitor_heart_rounded' => Icons.monitor_heart_outlined,
        'headphones_rounded' => Icons.headphones_rounded,
        'auto_stories_rounded' => Icons.auto_stories_rounded,
        'sports_esports_rounded' => Icons.sports_esports_rounded,
        'palette_rounded' => Icons.palette_rounded,
        _ => Icons.tag_rounded,
      };

  static String _countLabel(int count) {
    if (count >= 1000) {
      final k = (count / 1000).toStringAsFixed(1);
      return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k}k';
    }
    return '$count';
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.icon,
    required this.iconColor,
    required this.hoverColor,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color hoverColor;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassPanel(
      radius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const Spacer(),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 10, color: AppColors.zinc500),
          ),
        ],
      ),
      ),
    );
  }
}

class _FeaturedCollections extends ConsumerWidget {
  const _FeaturedCollections();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collections =
        ref.watch(_collectionsProvider).value ?? const <FeaturedCollection>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: SectionHeader(title: 'Featured Collections', actionLabel: 'Explore all'),
        ),
        if (collections.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Curated collections are on the way.',
              style: TextStyle(fontSize: 12, color: AppColors.zinc500),
            ),
          )
        else
          SizedBox(
            height: 180,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: collections.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (context, index) {
                final c = collections[index];
                final cover = (c.coverUrl ??
                        (c.podcasts.isNotEmpty ? c.podcasts.first.cover : ''))
                    .trim();
                final imageUrl =
                    cover.isEmpty ? '' : artworkUrl(cover, width: 480);
                final count = c.podcasts.isEmpty
                    ? 'Curated by EchoCast'
                    : '${c.podcasts.length} Episodes • Curated by EchoCast';
                return Container(
                  width: 240,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.glassBorder),
                    color: AppColors.zinc900,
                    image: imageUrl.isEmpty
                        ? null
                        : DecorationImage(
                            image: NetworkImage(imageUrl),
                            fit: BoxFit.cover,
                            onError: (_, _) {},
                          ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            height: 110,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Color(0x33000000),
                                  Colors.black,
                                ],
                                stops: [0.0, 0.4, 1.0],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 20,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.title,
                                maxLines: 2,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                count,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppColors.zinc300,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 40),
      ],
    );
  }
}

class _TrendingCreators extends ConsumerWidget {
  const _TrendingCreators();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final creators = ref.watch(_popularCreatorsProvider).value ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: SectionHeader(title: 'Trending Creators'),
        ),
        if (creators.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'No creators yet.',
              style: TextStyle(fontSize: 12, color: AppColors.zinc500),
            ),
          )
        else
          SizedBox(
            height: 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: creators.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final c = creators[index];
                final username = c.handle.replaceFirst('@', '');
                return GestureDetector(
                  onTap: () => context.push(
                    AppRoutes.publicProfile.replaceFirst(
                      ':username',
                      username,
                    ),
                  ),
                  child: Container(
                    width: 144,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.glassBg,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.purple.withValues(alpha: 0.3),
                                  width: 2,
                                ),
                              ),
                              child: ClipOval(
                                child: Image.network(
                                  avatarUrl(c.avatar, width: 150),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      ColoredBox(color: AppColors.zinc900),
                                ),
                              ),
                            ),
                            if (c.verified)
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: AppColors.purple,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppColors.background,
                                      width: 2,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.check,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.followers.isEmpty
                              ? c.category
                              : '${c.followers} followers',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.zinc500,
                          ),
                        ),
                        const Spacer(),
                        _FollowButton(creatorId: c.id, verified: c.verified),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 40),
      ],
    );
  }
}

/// Per-creator Follow button — follows only the tapped creator. The card's
/// outer tap still opens the creator's profile; this button's own gesture wins
/// for taps on the button itself.
class _FollowButton extends ConsumerStatefulWidget {
  const _FollowButton({required this.creatorId, required this.verified});

  final int creatorId;

  /// White for verified creators, zinc otherwise.
  final bool verified;

  @override
  ConsumerState<_FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends ConsumerState<_FollowButton> {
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
      // Revert on failure so the UI never lies about follow state.
      if (mounted) setState(() => _following = !next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final following = _following ?? false;
    final Color bg;
    final Color fg;
    if (following) {
      bg = AppColors.purpleDark;
      fg = Colors.white;
    } else if (widget.verified) {
      bg = AppColors.surface;
      fg = AppColors.textPrimary;
    } else {
      bg = AppColors.zinc800;
      fg = AppColors.textPrimary;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _following == null ? null : _toggle,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          following ? 'Following' : 'Follow',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ),
    );
  }
}

class _TrendingEpisodes extends ConsumerWidget {
  const _TrendingEpisodes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final podcasts =
        ref.watch(_trendingPodcastsProvider).value ?? const <Podcast>[];
    // First episode of each trending podcast (most-recent-first catalog).
    final rows = <(Podcast, Episode)>[];
    for (final podcast in podcasts) {
      final episodes =
          ref.watch(_episodesForPodcastProvider(podcast.id)).value;
      if (episodes == null || episodes.isEmpty) continue;
      rows.add((podcast, episodes.first));
      if (rows.length >= 4) break;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: SectionHeader(title: 'Trending Episodes'),
          ),
          if (rows.isEmpty)
            Text(
              'No trending episodes yet.',
              style: TextStyle(fontSize: 12, color: AppColors.zinc500),
            )
          else
            for (final (podcast, episode) in rows) ...[
              GestureDetector(
                onTap: () async =>
                    playEpisode(context, ref, podcast, episode),
                child: GlassPanel(
                  radius: 16,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Stack(
                        children: [
                          ArtworkImage(
                            url: artworkUrl(podcast.cover, width: 150),
                            width: 56,
                            height: 56,
                            radius: 12,
                          ),
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: Colors.black.withValues(alpha: 0.4),
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              podcast.title.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                color: AppColors.purpleLight,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              episode.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${podcast.creator} • ${episode.duration}',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppColors.zinc500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.more_vert,
                        size: 18,
                        color: AppColors.zinc500,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}
