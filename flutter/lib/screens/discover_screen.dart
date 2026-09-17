import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_radius.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_typography.dart';
import '../core/widgets/ecocast_icon.dart';
import '../core/widgets/follow_button.dart';
import '../core/widgets/section_header.dart';
import '../features/home/home_data.dart';
import '../features/home/home_models.dart';
import '../features/home/home_provider.dart';
import '../features/live/live_room_screen.dart' show LiveRoomRouteArgs;
import '../features/player/player_provider.dart';
import '../features/podcast/podcast_data.dart';
import '../repositories/podcast_repository.dart';
import '../responsive/responsive.dart';
import '../widgets/mini_player.dart';

/// EcoCast's primary content surface.
///
/// The old Home dashboard is no longer a separate destination. Discover now
/// owns discovery, personalized listening, live rooms, creators, categories
/// and curated collections in one coherent information hierarchy.
class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key, this.initialFilter});

  final String? initialFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(homeUserProvider).value;
    final hero = ref.watch(homeHeroProvider).value ?? const <HeroItem>[];
    final trending = ref.watch(trendingProvider).value?.items ?? const <Podcast>[];
    final recommended = ref.watch(recommendationsProvider).value ?? const <Podcast>[];
    final continueEntries = ref.watch(continueListeningProvider).value ?? const <ContinueEntry>[];
    final recent = ref.watch(recentlyPlayedProvider).value ?? const <ContinueEntry>[];
    final newEpisodes = ref.watch(newEpisodesProvider).value ?? const <Episode>[];
    final liveRooms = ref.watch(liveNowProvider).value ?? const <HomeLiveRoom>[];
    final creators = ref.watch(popularCreatorsProvider).value ?? const <Creator>[];
    final categories = ref.watch(_categoriesProvider).value ?? const <DiscoverCategory>[];
    final collections = ref.watch(_collectionsProvider).value ?? const <FeaturedCollection>[];
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;

    final showCreatorsFirst = initialFilter == 'creators';
    final showTrendingFirst = initialFilter == 'trending';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          child: Stack(
            children: [
              CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                    sliver: SliverToBoxAdapter(
                      child: _DiscoverHeader(
                        user: user,
                        unread: unread,
                        onSearch: () => context.push(AppRoutes.search),
                      ),
                    ),
                  ),
                  if (hero.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                      sliver: SliverToBoxAdapter(child: _HeroCard(item: hero.first)),
                    ),
                  if (liveRooms.isNotEmpty)
                    SliverToBoxAdapter(child: _LiveSection(rooms: liveRooms)),
                  if (showCreatorsFirst)
                    SliverToBoxAdapter(child: _CreatorsSection(creators: creators)),
                  if (showTrendingFirst)
                    SliverToBoxAdapter(child: _PodcastSection(title: 'Trending now', podcasts: trending)),
                  if (!showCreatorsFirst && !showTrendingFirst && recommended.isNotEmpty)
                    SliverToBoxAdapter(child: _PodcastSection(title: 'For you', podcasts: recommended)),
                  if (continueEntries.isNotEmpty)
                    SliverToBoxAdapter(child: _ContinueSection(entries: continueEntries)),
                  if (newEpisodes.isNotEmpty)
                    SliverToBoxAdapter(child: _EpisodeSection(episodes: newEpisodes)),
                  if (trending.isNotEmpty && !showTrendingFirst)
                    SliverToBoxAdapter(child: _PodcastSection(title: 'Trending podcasts', podcasts: trending)),
                  if (creators.isNotEmpty && !showCreatorsFirst)
                    SliverToBoxAdapter(child: _CreatorsSection(creators: creators)),
                  if (categories.isNotEmpty)
                    SliverToBoxAdapter(child: _CategoriesSection(categories: categories)),
                  if (collections.isNotEmpty)
                    SliverToBoxAdapter(child: _CollectionsSection(collections: collections)),
                  if (recent.isNotEmpty)
                    SliverToBoxAdapter(child: _ContinueSection(title: 'Recently played', entries: recent)),
                  if (hero.isEmpty && liveRooms.isEmpty && recommended.isEmpty && trending.isEmpty && creators.isEmpty)
                    const SliverFillRemaining(child: _EmptyDiscover()),
                  const SliverToBoxAdapter(child: SizedBox(height: 128)),
                ],
              ),
              const MiniPlayerOverlay(),
            ],
          ),
        ),
      ),
    );
  }
}

final _categoriesProvider = FutureProvider<List<DiscoverCategory>>((ref) {
  return ref.watch(podcastRepositoryProvider).getDiscoverCategories();
});

final _collectionsProvider = FutureProvider<List<FeaturedCollection>>((ref) {
  return ref.watch(podcastRepositoryProvider).getFeaturedCollections();
});

class _DiscoverHeader extends StatelessWidget {
  const _DiscoverHeader({required this.user, required this.unread, required this.onSearch});

  final HomeUserInfo? user;
  final int unread;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final avatar = user?.avatarUrl.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Discover',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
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
                      constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: const BoxDecoration(
                        color: AppColors.red,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        unread > 9 ? '9+' : '$unread',
                        style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: () => context.push(AppRoutes.profile),
              child: CircleAvatar(
                radius: 19,
                backgroundColor: AppColors.surfaceSubtle,
                backgroundImage: avatar.isEmpty ? null : NetworkImage(avatarUrl(avatar, width: 100)),
                child: avatar.isEmpty
                    ? EcoCastIcon(EcoCastIconType.profile, size: 19, color: AppColors.textSecondary)
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onSearch,
            borderRadius: BorderRadius.circular(AppRadius.l),
            child: Ink(
              height: 50,
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppRadius.l),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  EcoCastIcon(EcoCastIconType.search, size: 19, color: AppColors.textTertiary),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      'Search podcasts, creators, episodes',
                      style: TextStyle(fontSize: AppTypography.body, color: AppColors.textTertiary),
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            _QuickChip(label: 'All', selected: true, onTap: () {}),
            const SizedBox(width: 8),
            _QuickChip(label: 'Live', onTap: () => context.go(AppRoutes.discover)),
            const SizedBox(width: 8),
            _QuickChip(label: 'Podcasts', onTap: () => context.push(AppRoutes.search, extra: 'podcasts')),
            const SizedBox(width: 8),
            _QuickChip(label: 'Creators', onTap: () => context.push('${AppRoutes.discover}?filter=creators')),
          ],
        ),
      ],
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.onTap, this.selected = false});
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.evergreen : AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: selected ? Colors.transparent : AppColors.border),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.textSecondary),
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.item});
  final HeroItem item;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push(AppRoutes.podcast.replaceFirst(':id', '${item.id}')),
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
                errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle),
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
                          Text(item.badge.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.ecoLight)),
                          const SizedBox(height: 5),
                          Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 23, height: 1.1, fontWeight: FontWeight.w800, color: Colors.white)),
                          const SizedBox(height: 4),
                          Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white70)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(color: AppColors.amber, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: const EcoCastIcon(EcoCastIconType.play, size: 20, color: Color(0xFF231803)),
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

class _LiveSection extends StatelessWidget {
  const _LiveSection({required this.rooms});
  final List<HomeLiveRoom> rooms;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SectionHeader(title: 'Live now', leading: const _LiveDot(), onSeeAll: () => context.go(AppRoutes.live)),
        SizedBox(
          height: 150,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: rooms.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final room = rooms[i];
              return SizedBox(
                width: 270,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => context.push(AppRoutes.liveRoom, extra: LiveRoomRouteArgs(room: _toLiveRoom(room))),
                    borderRadius: BorderRadius.circular(AppRadius.l),
                    child: Ink(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.l),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: AppColors.surfaceSubtle,
                            backgroundImage: room.hostAvatar.isEmpty ? null : NetworkImage(avatarUrl(room.hostAvatar, width: 120)),
                            child: room.hostAvatar.isEmpty ? const EcoCastIcon(EcoCastIconType.profile, size: 22) : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(children: [const _LiveDot(), const SizedBox(width: 6), Text('LIVE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.red))]),
                                const SizedBox(height: 5),
                                Text(room.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w750, color: AppColors.textPrimary)),
                                const SizedBox(height: 4),
                                Text('${room.hostName} • ${room.listeners} listening', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textTertiary)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }

  static dynamic _toLiveRoom(HomeLiveRoom room) => LiveRoom(
        id: room.id,
        title: room.title,
        host: Creator(id: 0, name: room.hostName, handle: '@host', avatar: room.hostAvatar, followers: '${room.listeners}', category: room.category, verified: false, podcasts: 0),
        category: room.category,
        listeners: '${room.listeners}',
        pinnedMessage: '',
      );
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();
  @override
  Widget build(BuildContext context) => Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppColors.red, shape: BoxShape.circle));
}

class _PodcastSection extends StatelessWidget {
  const _PodcastSection({required this.title, required this.podcasts});
  final String title;
  final List<Podcast> podcasts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title, onSeeAll: () => context.push(AppRoutes.search, extra: title)),
        SizedBox(
          height: 218,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: podcasts.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              final podcast = podcasts[i];
              return SizedBox(
                width: 152,
                child: GestureDetector(
                  onTap: () => context.push(AppRoutes.podcast.replaceFirst(':id', '${podcast.id}')),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.l),
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Image.network(artworkUrl(podcast.cover, width: 400), fit: BoxFit.cover, errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle)),
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(podcast.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w750, color: AppColors.textPrimary)),
                      const SizedBox(height: 3),
                      Text(podcast.creator, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textTertiary)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

class _CreatorsSection extends StatelessWidget {
  const _CreatorsSection({required this.creators});
  final List<Creator> creators;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: 'Creators to follow', onSeeAll: () => context.push('${AppRoutes.discover}?filter=creators')),
        SizedBox(
          height: 216,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: creators.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final creator = creators[i];
              return SizedBox(
                width: 154,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.l), border: Border.all(color: AppColors.border)),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () => context.push(AppRoutes.publicProfile.replaceFirst(':username', creator.handle.replaceFirst('@', ''))),
                        child: CircleAvatar(
                          radius: 34,
                          backgroundColor: AppColors.surfaceSubtle,
                          backgroundImage: creator.avatar.isEmpty ? null : NetworkImage(avatarUrl(creator.avatar, width: 180)),
                          child: creator.avatar.isEmpty ? const EcoCastIcon(EcoCastIconType.profile, size: 24) : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(creator.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w750, color: AppColors.textPrimary)),
                      const SizedBox(height: 3),
                      Text('${creator.followers} followers', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textTertiary)),
                      const Spacer(),
                      FollowButton(userId: _creatorUserId(creator), compact: true),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }

  /// Popular creators currently expose their public podcast id through the
  /// legacy Creator model. The follow repository resolves that id to the
  /// authoritative creator UUID in Supabase.
  static String _creatorUserId(Creator creator) => 'podcast:${creator.id}';
}

class _CategoriesSection extends StatelessWidget {
  const _CategoriesSection({required this.categories});
  final List<DiscoverCategory> categories;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Browse categories'),
        SizedBox(
          height: 92,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final category = categories[i];
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => context.push(AppRoutes.search, extra: category.name),
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  child: Ink(
                    width: 148,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.l), border: Border.all(color: AppColors.border)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        EcoCastIcon(EcoCastIconType.discover, size: 20, color: category.color),
                        const SizedBox(height: 7),
                        Text(category.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w750, color: AppColors.textPrimary)),
                        const SizedBox(height: 2),
                        Text('${category.podcastCount} shows', style: TextStyle(fontSize: 9, color: AppColors.textTertiary)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

class _CollectionsSection extends StatelessWidget {
  const _CollectionsSection({required this.collections});
  final List<FeaturedCollection> collections;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Featured collections'),
        SizedBox(
          height: 174,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: collections.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final collection = collections[i];
              final cover = collection.coverUrl?.trim() ?? '';
              return SizedBox(
                width: 250,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: AppColors.surfaceSubtle,
                        child: cover.isEmpty ? null : Image.network(artworkUrl(cover, width: 500), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                      ),
                      const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xE6000000)]))),
                      Positioned(left: 14, right: 14, bottom: 13, child: Text(collection.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white))),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

class _ContinueSection extends ConsumerWidget {
  const _ContinueSection({this.title = 'Continue listening', required this.entries});
  final String title;
  final List<ContinueEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title),
        ...entries.take(5).map((entry) {
          final podcast = entry.podcast;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () async {
                  if (podcast == null) return;
                  await ref.read(playerProvider.notifier).resumeFrom(podcast, entry.episode, entry.position);
                },
                borderRadius: BorderRadius.circular(AppRadius.m),
                child: Ink(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.m), border: Border.all(color: AppColors.border)),
                  child: Row(
                    children: [
                      ClipRRect(borderRadius: BorderRadius.circular(9), child: SizedBox(width: 52, height: 52, child: Image.network(artworkUrl(podcast?.cover ?? '', width: 120), fit: BoxFit.cover, errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle)))),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(entry.episode.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)), const SizedBox(height: 4), Text(podcast?.title ?? 'Episode', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textTertiary))])),
                      const SizedBox(width: 10),
                      const EcoCastIcon(EcoCastIconType.play, size: 20, color: AppColors.evergreenBright),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 22),
      ],
    );
  }
}

class _EpisodeSection extends StatelessWidget {
  const _EpisodeSection({required this.episodes});
  final List<Episode> episodes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'New episodes'),
        ...episodes.take(5).map((episode) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.m), border: Border.all(color: AppColors.border)),
                child: Row(children: [
                  Container(width: 36, height: 36, decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(9)), alignment: Alignment.center, child: const EcoCastIcon(EcoCastIconType.play, size: 16, color: AppColors.evergreenBright)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(episode.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary))),
                ]),
              ),
            )),
        const SizedBox(height: 22),
      ],
    );
  }
}

class _EmptyDiscover extends StatelessWidget {
  const _EmptyDiscover();
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [EcoCastIcon(EcoCastIconType.discover, size: 36, color: AppColors.textTertiary), const SizedBox(height: 14), Text('Nothing to discover yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w750, color: AppColors.textPrimary)), const SizedBox(height: 6), Text('New podcasts, creators and live rooms will appear here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.5, color: AppColors.textTertiary))])));
}
