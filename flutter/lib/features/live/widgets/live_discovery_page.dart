import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/section_entrance.dart';
import '../../../repositories/follow_repository.dart';
import '../live_data.dart';
import '../live_discovery_data.dart';
import '../live_room_list_provider.dart';
import '../live_room_screen.dart';
import 'live_room_card.dart';

// ═══════════════════════════════════════════════════════════════════
// Live Discovery page — section-based live room discovery.
//
// Sections are built dynamically from the live repository
// (`live_audio_rooms`), so the feed always reflects real rooms: a
// "Featured Live" rail, a "Trending" grid (sorted by listeners), one
// section per populated category, and a "Recommended" grid for the rest.
// ═══════════════════════════════════════════════════════════════════

/// Host ids the current listener follows — used to lift rooms hosted by
/// creators the listener follows to the top of the feed (hidden when empty).
final _followedCreatorIdsProvider = FutureProvider.autoDispose<Set<String>>((ref) async {
  ref.watch(followRevisionProvider);
  final repo = ref.watch(followRepositoryProvider);
  try {
    final creators = await repo.getFollowing();
    return {for (final c in creators) if (c.userId.isNotEmpty) c.userId};
  } catch (_) {
    return const {};
  }
});

/// Builds the discovery sections from the shared realtime room list
/// (category + search filtering and pagination are owned by
/// [liveRoomListProvider], so these sections always reflect the current
/// filter and update live as rooms start and end).
///
/// Priority order (per the UI polish spec): Followers LIVE → Trending LIVE →
/// Recommended LIVE. Every empty section is hidden automatically.
final _discoverySectionsProvider = Provider<List<LiveDiscoverySection>>((ref) {
  final rooms = ref.watch(liveRoomListProvider).rooms;
  if (rooms.isEmpty) return const [];
  final followed = ref.watch(_followedCreatorIdsProvider).value ?? const <String>{};
  return _buildSectionsFrom(rooms, followed);
});

List<LiveDiscoverySection> _buildSectionsFrom(
  List<LiveRoom> rooms,
  Set<String> followedIds,
) {
  final discovery = [for (final room in rooms) _toDiscoveryRoom(room)];

  final byListeners = [...discovery]
    ..sort((a, b) => b.listeners.compareTo(a.listeners));
  // Flag the top 3 as trending for card styling.
  for (var i = 0; i < byListeners.length && i < 3; i++) {
    byListeners[i] = DiscoveryRoom(
      id: byListeners[i].id,
      title: byListeners[i].title,
      description: byListeners[i].description,
      host: byListeners[i].host,
      category: byListeners[i].category,
      listeners: byListeners[i].listeners,
      duration: byListeners[i].duration,
      isVerified: byListeners[i].isVerified,
      isTrending: true,
      coverUrl: byListeners[i].coverUrl,
    );
  }

  // 1) Followers LIVE — rooms hosted by creators the listener follows.
  final followed = byListeners
      .where((r) => followedIds.contains(r.host.userId))
      .toList();
  final followedIdsShown = followed.map((r) => r.id).toSet();

  // 2) Trending LIVE — the biggest rooms, minus the followed ones so the
  // same room never appears twice in the feed.
  final trending = byListeners
      .where((r) => !followedIdsShown.contains(r.id))
      .take(6)
      .toList();
  final trendingIds = trending.map((r) => r.id).toSet();

  // One section per populated category (most rooms first — real categories,
  // never the hardcoded list).
  final byCategory = <String, List<DiscoveryRoom>>{};
  for (final room in discovery) {
    if (followedIdsShown.contains(room.id)) continue;
    byCategory.putIfAbsent(room.category, () => []).add(room);
  }
  final categorySections = <LiveDiscoverySection>[];
  final orderedCategories = byCategory.entries.toList()
    ..sort((a, b) => b.value.length.compareTo(a.value.length));
  for (final entry in orderedCategories) {
    final catRooms = entry.value;
    if (catRooms.length >= 2) {
      categorySections.add(
        LiveDiscoverySection(
          id: 'cat-${entry.key}',
          title: entry.key,
          icon: _categoryIcon(entry.key),
          rooms: catRooms,
          layout: LiveSectionLayout.horizontal,
        ),
      );
    }
  }

  // 3) Recommended LIVE — highest-listener rooms not already shown.
  final recommended = byListeners
      .where((r) =>
          !followedIdsShown.contains(r.id) && !trendingIds.contains(r.id))
      .take(6)
      .toList();

  return [
    if (followed.isNotEmpty)
      LiveDiscoverySection(
        id: 'followed',
        title: 'From Creators You Follow',
        icon: '❤️',
        rooms: followed,
        layout: LiveSectionLayout.horizontal,
      ),
    if (trending.isNotEmpty)
      LiveDiscoverySection(
        id: 'trending',
        title: 'Trending',
        icon: '📈',
        rooms: trending,
        layout: LiveSectionLayout.grid,
      ),
    ...categorySections,
    if (recommended.isNotEmpty)
      LiveDiscoverySection(
        id: 'recommended',
        title: 'Recommended for you',
        icon: '✨',
        rooms: recommended,
        layout: LiveSectionLayout.grid,
      ),
  ];
}

DiscoveryRoom _toDiscoveryRoom(LiveRoom room) {
  final listeners = int.tryParse(room.listeners.replaceAll(',', '')) ?? 0;
  return DiscoveryRoom(
    id: room.id,
    title: room.title,
    description: room.description,
    host: room.host,
    category: room.category,
    listeners: listeners,
    duration: 'Live',
    isVerified: room.host.verified,
    coverUrl: room.coverUrl,
  );
}

String _categoryIcon(String category) => switch (category) {
      'Technology' => '💻',
      'Business' => '💼',
      'Music' => '🎵',
      'Comedy' => '🎭',
      'Gaming' => '🎮',
      'Health' => '💚',
      'Science' => '🔬',
      'Finance' => '💰',
      'News' => '📰',
      'Education' => '📚',
      'Sports' => '⚽',
      _ => '🔴',
    };

class LiveDiscoveryPage extends ConsumerStatefulWidget {
  const LiveDiscoveryPage({super.key});

  @override
  ConsumerState<LiveDiscoveryPage> createState() => _LiveDiscoveryPageState();
}

class _LiveDiscoveryPageState extends ConsumerState<LiveDiscoveryPage> {
  bool _active = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Track tab visibility for entrance animations.
    // The parent manages whether this tab is active.
    if (!_active) _active = true;
  }

  @override
  Widget build(BuildContext context) {
    // Loading / empty / error states are owned by the Live page; this widget
    // only renders the sections when there is something to show.
    final sections = ref.watch(_discoverySectionsProvider);
    if (sections.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        for (var i = 0; i < sections.length; i++)
          _wrapEntrance(i, _buildSection(sections[i])),
      ],
    );
  }

  Widget _wrapEntrance(int index, Widget child) {
    if (!_active) return child;
    return SectionEntrance(index: index, child: child);
  }

  Widget _buildSection(LiveDiscoverySection section) {
    if (section.layout == LiveSectionLayout.grid) {
      return _buildGridSection(section);
    }
    return _buildHorizontalSection(section);
  }

  // ── Horizontal scroll section ────────────────────────────────────

  Widget _buildHorizontalSection(LiveDiscoverySection section) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Section header ──────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              children: [
                Text(
                  section.icon,
                  style: const TextStyle(fontSize: 18),
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Text(
                    section.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.section,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                Text(
                  '${section.rooms.length} live',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: AppColors.eco,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          // ── Horizontal card list ────────────────────────────
          SizedBox(
            height: LiveRoomCardMetrics.height(context, LiveRoomCardMetrics.width),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              itemCount: section.rooms.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.m),
              itemBuilder: (context, i) {
                final room = section.rooms[i];
                return LiveRoomCard(
                  room: room,
                  onTap: () => _onRoomTap(room),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Grid section ─────────────────────────────────────────────────

  Widget _buildGridSection(LiveDiscoverySection section) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.section,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Section header ──────────────────────────────────
          Row(
            children: [
              Text(
                section.icon,
                style: const TextStyle(fontSize: 18),
              ),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  section.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.section,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.darkTextPrimary
                        : AppColors.lightTextPrimary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              Text(
                '${section.rooms.length} live',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w600,
                  color: AppColors.eco,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          // ── Responsive grid ─────────────────────────────────
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1050
                  ? 4
                  : constraints.maxWidth >= 680
                  ? 3
                  : 2;
              final cardWidth =
                  (constraints.maxWidth - (columns - 1) * AppSpacing.m) / columns;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: AppSpacing.m,
                  crossAxisSpacing: AppSpacing.m,
                  mainAxisExtent: LiveRoomCardMetrics.height(context, cardWidth),
                ),
                itemCount: section.rooms.length,
                itemBuilder: (context, i) {
                  final room = section.rooms[i];
                  return LiveRoomGridCard(
                    room: room,
                    onTap: () => _onRoomTap(room),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  void _onRoomTap(DiscoveryRoom room) {
    // Open the full live room experience (audience HUD, comments, reactions,
    // gifts) as an audience member.
    context.push(
      AppRoutes.liveRoom,
      extra: LiveRoomRouteArgs(room: room.toLiveRoom()),
    );
  }
}
