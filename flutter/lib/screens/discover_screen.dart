import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/discover/discover_filtered_view.dart';
import '../features/discover/discover_models.dart';
import '../features/home/home_data.dart';
import '../features/home/home_provider.dart';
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
                  const _DiscoverHero(),
                  const _TrendingEpisodes(),
                  const _TrendingCreators(),
                  const _Categories(),
                  const _FeaturedCollections(),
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
    final user = ref.watch(homeUserProvider).value;
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final trendChips = ref.watch(_trendingHashtagsProvider).value ?? const [];
    final labels = trendChips.map((h) => '#${h.tag}').toList();
    final avatar = user?.avatarUrl.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Discover',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: () => context.push(AppRoutes.notifications),
                    icon: const Icon(Icons.notifications_none_rounded),
                  ),
                  if (unread > 0)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: CircleAvatar(
                        radius: 7,
                        backgroundColor: AppColors.red,
                        child: Text(
                          unread > 9 ? '9+' : '$unread',
                          style: const TextStyle(fontSize: 8, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
              GestureDetector(
                onTap: () => context.push(AppRoutes.profile),
                child: CircleAvatar(
                  radius: 19,
                  backgroundColor: AppColors.surfaceSubtle,
                  backgroundImage: avatar.isEmpty
                      ? null
                      : NetworkImage(avatarUrl(avatar, width: 100)),
                  child: avatar.isEmpty
                      ? const Icon(Icons.person_outline_rounded, size: 19)
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: onSearch,
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.zinc800),
              ),
              child: Row(
                children: [
                  SizedBox(width: 16),
                  Icon(Icons.search, size: 18, color: AppColors.evergreen),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Search podcasts, creators...',
                      style: TextStyle(fontSize: 14, color: AppColors.textTertiary),
                    ),
                  ),
                  SizedBox(width: 16),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (labels.isNotEmpty)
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
                    color: AppColors.textTertiary,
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

class _DiscoverHero extends ConsumerWidget {
  const _DiscoverHero();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(homeHeroProvider).value ?? const <HeroItem>[];
    if (items.isEmpty) return const SizedBox.shrink();
    final item = items.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      child: GestureDetector(
        onTap: () => context.push(AppRoutes.podcast.replaceFirst(':id', '${item.id}')),
        child: AspectRatio(
          aspectRatio: 1.75,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  artworkUrl(item.cover, width: 800),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: AppColors.surfaceSubtle,
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xDD101413)],
                    ),
                  ),
                ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 16,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.badge.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.ecoLight)),
                            const SizedBox(height: 5),
                            Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                            const SizedBox(height: 3),
                            Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white70)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.eco,
                        child: Icon(Icons.play_arrow_rounded, color: Colors.white),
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
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
          ),
        ),
      ),
      ),
    );
  }
}

class _Categories extends ConsumerWidget {
  const _Categories();


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(_categoriesProvider).value ?? const [];
    final cards = [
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
          if (cards.isEmpty)
            Text(
              'No categories available yet.',
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
            )
          else
            SizedBox(
              height: 88,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: cards.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, index) => SizedBox(width: 142, child: cards[index]),
              ),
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
      child: SizedBox(
        height: 84,
        child: GlassPanel(
          radius: 12,
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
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
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, color: AppColors.textTertiary),
                    ),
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
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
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
                    ? 'Curated by EcoCast'
                    : '${c.podcasts.length} Episodes • Curated by EcoCast';
                return Container(
                  width: 240,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: AppColors.surface,
                    image: imageUrl.isEmpty
                        ? null
                        : DecorationImage(
                            image: NetworkImage(imageUrl),
                            fit: BoxFit.cover,
                            onError: (_, _) {},
                          ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            height: 110,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  const Color(0x33000000),
                                  AppColors.surface,
                                ],
                                stops: const [0.0, 0.4, 1.0],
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
                                  color: AppColors.textSecondary,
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
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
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
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.cardBorder),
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
                                  color: AppColors.evergreen.withValues(alpha: 0.3),
                                  width: 2,
                                ),
                              ),
                              child: ClipOval(
                                child: Image.network(
                                  avatarUrl(c.avatar, width: 150),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      ColoredBox(color: AppColors.surfaceSubtle),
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
                                    color: AppColors.evergreen,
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
                            color: AppColors.textTertiary,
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
      bg = AppColors.evergreen;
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
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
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
                              podcast.category.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                color: AppColors.amberDeep,
                              )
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
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.more_vert,
                        size: 18,
                        color: AppColors.textTertiary,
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
