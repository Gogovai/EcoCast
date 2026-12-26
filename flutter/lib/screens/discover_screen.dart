import 'package:flutter/gestures.dart' show PointerDeviceKind;
import '../widgets/brand_logo.dart';
import 'package:ecocast/features/live/widgets/live_identity.dart';

import '../repositories/follow_repository.dart';
import '../repositories/authentication_repository.dart';
import '../core/config/supabase_config.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_radius.dart';
import '../core/theme/app_typography.dart';
import '../core/widgets/ecocast_icon.dart';
import '../core/widgets/app_network_image.dart';
import '../data/ecocast.dart';
import '../features/discover/discover_models.dart';
import '../features/discover/category_photography.dart';
import '../features/discover/discovery_cards.dart';
import '../features/home/home_data.dart';
import '../features/home/home_models.dart';
import '../features/home/home_provider.dart';
import '../features/live/live_data.dart';
import '../features/live/live_room_screen.dart' show LiveRoomRouteArgs;
import '../features/player/player_provider.dart';
import '../repositories/podcast_repository.dart';
import '../responsive/responsive.dart';
import 'main_shell.dart';

/// Computes a consistent card width for a left-aligned responsive grid.
double _discoveryCardWidth(double maxWidth) =>
    DiscoveryGridMetrics.cardWidthFor(maxWidth);

final _discoverCategoriesProvider = FutureProvider<List<DiscoverCategory>>(
  (ref) async =>
      (await ref.watch(podcastRepositoryProvider).getDiscoverCategories())
          .where((category) => category.podcastCount > 0)
          .toList(),
);

/// Discover is the single primary content surface. Personalized listening,
/// trending content, live rooms, creators and categories are organized here;
/// the former Home dashboard is no longer a separate destination.
class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key, this.initialFilter});
  final String? initialFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hero = ref.watch(homeHeroProvider).value ?? const <HeroItem>[];
    final trending =
        ref.watch(trendingProvider).value?.items ?? const <Podcast>[];
    final recommended =
        ref.watch(recommendationsProvider).value ?? const <Podcast>[];
    final continueItems =
        ref.watch(continueListeningProvider).value ?? const <ContinueEntry>[];
    final recent =
        ref.watch(recentlyPlayedProvider).value ?? const <ContinueEntry>[];
    final newEpisodes = ref.watch(newEpisodesProvider);
    final live = ref.watch(liveNowProvider).value ?? const <HomeLiveRoom>[];
    final creatorsAsync = ref.watch(popularCreatorsProvider);
    final creators = creatorsAsync.value ?? const <Creator>[];
    final categories =
        ref.watch(_discoverCategoriesProvider).value ??
        const <DiscoverCategory>[];
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final user = ref.watch(homeUserProvider).value;
    final creatorMode = initialFilter == 'creators';
    final trendingMode = initialFilter == 'trending';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          child: RefreshIndicator(
            onRefresh: () async {
              try {
                ref.invalidate(liveNowProvider);
                await Future.wait([
                  ref.refresh(homeHeroProvider.future),
                  ref.refresh(trendingProvider.future),
                  ref.refresh(recommendationsProvider.future),
                  ref.refresh(continueListeningProvider.future),
                  ref.refresh(recentlyPlayedProvider.future),
                  ref.refresh(newEpisodesProvider.future),
                  ref.refresh(popularCreatorsProvider.future),
                  ref.refresh(_discoverCategoriesProvider.future),
                ]);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Could not refresh all sections. Pull down to retry.',
                      ),
                    ),
                  );
                }
              }
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: _Header(
                      user: user,
                      unread: unread,
                      categories: categories,
                    ),
                  ),
                ),
                if (!creatorMode && hero.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                    sliver: SliverToBoxAdapter(child: _Hero(item: hero.first)),
                  ),
                if (!creatorMode && live.isNotEmpty)
                  SliverToBoxAdapter(child: _LiveRoomsGrid(rooms: live)),
                if (!creatorMode && (recommended.isNotEmpty || (newEpisodes.value?.isNotEmpty ?? false)))
                  SliverToBoxAdapter(
                    child: _PodcastsGrid(
                      title: 'For you',
                      items: recommended,
                      picks: episodePicks(newEpisodes.value ?? const [], recommended, recent),
                      onSeeAll: () =>
                          context.push(AppRoutes.search, extra: 'For you'),
                    ),
                  ),
                if (!creatorMode && continueItems.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _EpisodesGrid(
                      title: 'Continue listening',
                      items: continueItems,
                    ),
                  ),
                if (trendingMode && trending.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _PodcastsGrid(
                      title: 'Trending now',
                      items: trending,
                      onSeeAll: () =>
                          context.push(AppRoutes.search, extra: 'Trending now'),
                    ),
                  ),
                if (!creatorMode)
                  SliverToBoxAdapter(
                    child: _NewEpisodesGrid(episodes: newEpisodes),
                  ),
                if (!creatorMode && trending.isNotEmpty && !trendingMode)
                  SliverToBoxAdapter(
                    child: _PodcastsGrid(
                      title: 'Trending podcasts',
                      items: trending,
                      onSeeAll: () => context.push(
                        AppRoutes.search,
                        extra: 'Trending podcasts',
                      ),
                    ),
                  ),
                if (creators.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _CreatorsGrid(
                      items: creators,
                      showAll: creatorMode,
                      currentUsername: user?.username,
                      currentDisplayName: user?.displayName,
                    ),
                  ),
                if (!creatorMode && categories.isNotEmpty)
                  SliverToBoxAdapter(child: _CategoriesGrid(items: categories)),
                if (!creatorMode && recent.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _EpisodesGrid(
                      title: 'Recently played',
                      items: recent,
                    ),
                  ),
                if (creatorMode
                    ? (!creatorsAsync.isLoading && creators.isEmpty)
                    : hero.isEmpty &&
                          live.isEmpty &&
                          recommended.isEmpty &&
                          continueItems.isEmpty &&
                          trending.isEmpty &&
                          !(newEpisodes.isLoading ||
                              newEpisodes.hasError ||
                              newEpisodes.asData?.value.isNotEmpty == true) &&
                          creators.isEmpty &&
                          categories.isEmpty &&
                          recent.isEmpty)
                  const SliverFillRemaining(child: DiscoveryEmptyState()),
                const SliverToBoxAdapter(child: SizedBox(height: 128)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({
    required this.user,
    required this.unread,
    required this.categories,
  });
  final HomeUserInfo? user;
  final int unread;
  final List<DiscoverCategory> categories;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = user?.avatarUrl.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  const BrandLogo(size: 34),
                  const SizedBox(width: 10),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'EcoCast',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Discover',
                            style: TextStyle(
                              fontSize: AppTypography.micro,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Community',
              onPressed: () => context.push(AppRoutes.community),
              icon: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 21,
                color: AppColors.textSecondary,
              ),
            ),
            Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: () => context.push(AppRoutes.notifications),
                  icon: EcoCastIcon(
                    EcoCastIconType.notification,
                    size: 21,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (unread > 0)
                  Positioned(
                    right: 3,
                    top: 3,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 15,
                        minHeight: 15,
                      ),
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AppColors.red,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        unread > 9 ? '9+' : '$unread',
                        style: const TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 4),
            Semantics(
              button: true,
              label: 'Open your profile',
              child: Tooltip(
                message: 'Your profile',
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: () => context.push(AppRoutes.profile),
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: Container(
                          width: 42,
                          height: 42,
                          clipBehavior: Clip.antiAlias,
                          decoration: const BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            shape: BoxShape.circle,
                          ),
                          child: avatar.isEmpty
                              ? const EcoCastIcon(
                                  EcoCastIconType.profile,
                                  size: 21,
                                )
                              : AppNetworkImage(
                                  url: avatarUrl(avatar, width: 120),
                                  fit: BoxFit.cover,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => context.push(AppRoutes.search),
            borderRadius: BorderRadius.circular(AppRadius.l),
            child: Ink(
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppRadius.l),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  EcoCastIcon(
                    EcoCastIconType.search,
                    size: 19,
                    color: AppColors.textTertiary,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      'Search podcasts and creators',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppTypography.body,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              const _Chip(
                label: 'All',
                selected: true,
                icon: Icons.public_rounded,
              ),
              const SizedBox(width: 8),
              _Chip(
                label: 'Live',
                icon: Icons.graphic_eq_rounded,
                onTap: () => context.push(AppRoutes.live),
              ),
              for (final category in categories) ...[
                const SizedBox(width: 8),
                _Chip(
                  label: category.name,
                  onTap: () =>
                      context.push(AppRoutes.search, extra: category.name),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    this.selected = false,
    this.onTap,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.evergreen : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(
            color: selected ? Colors.transparent : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.item});
  final HeroItem item;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () =>
        context.push(AppRoutes.podcast.replaceFirst(':id', '${item.id}')),
    child: AspectRatio(
      aspectRatio: 1.72,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              artworkUrl(item.cover, width: 900),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  ColoredBox(color: AppColors.surfaceSubtle),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xE6000000)],
                ),
              ),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 18,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.badge.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ecoLight,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 23,
                            height: 1.1,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        LiveIdentity(
                          item.creatorId,
                          Text(
                            item.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(
                      color: AppColors.amber,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const EcoCastIcon(
                      EcoCastIconType.play,
                      size: 20,
                      color: AppColors.onAccent,
                    ),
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

/// Keep cards at their natural height. Long creator rows build on demand.
class DiscoverShelf extends StatelessWidget {
  const DiscoverShelf({
    super.key,
    required this.children,
    this.spacing = 14,
    this.height,
  });

  final List<Widget> children;
  final double spacing;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    return SizedBox(
      width: double.infinity,
      child: ScrollConfiguration(
        behavior: behavior.copyWith(
          dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
        ),
        child: height != null
            ? DiscoveryRail(height: height!, spacing: spacing, children: children)
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < children.length; i++) ...[
                      if (i > 0) SizedBox(width: spacing),
                      children[i],
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _LiveRoomsGrid extends ConsumerWidget {
  const _LiveRoomsGrid({required this.rooms});

  final List<HomeLiveRoom> rooms;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        DiscoverySectionHeader(
          title: 'Live Now · ${rooms.length}',
          leading: const LiveDot(),
          onSeeAll: () => ref.read(mainShellTabProvider.notifier).switchTo(1),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = DiscoveryGridMetrics.spacing;
            final width = DiscoveryGridMetrics.cardWidthFor(
              constraints.maxWidth,
            );
            return DiscoverShelf(
              spacing: gap,
              children: rooms.map((room) {
                return LiveRoomCard(
                  room: room,
                  width: width,
                  onTap: () => context.push(
                    AppRoutes.liveRoom,
                    extra: LiveRoomRouteArgs(
                      room: LiveRoom(
                        id: room.id,
                        title: room.title,
                        description: room.description,
                        host: Creator(
                          id: 0,
                          name: room.hostName,
                          userId: room.hostId,
                          handle: '@host',
                          avatar: room.hostAvatar,
                          followers: '${room.listeners}',
                          category: room.category,
                          verified: false,
                          podcasts: 0,
                        ),
                        category: room.category,
                        listeners: '${room.listeners}',
                        pinnedMessage: '',
                        coverUrl: room.coverUrl,
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

List<NewEpisodeEntry> episodePicks(List<NewEpisodeEntry> entries,
    List<Podcast> shows, List<ContinueEntry> history) {
  final showIds = shows.map((s) => s.id).where((id) => id > 0).toSet();
  final played = history.map((e) => e.episode.id).toSet();
  final creators = history.map((e) => e.podcast?.creatorId).whereType<String>().where((id) => id.isNotEmpty).toSet();
  int rank(NewEpisodeEntry e) =>
      (played.contains(e.episode.id) ? -4 : 0) +
      (showIds.contains(e.podcast.id) ? 2 : 0) +
      (creators.contains(e.podcast.creatorId) ? 1 : 0);
  final ranked = entries.indexed.toList()..sort((a,b) {
    final order = rank(b.$2).compareTo(rank(a.$2));
    return order == 0 ? a.$1.compareTo(b.$1) : order;
  });
  return ranked.take(6).map((pair) => pair.$2).toList();
}

class _PodcastsGrid extends ConsumerWidget {
  const _PodcastsGrid({
    required this.title,
    required this.items,
    this.onSeeAll,
    this.picks = const [],
  });

  final String title;
  final List<Podcast> items;
  final List<NewEpisodeEntry> picks;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DiscoverySectionHeader(title: title, onSeeAll: onSeeAll),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 14.0;
            final width = _discoveryCardWidth(constraints.maxWidth);
            return DiscoverShelf(
              spacing: gap,
              children: [
                for (int i = 0; i < items.length || i < picks.length; i++) ...[
                  if (i < items.length)
                    PodcastCard(podcast: items[i], width: width,
                      onTap: () => context.push(AppRoutes.podcast.replaceFirst(':id', '${items[i].id}'))),
                  if (i < picks.length)
                    EpisodeCard(episode: picks[i].episode, podcast: picks[i].podcast,
                      width: width,
                      onTap: () => playEpisodeAndOpen(context,ref,picks[i].podcast,picks[i].episode)),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

class _EpisodesGrid extends ConsumerWidget {
  const _EpisodesGrid({
    required this.title,
    required this.items,
  });

  final String title;
  final List<ContinueEntry> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        DiscoverySectionHeader(title: title),
        LayoutBuilder(
          builder: (context, constraints) => DiscoverShelf(
            children: items
                .map(
                  (e) => EpisodeCard(
                    episode: e.episode,
                    podcast: e.podcast,
                    width: _discoveryCardWidth(constraints.maxWidth),
                    progress: e.progress > 0 ? e.progress : null,
                    onTap: e.podcast == null
                        ? null
                        : () => ref
                              .read(playerProvider.notifier)
                              .resumeFrom(e.podcast!, e.episode, e.position),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 22),
      ],
    );
  }
}

class _NewEpisodesGrid extends ConsumerWidget {
  const _NewEpisodesGrid({required this.episodes});

  final AsyncValue<List<NewEpisodeEntry>> episodes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return episodes.when(
      loading: () => const SizedBox.shrink(),
      error: (error, stackTrace) {
        debugPrint('Discover new episodes failed to load: $error');
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
          child: TextButton.icon(
            onPressed: () => ref.invalidate(newEpisodesProvider),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('New episodes could not load. Retry'),
          ),
        );
      },
      data: (entries) {
        if (entries.isEmpty) return const SizedBox.shrink();
        return Column(
          children: [
            const DiscoverySectionHeader(title: 'New episodes'),
            LayoutBuilder(
              builder: (context, constraints) => DiscoverShelf(
                children: entries.map((entry) {
                  final episodeArtwork = entry.episode.artworkUrl;
                  return DiscoveryCard(
                    coverUrl:
                        episodeArtwork != null && episodeArtwork.isNotEmpty
                        ? episodeArtwork
                        : entry.podcast.cover,
                    title: entry.episode.title,
                    description: entry.episode.description,
                    creatorId: entry.podcast.creatorId,
                    subtitle: entry.podcast.creator,
                    metadata: _formatDuration(
                      entry.episode.durationSeconds ?? 0,
                    ),
                    width: _discoveryCardWidth(constraints.maxWidth),
                    onTap: () => playEpisodeAndOpen(
                      context,
                      ref,
                      entry.podcast,
                      entry.episode,
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 22),
          ],
        );
      },
    );
  }

  static String _formatDuration(int seconds) {
    if (seconds <= 0) return '--:--';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0)
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

// Resolve visible follow states in one request, including creators without shows.
final discoverFollowingProvider = FutureProvider.autoDispose<Set<String>>((
  ref,
) async {
  final viewer = ref.watch(currentUserProvider)?.id;
  ref.watch(followRevisionProvider);
  final creators = await ref.watch(popularCreatorsProvider.future);
  return _readFollows(viewer, creators);
});
final _searchFollowing = FutureProvider.autoDispose
    .family<Set<String>, List<Creator>>(
      (ref, list) {ref.watch(followRevisionProvider);return _readFollows(ref.watch(currentUserProvider)?.id, list);},
    );
Future<Set<String>> _readFollows(String? viewer, List<Creator> creators) async {
  final ids = creators
      .map((c) => c.userId)
      .where((id) => id.isNotEmpty)
      .toSet();
  final client = SupabaseConfig.tryResolveClient();
  if (viewer == null || client == null || ids.isEmpty) return {};
  final following = <String>{};
  final keys = ids.toList();
  for (var start = 0; start < keys.length; start += 80) {
    final rows = await client
        .from('user_follows')
        .select('following_id')
        .eq('follower_id', viewer)
        .inFilter('following_id', keys.skip(start).take(80).toList());
    following.addAll(rows.map((r) => r['following_id'] as String));
  }
  return following;
}

class _CreatorsGrid extends ConsumerWidget {
  final bool showAll;
  const _CreatorsGrid({
    required this.showAll,
    required this.items,
    this.currentUsername,
    this.currentDisplayName,
  });

  final List<Creator> items;
  final String? currentUsername;
  final String? currentDisplayName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewer = ref.watch(currentUserProvider)?.id;
    String normalizeHandle(String? value) =>
        (value ?? '').trim().toLowerCase().replaceFirst(RegExp(r'^@'), '');
    final normalizedUsername = normalizeHandle(currentUsername);
    final normalizedDisplayName = (currentDisplayName ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    final filteredItems = items.where((creator) {
      if (viewer != null && creator.userId.isNotEmpty)
        return creator.userId != viewer;
      final creatorHandle = normalizeHandle(creator.handle);
      final creatorName = creator.name.trim().toLowerCase().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
      // Prefer the stable handle. If Google/OAuth profile setup has not yet
      // supplied a username, fall back to the current display name so a
      // creator is not prompted to follow their own account.
      if (normalizedUsername.isNotEmpty && creatorHandle.isNotEmpty) {
        return creatorHandle != normalizedUsername;
      }
      // If the recommendation has no usable handle, fall back to the display
      // name even when the current account already has a username.
      return normalizedDisplayName.isEmpty ||
          creatorName != normalizedDisplayName;
    }).toList();
    if (filteredItems.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DiscoverySectionHeader(
          title: 'Creators to follow',
          onSeeAll: showAll
              ? null
              : () => context.push('${AppRoutes.discover}?filter=creators'),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final gap = constraints.maxWidth < 600 ? 16.0 : 24.0;
            final width = constraints.maxWidth.clamp(90.0, 136.0).toDouble();
            final tiles = [
              for (final c in filteredItems)
                DiscoverCreatorTile(
                  key: ValueKey((viewer, c.userId, c.handle)),
                  creator: c,
                  width: width,
                  onOpen: normalizeHandle(c.handle).isEmpty && c.userId.isEmpty
                      ? null
                      : () async {
                          await context.push(
                            AppRoutes.publicProfile.replaceFirst(
                              ':username',
                              normalizeHandle(c.handle).isEmpty
                                  ? '~${c.userId}'
                                  : Uri.encodeComponent(normalizeHandle(c.handle)),
                            ),
                          );
                          if (context.mounted)
                            ref.invalidate(popularCreatorsProvider);
                        },
                ),
            ];
            return DiscoverShelf(
              spacing: gap,
              height: 146 + MediaQuery.textScalerOf(context).scale(56),
              children: tiles,
            );
          },
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

class DiscoverCreatorTile extends ConsumerStatefulWidget {
  const DiscoverCreatorTile({
    super.key,
    required this.creator,
    required this.width,
    this.searchCreators,
    this.onOpen,
  });
  final Creator creator;
  final double width;
  final List<Creator>? searchCreators;
  final VoidCallback? onOpen;
  @override
  ConsumerState<DiscoverCreatorTile> createState() =>
      _DiscoverCreatorTileState();
}

class _DiscoverCreatorTileState extends ConsumerState<DiscoverCreatorTile> {
  bool? pending;
  FutureProvider<Set<String>> get _following => widget.searchCreators == null
      ? discoverFollowingProvider
      : _searchFollowing(widget.searchCreators!);
  Future<void> toggle(bool active) async {
    if (pending != null) return;
    final id = widget.creator.userId;
    setState(() => pending = !active);
    try {
      final repo = ref.read(followRepositoryProvider);
      if (active) {
        await repo.unfollowUser(id);
      } else {
        await repo.followUser(id);
      }
      if (mounted) ref.invalidate(followRevisionProvider);
      if (!mounted) return;
      ref.invalidate(popularCreatorsProvider);
      ref.invalidate(discoverFollowingProvider);
      if (widget.searchCreators != null) ref.invalidate(_following);
      await ref.read(_following.future);
    } catch (_) {
      if (mounted) {
        ref.invalidate(discoverFollowingProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update following. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.creator;
    final status = ref.watch(_following);
    final active = status.value?.contains(c.userId);
    return CreatorDiscoveryCard(
      userId: c.userId,
      name: c.name,
      avatar: c.avatar,
      followers: c.followers,
      verified: c.verified,
      width: widget.width,
      onTap: widget.onOpen,
      following: pending ?? active,
      retry: status.hasError,
      onFollow: c.userId.isEmpty || pending != null
          ? null
          : status.hasError
          ? () => ref.invalidate(_following)
          : active == null
          ? null
          : () => toggle(active),
    );
  }
}

class _CategoriesGrid extends StatelessWidget {
  const _CategoriesGrid({required this.items});

  final List<DiscoverCategory> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const DiscoverySectionHeader(title: 'Browse categories'),
        LayoutBuilder(
          builder: (context, constraints) => DiscoverShelf(
            children: items
                .map(
                  (c) => SizedBox.square(
                    dimension: _discoveryCardWidth(constraints.maxWidth),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(fit: StackFit.expand, children: [
                        AppNetworkImage(url: categoryPhotoUrl(c.slug, name: c.name), fit: BoxFit.cover),
                        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                          begin: Alignment.topCenter,end: Alignment.bottomCenter,
                          colors: [Colors.transparent,Color(0xE6000000)],stops:[.25,1],
                        ))),
                        Positioned(left:12,right:12,bottom:12,child:Column(
                          crossAxisAlignment:CrossAxisAlignment.start,children:[
                            Text(c.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:16,fontWeight:FontWeight.w700)),
                            Text('${c.podcastCount} show${c.podcastCount == 1 ? '' : 's'}',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:12)),
                          ])),
                        Material(color: Colors.transparent,child:InkWell(onTap:()=>context.push(AppRoutes.search,extra:c.name))),
                      ]),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}
