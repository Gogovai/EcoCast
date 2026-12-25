import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/theme/app_radius.dart';
import '../core/widgets/skeleton.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart' show Creator;
import '../features/live/live_data.dart';
import '../features/live/live_host_provider.dart';
import '../features/live/live_page.dart' show liveCategoriesProvider;
import '../features/live/live_room_list_provider.dart';
import '../features/live/live_room_screen.dart' show LiveRoomRouteArgs;
import '../repositories/authentication_repository.dart';
import '../repositories/follow_repository.dart';
import '../repositories/live_host_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'live_discovery_sheets.dart';

class LiveDiscoveryScreen extends ConsumerWidget {
  const LiveDiscoveryScreen({super.key});

  void _enterRoom(BuildContext context, LiveRoom room) {
    context.push(
      AppRoutes.liveRoom,
      extra: LiveRoomRouteArgs(room: room),
    );
  }

  /// Go Live: creators get the room setup sheet; listeners are prompted to
  /// become a creator first (they cannot host until the role is approved).
  Future<void> _goLive(BuildContext context, WidgetRef ref) async {
    final user = ref.read(currentUserProvider);
    if (user?.isCreator != true) {
      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => BecomeCreatorSheet(
          onBecomeCreator: () {
            Navigator.of(sheetContext).pop();
            context.push(AppRoutes.creatorRegister);
          },
        ),
      );
      return;
    }

    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => GoLiveSheet(
        onGoLive: (title, description, category, tags, coverBytes, coverExt) async {
          Navigator.of(sheetContext).pop();
          try {
            final repo = ref.read(liveHostRepositoryProvider);
            final room = await repo.createRoom(
              title: title,
              category: category,
              description: description,
              tags: tags,
              coverImageBytes: coverBytes,
              coverImageExt: coverExt,
            );
            if (!context.mounted) return;
            ref.read(liveHostProvider.notifier).startListening(room.id);
            context.push(
              AppRoutes.liveRoom,
              extra: LiveRoomRouteArgs(room: room, isHost: true),
            );
          } catch (e) {
            if (!context.mounted) return;
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text('Something went wrong. Please try again.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(liveRoomListProvider);
    final rooms = state.rooms;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          child: Column(
            children: [
            _LiveHeader(
              onSearch: () => context.push(AppRoutes.search),
              onGoLive: () => _goLive(context, ref),
              selectedCategory: state.category,
              onCategory: (c) =>
                  ref.read(liveRoomListProvider.notifier).setCategory(c),
            ),
            Expanded(
              child: state.loading && rooms.isEmpty
                  ? ListView(
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 132),
                      children: const [
                        SizedBox(height: 8),
                        // Featured card skeleton
                        Padding(
                          padding: EdgeInsets.fromLTRB(20, 8, 20, 32),
                          child: SkeletonBlock(
                            height: 280,
                            radius: AppRadius.xxl,
                          ),
                        ),
                        // Trending row skeleton
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SkeletonBlock(width: 140, height: 18),
                              SizedBox(height: 16),
                              SkeletonCardRow(count: 3),
                            ],
                          ),
                        ),
                        SizedBox(height: 24),
                        // Followed row skeleton
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SkeletonBlock(width: 180, height: 18),
                              SizedBox(height: 16),
                              SkeletonCardRow(count: 4, cardWidth: 140, cardHeight: 180),
                            ],
                          ),
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 132),
                      children: [
                        if (rooms.isNotEmpty)
                          _FeaturedLiveRoom(
                            room: rooms.first,
                            onEnter: () => _enterRoom(context, rooms.first),
                          ),
                        _TrendingNow(
                          rooms: rooms,
                          onEnter: _enterRoom,
                        ),
                        _PeopleYouFollow(
                          rooms: rooms,
                          onEnter: _enterRoom,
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

class _LiveHeader extends ConsumerWidget {
  const _LiveHeader({
    required this.onSearch,
    required this.onGoLive,
    required this.selectedCategory,
    required this.onCategory,
  });

  final VoidCallback? onSearch;
  final VoidCallback onGoLive;
  final String selectedCategory;
  final ValueChanged<String> onCategory;

  /// Category chips after "All", derived from real live rooms via
  /// [liveCategoriesProvider] (falls back to the canonical list).
  List<Widget> _categoryChips(
    WidgetRef ref,
    String selected,
    ValueChanged<String> onCategory,
  ) {
    final categories = ref.watch(liveCategoriesProvider).value ?? liveCategories;
    return [
      for (final c in categories)
        if (c != 'All') ...[
          const SizedBox(width: 8),
          _CategoryChip(
            label: c,
            active: selected == c,
            onTap: () => onCategory(c),
          ),
        ],
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PulsingDot(),
                      SizedBox(width: 8),
                      Text(
                        'LIVE NOW',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: AppColors.red,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Live Discovery',
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              // Go Live — creators open the room setup; listeners get a
              // Become-a-Creator prompt instead.
              GestureDetector(
                onTap: onGoLive,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.evergreen,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.evergreen.withValues(alpha: 0.4),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.add, size: 20, color: Colors.white),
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
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  SizedBox(width: 16),
                  Icon(Icons.search, size: 18, color: AppColors.textTertiary),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Search live rooms...',
                      style: TextStyle(fontSize: 14, color: AppColors.textTertiary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Category filters — wired to the catalog provider. The backend
          // `get_live_rooms` RPC takes an exact category match, and the
          // viewer's followed hosts are already lifted to the top, so the
          // old fake “Following / Trending / Local” tabs are replaced with
          // the real filter set.
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _CategoryChip(
                  label: 'All',
                  active: selectedCategory == 'All',
                  onTap: () => onCategory('All'),
                ),
                const SizedBox(width: 8),
                ..._categoryChips(ref, selectedCategory, onCategory),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.active,
    this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? AppColors.evergreen.withValues(alpha: 0.2)
              : AppColors.border,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? AppColors.evergreen.withValues(alpha: 0.2)
                : Colors.white.withValues(alpha: 0.05),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? AppColors.evergreenBright : AppColors.textPrimary,
          ),
        ),
        ),
      ),
    );
  }
}

class _FeaturedLiveRoom extends StatelessWidget {
  const _FeaturedLiveRoom({required this.room, required this.onEnter});

  final LiveRoom room;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    final hostAvatar = room.host.avatar.isEmpty
        ? '1494790108377-be9c29b29330'
        : room.host.avatar;
    final coverImage = room.coverUrl?.isNotEmpty == true
        ? room.coverUrl!
        : artworkUrl('1687618084591-8523977ae737', width: 800);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: AspectRatio(
        aspectRatio: 16 / 10,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 24),
            ],
            color: AppColors.surfaceSubtle,
            image: DecorationImage(
              image: NetworkImage(coverImage),
              fit: BoxFit.cover,
              opacity: 0.8,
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
                    height: 220,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0x66000000), Colors.black],
                        stops: [0.0, 0.4, 1.0],
                      ),
                    ),
                  ),
                ),
                const Positioned(
                  top: 16,
                  left: 16,
                  child: Row(
                    children: [
                      _LiveBadge(label: 'LIVE', backgroundColor: AppColors.redDark),
                    ],
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 24,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (room.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          room.description.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.evergreenBright),
                            ),
                            child: ClipOval(
                              child: Image.network(
                                avatarUrl(hostAvatar, width: 100),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    ColoredBox(color: AppColors.surfaceSubtle),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(child:LiveIdentity(room.host.userId, Text(
                            room.host.name,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ))),
                          const SizedBox(width: 4),

                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.group_outlined,
                                  size: 14, color: AppColors.textSecondary),
                              const SizedBox(width: 6),
                              Text(
                                '${room.listeners} listening',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          GestureDetector(
                            onTap: onEnter,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'Enter Room',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ),
                        ],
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

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({
    required this.label,
    required this.backgroundColor,
  });

  final String label;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: SizedBox(
              width: 4,
              height: 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendingNow extends StatelessWidget {
  const _TrendingNow({
    required this.rooms,
    required this.onEnter,
  });

  final List<LiveRoom> rooms;
  final void Function(BuildContext, LiveRoom) onEnter;

  @override
  Widget build(BuildContext context) {
    final list = rooms.length <= 1 ? rooms : rooms.skip(1).toList();
    final displayed = list.take(4).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: SectionHeader(title: 'Trending Now', actionLabel: 'See all'),
          ),
          if (displayed.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'No live rooms right now — start one!',
                style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
              ),
            )
          else
            SizedBox(
              height: 316,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: displayed.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final room = displayed[index];
                  final radius = BorderRadius.circular(16);
                  return SizedBox(
                    width: 260,
                    child: Material(
                      color: AppColors.surface,
                      borderRadius: radius,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onEnter(context, room),
                        borderRadius: radius,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: radius,
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AspectRatio(
                                aspectRatio: 16 / 9,
                                child: room.coverUrl?.isNotEmpty == true
                                    ? Image.network(
                                        room.coverUrl!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => const ColoredBox(
                                          color: AppColors.surfaceSubtle,
                                          child: Center(
                                            child: Icon(
                                              Icons.graphic_eq_rounded,
                                              color: AppColors.textDim,
                                              size: 28,
                                            ),
                                          ),
                                        ),
                                      )
                                    : const ColoredBox(
                                        color: AppColors.surfaceSubtle,
                                        child: Center(
                                          child: Icon(
                                            Icons.graphic_eq_rounded,
                                            color: AppColors.textDim,
                                            size: 28,
                                          ),
                                        ),
                                      ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.red.withValues(alpha: 0.1),
                                              borderRadius: BorderRadius.circular(999),
                                              border: Border.all(
                                                color: AppColors.red.withValues(alpha: 0.24),
                                              ),
                                            ),
                                            child: const Text(
                                              'LIVE',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.red,
                                              ),
                                            ),
                                          ),
                                          const Spacer(),
                                          const Icon(
                                            Icons.people_outline_rounded,
                                            size: 14,
                                            color: AppColors.textTertiary,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            room.listeners.toString(),
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: AppColors.textTertiary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        room.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          height: 1.2,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      if (room.description.trim().isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          room.description.trim(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            height: 1.3,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 4),
                                      Text(
                                        'Hosted by ${room.host.name}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textTertiary,
                                        ),
                                      ),
                                      const Spacer(),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              room.category,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                          ),
                                          const Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 15,
                                            color: AppColors.evergreenBright,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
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
        ],
      ),
    );
  }
}

/// Rooms hosted by creators the viewer follows, pulled from the real
/// follow repository and the live catalog — hidden entirely when the viewer
/// follows nobody or none of them are live right now.
class _PeopleYouFollow extends ConsumerWidget {
  const _PeopleYouFollow({required this.rooms, required this.onEnter});

  final List<LiveRoom> rooms;
  final void Function(BuildContext, LiveRoom) onEnter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final followed = ref.watch(_followedCreatorsProvider).value ?? const [];
    if (followed.isEmpty) return const SizedBox.shrink();

    final followedNames = followed.map((c) => c.name.toLowerCase()).toSet();
    final mine = rooms
        .where((r) => followedNames.contains(r.host.name.toLowerCase()))
        .take(8)
        .toList();
    if (mine.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 24, 20, 16),
          child: SectionHeader(title: 'From People You Follow'),
        ),
        SizedBox(
          height: 316,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: mine.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final room = mine[index];
              return GestureDetector(
                onTap: () => onEnter(context, room),
                child: Container(
                  width: 260,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      // Keep artwork geometry identical across every live
                      // card. A missing cover uses the same 16:9 tile instead
                      // of switching to a circular avatar and shifting all
                      // metadata and actions out of alignment.
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (room.coverUrl?.isNotEmpty == true)
                                Image.network(
                                  room.coverUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const ColoredBox(
                                    color: AppColors.surfaceSubtle,
                                    child: Center(
                                      child: Icon(
                                        Icons.live_tv_rounded,
                                        color: AppColors.textDim,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                const ColoredBox(
                                  color: AppColors.surfaceSubtle,
                                  child: Center(
                                    child: Icon(
                                      Icons.live_tv_rounded,
                                      color: AppColors.textDim,
                                      size: 24,
                                    ),
                                  ),
                                ),
                              Positioned(
                                left: 8,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.red,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'LIVE',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                              const Positioned(
                                right: 6,
                                bottom: 6,
                                child: _LiveDot(),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        room.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (room.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          room.description.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.3,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      LiveIdentity(room.host.userId, Text(
                        room.host.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textTertiary,
                        ),
                      )),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.evergreen,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Join Now',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: AppColors.redDark,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF18181B), width: 2),
      ),
      child: const Icon(Icons.radio, size: 12, color: Colors.white),
    );
  }
}

/// Followed creators (name keyed — the catalog's host rows carry the same
/// public display names the follow repository resolves).
final _followedCreatorsProvider =
    FutureProvider<List<Creator>>((ref) async {
      return ref.watch(followRepositoryProvider).getFollowing();
    });
