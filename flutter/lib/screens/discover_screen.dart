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

final _discoverCategoriesProvider = FutureProvider<List<DiscoverCategory>>((ref) =>
    ref.watch(podcastRepositoryProvider).getDiscoverCategories());

final _discoverCollectionsProvider = FutureProvider<List<FeaturedCollection>>((ref) =>
    ref.watch(podcastRepositoryProvider).getFeaturedCollections());

/// Primary content destination. The former Home dashboard is intentionally no
/// longer a separate user destination; discovery, personalization, live,
/// creators and listening history are organized here.
class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key, this.initialFilter});

  final String? initialFilter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(homeUserProvider).value;
    final hero = ref.watch(homeHeroProvider).value ?? const <HeroItem>[];
    final trending = ref.watch(trendingProvider).value?.items ?? const <Podcast>[];
    final recommended = ref.watch(recommendationsProvider).value ?? const <Podcast>[];
    final continueItems = ref.watch(continueListeningProvider).value ?? const <ContinueEntry>[];
    final recent = ref.watch(recentlyPlayedProvider).value ?? const <ContinueEntry>[];
    final newEpisodes = ref.watch(newEpisodesProvider).value ?? const <Episode>[];
    final live = ref.watch(liveNowProvider).value ?? const <HomeLiveRoom>[];
    final creators = ref.watch(popularCreatorsProvider).value ?? const <Creator>[];
    final categories = ref.watch(_discoverCategoriesProvider).value ?? const <DiscoverCategory>[];
    final collections = ref.watch(_discoverCollectionsProvider).value ?? const <FeaturedCollection>[];
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;

    final creatorMode = initialFilter == 'creators';
    final trendingMode = initialFilter == 'trending';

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
                      child: _Header(user: user, unread: unread),
                    ),
                  ),
                  if (hero.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                      sliver: SliverToBoxAdapter(child: _Hero(item: hero.first)),
                    ),
                  if (live.isNotEmpty)
                    SliverToBoxAdapter(child: _LiveRooms(rooms: live)),
                  if (!creatorMode && recommended.isNotEmpty)
                    SliverToBoxAdapter(child: _Podcasts(title: 'For you', items: recommended)),
                  if (continueItems.isNotEmpty)
                    SliverToBoxAdapter(child: _Listening(title: 'Continue listening', items: continueItems)),
                  if (trendingMode && trending.isNotEmpty)
                    SliverToBoxAdapter(child: _Podcasts(title: 'Trending now', items: trending)),
                  if (newEpisodes.isNotEmpty)
                    SliverToBoxAdapter(child: _Episodes(items: newEpisodes)),
                  if (trending.isNotEmpty && !trendingMode)
                    SliverToBoxAdapter(child: _Podcasts(title: 'Trending podcasts', items: trending)),
                  if (creators.isNotEmpty)
                    SliverToBoxAdapter(child: _Creators(creators: creators, focus: creatorMode)),
                  if (categories.isNotEmpty)
                    SliverToBoxAdapter(child: _Categories(categories: categories)),
                  if (collections.isNotEmpty)
                    SliverToBoxAdapter(child: _Collections(items: collections)),
                  if (recent.isNotEmpty)
                    SliverToBoxAdapter(child: _Listening(title: 'Recently played', items: recent)),
                  if (hero.isEmpty && live.isEmpty && recommended.isEmpty && trending.isEmpty && creators.isEmpty)
                    const SliverFillRemaining(child: _EmptyState()),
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

class _Header extends StatelessWidget {
  const _Header({required this.user, required this.unread});
  final HomeUserInfo? user;
  final int unread;

  @override
  Widget build(BuildContext context) {
    final avatar = user?.avatarUrl.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text('Discover', style: TextStyle(fontFamily: AppTypography.fontFamily, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: AppColors.textPrimary))),
          Stack(clipBehavior: Clip.none, children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => context.push(AppRoutes.notifications),
              icon: EcoCastIcon(EcoCastIconType.notification, size: 21, color: AppColors.textSecondary),
            ),
            if (unread > 0)
              Positioned(right: 3, top: 3, child: Container(
                constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.red, shape: BoxShape.circle),
                child: Text(unread > 9 ? '9+' : '$unread', style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: Colors.white)),
              )),
          ]),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () => context.push(AppRoutes.profile),
            child: CircleAvatar(
              radius: 19,
              backgroundColor: AppColors.surfaceSubtle,
              backgroundImage: avatar.isEmpty ? null : NetworkImage(avatarUrl(avatar, width: 100)),
              child: avatar.isEmpty ? const EcoCastIcon(EcoCastIconType.profile, size: 19) : null,
            ),
          ),
        ]),
        const SizedBox(height: 18),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => context.push(AppRoutes.search),
            borderRadius: BorderRadius.circular(AppRadius.l),
            child: Ink(
              height: 50,
              decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.l), border: Border.all(color: AppColors.border)),
              child: Row(children: [
                const SizedBox(width: 16),
                EcoCastIcon(EcoCastIconType.search, size: 19, color: AppColors.textTertiary),
                const SizedBox(width: 11),
                Expanded(child: Text('Search podcasts, creators, episodes', style: TextStyle(fontSize: AppTypography.body, color: AppColors.textTertiary))),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          const _FilterChip(label: 'All', selected: true),
          const SizedBox(width: 8),
          _FilterChip(label: 'Live', onTap: () => context.go(AppRoutes.live)),
          const SizedBox(width: 8),
          _FilterChip(label: 'Creators', onTap: () => context.push('${AppRoutes.discover}?filter=creators')),
          const SizedBox(width: 8),
          _FilterChip(label: 'Trending', onTap: () => context.push('${AppRoutes.discover}?filter=trending')),
        ]),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, this.selected = false, this.onTap});
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            decoration: BoxDecoration(color: selected ? AppColors.evergreen : AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(AppRadius.pill), border: Border.all(color: selected ? Colors.transparent : AppColors.border)),
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.textSecondary)),
          ),
        ),
      );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.item});
  final HeroItem item;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => context.push(AppRoutes.podcast.replaceFirst(':id', '${item.id}')),
        child: AspectRatio(
          aspectRatio: 1.72,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: Stack(fit: StackFit.expand, children: [
              Image.network(artworkUrl(item.cover, width: 900), fit: BoxFit.cover, errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle)),
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xE6000000)]))),
              Positioned(left: 18, right: 18, bottom: 18, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.badge.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: AppColors.ecoLight)),
                  const SizedBox(height: 5),
                  Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 23, height: 1.1, fontWeight: FontWeight.w800, color: Colors.white)),
                  const SizedBox(height: 4),
                  Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white70)),
                ])),
                const SizedBox(width: 12),
                Container(width: 46, height: 46, decoration: const BoxDecoration(color: AppColors.amber, shape: BoxShape.circle), alignment: Alignment.center, child: const EcoCastIcon(EcoCastIconType.play, size: 20, color: Color(0xFF231803))),
              ]),
            ]),
          ),
        ),
      );
}

class _LiveRooms extends StatelessWidget {
  const _LiveRooms({required this.rooms});
  final List<HomeLiveRoom> rooms;
  @override
  Widget build(BuildContext context) => Column(children: [
        SectionHeader(title: 'Live now', leading: const _LiveDot(), onSeeAll: () => context.go(AppRoutes.live)),
        SizedBox(height: 146, child: ListView.separated(padding: const EdgeInsets.symmetric(horizontal: 20), scrollDirection: Axis.horizontal, itemCount: rooms.length, separatorBuilder: (_, _) => const SizedBox(width: 12), itemBuilder: (_, i) {
          final room = rooms[i];
          return SizedBox(width: 270, child: Material(color: Colors.transparent, child: InkWell(onTap: () => context.push(AppRoutes.liveRoom, extra: LiveRoomRouteArgs(room: LiveRoom(id: room.id, title: room.title, host: Creator(id: 0, name: room.hostName, handle: '@host', avatar: room.hostAvatar, followers: '${room.listeners}', category: room.category, verified: false, podcasts: 0), category: room.category, listeners: '${room.listeners}', pinnedMessage: ''))), borderRadius: BorderRadius.circular(AppRadius.l), child: Ink(padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.l), border: Border.all(color: AppColors.border)), child: Row(children: [
            CircleAvatar(radius: 26, backgroundColor: AppColors.surfaceSubtle, backgroundImage: room.hostAvatar.isEmpty ? null : NetworkImage(avatarUrl(room.hostAvatar, width: 120)), child: room.hostAvatar.isEmpty ? const EcoCastIcon(EcoCastIconType.profile, size: 22) : null),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Row(children: [const _LiveDot(), const SizedBox(width: 6), const Text('LIVE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.red))]), const SizedBox(height: 5), Text(room.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)), const SizedBox(height: 4), Text('${room.hostName} • ${room.listeners} listening', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textTertiary))])),
          ])))));
        })),
        const SizedBox(height: 28),
      ]);
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();
  @override
  Widget build(BuildContext context) => const SizedBox(width: 7, height: 7, child: DecoratedBox(decoration: BoxDecoration(color: AppColors.red, shape: BoxShape.circle)));
}

class _Podcasts extends StatelessWidget {
  const _Podcasts({required this.title, required this.items});
  final String title;
  final List<Podcast> items;
  @override
  Widget build(BuildContext context) => Column(children: [
        SectionHeader(title: title, onSeeAll: () => context.push(AppRoutes.search, extra: title)),
        SizedBox(height: 215, child: ListView.separated(padding: const EdgeInsets.symmetric(horizontal: 20), scrollDirection: Axis.horizontal, itemCount: items.length, separatorBuilder: (_, _) => const SizedBox(width: 14), itemBuilder: (_, i) {
          final p = items[i];
          return SizedBox(width: 152, child: GestureDetector(onTap: () => context.push(AppRoutes.podcast.replaceFirst(':id', '${p.id}')), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ClipRRect(borderRadius: BorderRadius.circular(AppRadius.l), child: AspectRatio(aspectRatio: 1, child: Image.network(artworkUrl(p.cover, width: 400), fit: BoxFit.cover, errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle)))), const SizedBox(height: 9), Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w700, color: AppColors.textPrimary)), const SizedBox(height: 3), Text(p.creator, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textTertiary))])));
        })),
        const SizedBox(height: 28),
      ]);
}

class _Creators extends StatelessWidget {
  const _Creators({required this.creators, required this.focus});
  final List<Creator> creators;
  final bool focus;
  @override
  Widget build(BuildContext context) => Column(children: [
        SectionHeader(title: 'Creators to follow', onSeeAll: () => context.push('${AppRoutes.discover}?filter=creators')),
        SizedBox(height: 214, child: ListView.separated(padding: const EdgeInsets.symmetric(horizontal: 20), scrollDirection: Axis.horizontal, itemCount: creators.length, separatorBuilder: (_, _) => const SizedBox(width: 12), itemBuilder: (_, i) {
          final c = creators[i];
          return SizedBox(width: 154, child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.l), border: Border.all(color: AppColors.border)), child: Column(children: [
            GestureDetector(onTap: () => context.push(AppRoutes.publicProfile.replaceFirst(':username', c.handle.replaceFirst('@', ''))), child: CircleAvatar(radius: 34, backgroundColor: AppColors.surfaceSubtle, backgroundImage: c.avatar.isEmpty ? null : NetworkImage(avatarUrl(c.avatar, width: 180)), child: c.avatar.isEmpty ? const EcoCastIcon(EcoCastIconType.profile, size: 24) : null)),
            const SizedBox(height: 10),
            Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            const SizedBox(height: 3),
            Text('${c.followers} followers', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textTertiary)),
            const Spacer(),
            FollowButton(podcastId: c.id, compact: true),
          ])));
        })),
        const SizedBox(height: 28),
      ]);
}

class _Categories extends StatelessWidget {
  const _Categories({required this.categories});
  final List<DiscoverCategory> categories;
  @override
  Widget build(BuildContext context) => Column(children: [
        const SectionHeader(title: 'Browse categories'),
        SizedBox(height: 92, child: ListView.separated(padding: const EdgeInsets.symmetric(horizontal: 20), scrollDirection: Axis.horizontal, itemCount: categories.length, separatorBuilder: (_, _) => const SizedBox(width: 10), itemBuilder: (_, i) {
          final c = categories[i];
          return Material(color: Colors.transparent, child: InkWell(onTap: () => context.push(AppRoutes.search, extra: c.name), borderRadius: BorderRadius.circular(AppRadius.l), child: Ink(width: 148, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.l), border: Border.all(color: AppColors.border)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [EcoCastIcon(EcoCastIconType.discover, size: 20, color: c.color), const SizedBox(height: 7), Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary)), const SizedBox(height: 2), Text('${c.podcastCount} shows', style: TextStyle(fontSize: 9, color: AppColors.textTertiary))])));
        })),
        const SizedBox(height: 28),
      ]);
}

class _Collections extends StatelessWidget {
  const _Collections({required this.items});
  final List<FeaturedCollection> items;
  @override
  Widget build(BuildContext context) => Column(children: [
        const SectionHeader(title: 'Featured collections'),
        SizedBox(height: 170, child: ListView.separated(padding: const EdgeInsets.symmetric(horizontal: 20), scrollDirection: Axis.horizontal, itemCount: items.length, separatorBuilder: (_, _) => const SizedBox(width: 12), itemBuilder: (_, i) {
          final item = items[i];
          final cover = item.coverUrl?.trim() ?? '';
          return SizedBox(width: 250, child: ClipRRect(borderRadius: BorderRadius.circular(AppRadius.l), child: Stack(fit: StackFit.expand, children: [ColoredBox(color: AppColors.surfaceSubtle, child: cover.isEmpty ? null : Image.network(artworkUrl(cover, width: 500), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())), const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xE6000000)]))), Positioned(left: 14, right: 14, bottom: 13, child: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)))])));
        })),
        const SizedBox(height: 28),
      ]);
}

class _Listening extends ConsumerWidget {
  const _Listening({required this.title, required this.items});
  final String title;
  final List<ContinueEntry> items;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(children: [
        SectionHeader(title: title),
        ...items.take(5).map((entry) => Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4), child: Material(color: Colors.transparent, child: InkWell(onTap: entry.podcast == null ? null : () => ref.read(playerProvider.notifier).resumeFrom(entry.podcast!, entry.episode, entry.position), borderRadius: BorderRadius.circular(AppRadius.m), child: Ink(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.m), border: Border.all(color: AppColors.border)), child: Row(children: [ClipRRect(borderRadius: BorderRadius.circular(9), child: SizedBox(width: 52, height: 52, child: Image.network(artworkUrl(entry.podcast?.cover ?? '', width: 120), fit: BoxFit.cover, errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle)))), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(entry.episode.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)), const SizedBox(height: 4), Text(entry.podcast?.title ?? 'Episode', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textTertiary))])), const EcoCastIcon(EcoCastIconType.play, size: 19, color: AppColors.evergreenBright)]))))),
        const SizedBox(height: 22),
      ]);
}

class _Episodes extends StatelessWidget {
  const _Episodes({required this.items});
  final List<Episode> items;
  @override
  Widget build(BuildContext context) => Column(children: [
        const SectionHeader(title: 'New episodes'),
        ...items.take(5).map((e) => Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4), child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.m), border: Border.all(color: AppColors.border)), child: Row(children: [Container(width: 36, height: 36, decoration: BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.circular(9)), alignment: Alignment.center, child: const EcoCastIcon(EcoCastIconType.play, size: 16, color: AppColors.evergreenBright)), const SizedBox(width: 12), Expanded(child: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary)))])))),
        const SizedBox(height: 22),
      ]);
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const EcoCastIcon(EcoCastIconType.discover, size: 36, color: AppColors.textTertiary), const SizedBox(height: 14), Text('Nothing to discover yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)), const SizedBox(height: 6), Text('New podcasts, creators and live rooms will appear here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.5, color: AppColors.textTertiary))])));
}
