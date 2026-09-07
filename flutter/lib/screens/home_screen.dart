import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/home/home_data.dart';
import '../features/home/home_models.dart';
import '../features/home/home_provider.dart';
import '../features/live/live_data.dart';
import '../features/live/live_room_screen.dart' show LiveRoomRouteArgs;
import '../features/player/player_provider.dart';
import '../repositories/follow_repository.dart';
import '../repositories/podcast_repository.dart';
import '../features/podcast/podcast_data.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userInfo = ref.watch(homeUserProvider).value;
    final hero = ref.watch(homeHeroProvider).value ?? const [];
    final trending = ref.watch(trendingProvider).value?.items ?? const [];
    final continueEntries =
        ref.watch(continueListeningProvider).value ?? const [];
    final liveRooms = ref.watch(liveNowProvider).value ?? const [];
    final recommended =
        ref.watch(recommendationsProvider).value ?? const [];

    final displayName = userInfo?.displayName ?? 'Listener';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          child: Column(
            children: [
              _HomeHeader(
                name: displayName,
                avatarUrl: userInfo?.avatarUrl ?? '',
                onNotifications: () => context.push(AppRoutes.notifications),
                onSearch: () => context.push(AppRoutes.search),
                onAvatar: () => context.push(AppRoutes.profile),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 132),
                  children: [
                    // Auto-playing slideshow: featured podcasts, top live
                    // room, trending and recommended — tap any slide to
                    // open it directly.
                    _SlideshowHero(
                      heroItems: hero,
                      liveRoom: liveRooms.isEmpty ? null : liveRooms.first,
                      trendingPodcast: trending.isEmpty ? null : trending.first,
                      recommendedPodcast:
                          recommended.isEmpty ? null : recommended.first,
                      onOpenPodcast: (id) => context.push(
                        AppRoutes.podcast.replaceFirst(':id', '$id'),
                      ),
                      onPlayPodcast: (id) => _playPodcast(context, ref, id),
                      onOpenLiveRoom: (room) => context.push(
                        AppRoutes.liveRoom,
                        extra: LiveRoomRouteArgs(room: room),
                      ),
                    ),
                    _TrendingPodcasts(
                      podcasts: trending,
                      onPodcastTap: (podcast) => context.push(
                        AppRoutes.podcast.replaceFirst(':id', '${podcast.id}'),
                      ),
                      onSeeAll: () => context.push(
                        '${AppRoutes.discover}?filter=trending',
                      ),
                    ),
                    _PopularCreators(
                      onOpenProfile: (username) => context.push(
                        AppRoutes.publicProfile.replaceFirst(
                          ':username',
                          username,
                        ),
                      ),
                      onSeeAll: () => context.push(
                        '${AppRoutes.discover}?filter=creators',
                      ),
                    ),
                    if (continueEntries.isNotEmpty)
                      _ContinueListening(
                        entries: continueEntries,
                        onEpisodeTap: (entry) => _resumeEntry(context, ref, entry),
                      ),
                    _NewEpisodes(
                      onEpisodeTap: (episode) {
                        final podcast = trending.isNotEmpty ? trending.first : null;
                        if (podcast != null) {
                          context.push(
                            AppRoutes.podcast.replaceFirst(':id', '${podcast.id}'),
                          );
                        }
                      },
                    ),
                    _RecentlyPlayed(
                      onEpisodeTap: (entry) => _resumeEntry(context, ref, entry),
                    ),
                    if (liveRooms.isNotEmpty)
                      _liveRoomsSection(context, ref, liveRooms),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _playPodcast(
    BuildContext context,
    WidgetRef ref,
    int podcastId,
  ) async {
    try {
      final repo = ref.read(podcastRepositoryProvider);
      final podcast = await repo.getPodcast(podcastId);
      final episodes = await repo.getEpisodes(podcastId);
      if (episodes.isEmpty || !context.mounted) return;
      await playEpisode(context, ref, podcast, episodes.first);
    } catch (_) {
      // Podcast fetch failed — nothing to play.
    }
  }

  Future<void> _resumeEntry(
    BuildContext context,
    WidgetRef ref,
    ContinueEntry entry,
  ) async {
    final podcast = entry.podcast;
    if (podcast == null) {
      await playEpisode(context, ref, _placeholderPodcast(entry), entry.episode);
      return;
    }
    // Resume plays in place — the mini player appears and the user stays on
    // Home (tapping the mini player opens the full player).
    await ref
        .read(playerProvider.notifier)
        .resumeFrom(podcast, entry.episode, entry.position);
  }

  Podcast _placeholderPodcast(ContinueEntry entry) => Podcast(
        id: 0,
        title: '',
        creator: 'EchoCast',
        creatorAvatar: '',
        cover: '',
        duration: '',
        category: '',
        plays: '',
        isLive: false,
        episodes: 0,
        description: '',
      );
}

Widget _liveRoomsSection(
  BuildContext context,
  WidgetRef ref,
  List<HomeLiveRoom> rooms,
) {
  final room = rooms.first;
  final liveRoom = LiveRoom(
    id: room.id,
    title: room.title,
    host: Creator(
      id: 0,
      name: room.hostName,
      handle: '@host',
      avatar: room.hostAvatar,
      followers: compactCount(room.listeners),
      category: room.category,
      verified: false,
      podcasts: 0,
    ),
    category: room.category,
    listeners: '${room.listeners}',
    pinnedMessage: '',
  );

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SectionHeader(title: 'Live Audio Rooms'),
            Row(
              children: [
                PulsingDot(),
                SizedBox(width: 6),
                Text(
                  'LIVE NOW',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: AppColors.red,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      SizedBox(
        height: 190,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            Container(
              width: 280,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.cardBorder),
                boxShadow: AppColors.isLight
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (room.hostAvatar.isNotEmpty)
                        ClipOval(
                          child: Image.network(
                            avatarUrl(room.hostAvatar),
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: AppColors.surfaceSubtle,
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 40),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.group_outlined,
                              size: 10,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              compactCount(room.listeners),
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
                  const Spacer(),
                  Text(
                    room.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Hosted by ${room.hostName}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.zinc400,
                    ),
                  ),
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () => context.push(
                      AppRoutes.liveRoom,
                      extra: LiveRoomRouteArgs(room: liveRoom),
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Enter Room',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _HomeHeader extends ConsumerWidget {
  const _HomeHeader({
    required this.name,
    required this.avatarUrl,
    required this.onNotifications,
    required this.onSearch,
    required this.onAvatar,
  });

  final String name;
  final String avatarUrl;
  final VoidCallback onNotifications;
  final VoidCallback onSearch;
  final VoidCallback onAvatar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final avatar = avatarUrl.trim().isEmpty
        ? '1494790108377-be9c29b29330'
        : avatarUrl.trim();
    final avatarImage = artworkUrl(avatar, width: 100);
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
                  Text(
                    'Good morning,',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.zinc500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    name,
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
              Row(
                children: [
                  // Notification bell with a live unread badge (home only).
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      GlassIconButton(
                        icon: Icons.notifications_none,
                        onTap: onNotifications,
                      ),
                      if (unread > 0)
                        Positioned(
                          right: -2,
                          top: -2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.red,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AppColors.background,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  // User avatar — opens the signed-in user's profile.
                  GestureDetector(
                    onTap: onAvatar,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.purple.withValues(alpha: 0.3),
                        ),
                      ),
                      child: ClipOval(
                        child: Image.network(
                          avatarImage,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: AppColors.zinc900,
                            child: Icon(
                              Icons.person_outline_rounded,
                              size: 20,
                              color: AppColors.zinc500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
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
                  Icon(Icons.search, size: 18, color: AppColors.zinc500),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Podcasts, creators, or live rooms',
                      style: TextStyle(fontSize: 14, color: AppColors.zinc500),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One slide in the home hero slideshow.
class _HeroSlide {
  const _HeroSlide({
    required this.badge,
    required this.badgeColor,
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.actionLabel,
    required this.onTap,
    required this.onAction,
  });

  final String badge;
  final Color badgeColor;
  final String title;
  final String subtitle;
  final String cover;
  final String actionLabel;
  final VoidCallback onTap;
  final VoidCallback onAction;
}

/// Auto-playing hero slideshow: featured podcast, top live room, trending
/// podcast and recommended podcast rotate every 5s. Tapping a slide opens it
/// directly; dots show the current position.
class _SlideshowHero extends StatefulWidget {
  const _SlideshowHero({
    required this.heroItems,
    required this.liveRoom,
    required this.trendingPodcast,
    required this.recommendedPodcast,
    required this.onOpenPodcast,
    required this.onPlayPodcast,
    required this.onOpenLiveRoom,
  });

  final List<HeroItem> heroItems;
  final HomeLiveRoom? liveRoom;
  final Podcast? trendingPodcast;
  final Podcast? recommendedPodcast;
  final ValueChanged<int> onOpenPodcast;
  final ValueChanged<int> onPlayPodcast;
  final ValueChanged<LiveRoom> onOpenLiveRoom;

  @override
  State<_SlideshowHero> createState() => _SlideshowHeroState();
}

class _SlideshowHeroState extends State<_SlideshowHero> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % _slides.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  List<_HeroSlide> get _slides {
    final slides = <_HeroSlide>[];
    // Featured podcasts (up to 3).
    for (final item in widget.heroItems.take(3)) {
      slides.add(
        _HeroSlide(
          badge: item.badge,
          badgeColor: item.badgeColor,
          title: item.title,
          subtitle: item.subtitle,
          cover: item.cover,
          actionLabel: 'Listen Now',
          onTap: () => widget.onOpenPodcast(item.id),
          onAction: () => widget.onPlayPodcast(item.id),
        ),
      );
    }
    // Top live room.
    final room = widget.liveRoom;
    if (room != null) {
      final liveRoom = LiveRoom(
        id: room.id,
        title: room.title,
        host: Creator(
          id: 0,
          name: room.hostName,
          handle: '@host',
          avatar: room.hostAvatar,
          followers: compactCount(room.listeners),
          category: room.category,
          verified: false,
          podcasts: 0,
        ),
        category: room.category,
        listeners: '${room.listeners}',
        pinnedMessage: '',
      );
      slides.add(
        _HeroSlide(
          badge: 'Live',
          badgeColor: AppColors.redDark,
          title: room.title,
          subtitle: 'Hosted by ${room.hostName} • ${compactCount(room.listeners)} listening',
          cover: room.hostAvatar.isEmpty
              ? '1687618084591-8523977ae737'
              : room.hostAvatar,
          actionLabel: 'Enter Room',
          onTap: () => widget.onOpenLiveRoom(liveRoom),
          onAction: () => widget.onOpenLiveRoom(liveRoom),
        ),
      );
    }
    // Trending podcast.
    final trending = widget.trendingPodcast;
    if (trending != null) {
      slides.add(
        _HeroSlide(
          badge: 'Trending',
          badgeColor: AppColors.purpleDark,
          title: trending.title,
          subtitle: '${trending.creator} • ${trending.category}',
          cover: trending.cover,
          actionLabel: 'Listen Now',
          onTap: () => widget.onOpenPodcast(trending.id),
          onAction: () => widget.onPlayPodcast(trending.id),
        ),
      );
    }
    // Recommended podcast.
    final recommended = widget.recommendedPodcast;
    if (recommended != null) {
      slides.add(
        _HeroSlide(
          badge: 'Recommended',
          badgeColor: AppColors.green,
          title: recommended.title,
          subtitle: '${recommended.creator} • ${recommended.category}',
          cover: recommended.cover,
          actionLabel: 'Listen Now',
          onTap: () => widget.onOpenPodcast(recommended.id),
          onAction: () => widget.onPlayPodcast(recommended.id),
        ),
      );
    }
    if (slides.isEmpty) {
      slides.add(
        _HeroSlide(
          badge: 'EchoCast',
          badgeColor: AppColors.purpleDark,
          title: 'Discover your next favorite show',
          subtitle: 'Podcasts, live rooms and creators — all in one place.',
          cover: '1687618084591-8523977ae737',
          actionLabel: 'Explore',
          onTap: () => context.push(AppRoutes.discover),
          onAction: () => context.push(AppRoutes.discover),
        ),
      );
    }
    return slides;
  }

  @override
  Widget build(BuildContext context) {
    final slides = _slides;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 16 / 10,
                child: PageView.builder(
                  controller: _controller,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemCount: slides.length,
                  itemBuilder: (context, index) {
                    final slide = slides[index];
                    return _HeroSlideCard(slide: slide);
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < slides.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _index ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _index
                            ? AppColors.purple
                            : AppColors.zinc700,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroSlideCard extends StatelessWidget {
  const _HeroSlideCard({required this.slide});

  final _HeroSlide slide;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: slide.onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          image: DecorationImage(
            image: NetworkImage(artworkUrl(slide.cover, width: 800)),
            fit: BoxFit.cover,
            onError: (_, _) {},
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              // bottom gradient overlay
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  height: 200,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Color(0x66000000),
                        Colors.black,
                      ],
                      stops: [0.0, 0.4, 1.0],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: 24,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: slide.badgeColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        slide.badge.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      slide.title,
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
                    const SizedBox(height: 4),
                    Text(
                      slide.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.zinc300,
                      ),
                    ),
                    const SizedBox(height: 16),
                    GestureDetector(
                      onTap: slide.onAction,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              slide.actionLabel == 'Enter Room'
                                  ? Icons.radio_rounded
                                  : Icons.play_arrow_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              slide.actionLabel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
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
}

class _TrendingPodcasts extends StatelessWidget {
  const _TrendingPodcasts({
    required this.podcasts,
    required this.onPodcastTap,
    required this.onSeeAll,
  });

  final List<Podcast> podcasts;
  final ValueChanged<Podcast> onPodcastTap;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (podcasts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: SectionHeader(
            title: 'Trending Podcasts',
            actionLabel: 'See all',
            onAction: onSeeAll,
          ),
        ),
        SizedBox(
          height: 176,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: podcasts.length.clamp(0, 10),
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final p = podcasts[index];
              return GestureDetector(
                onTap: () => onPodcastTap(p),
                child: SizedBox(
                  width: 128,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ArtworkImage(
                        url: artworkUrl(p.cover),
                        width: 128,
                        height: 128,
                        radius: 16,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        p.title,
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
                        p.category,
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.zinc500,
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

/// Popular / trending creators you may like — real ranking from the
/// repository, with a per-creator Follow button that works in real time.
class _PopularCreators extends ConsumerWidget {
  const _PopularCreators({
    required this.onOpenProfile,
    required this.onSeeAll,
  });

  final ValueChanged<String> onOpenProfile;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final creators =
        ref.watch(popularCreatorsProvider).value ?? const <Creator>[];
    if (creators.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: SectionHeader(
            title: 'Popular Creators',
            actionLabel: 'See all',
            onAction: onSeeAll,
          ),
        ),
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
                onTap: () => onOpenProfile(username),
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
                                errorBuilder: (_, _, _) => ColoredBox(
                                  color: AppColors.zinc900,
                                ),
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
        const SizedBox(height: 32),
      ],
    );
  }
}

/// Per-creator Follow button — follows only the tapped creator. The card's
/// outer tap still opens the creator's profile; this button's own gesture
/// wins for taps on the button itself.
class _FollowButton extends ConsumerStatefulWidget {
  const _FollowButton({required this.creatorId, required this.verified});

  final int creatorId;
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
      fg = Colors.white;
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

class _ContinueListening extends StatelessWidget {
  const _ContinueListening({
    required this.entries,
    required this.onEpisodeTap,
  });

  final List<ContinueEntry> entries;
  final ValueChanged<ContinueEntry> onEpisodeTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: SectionHeader(title: 'Continue Listening'),
          ),
          for (final entry in entries.take(3)) ...[
            _EpisodeRow(
              entry: entry,
              onTap: () => onEpisodeTap(entry),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    required this.entry,
    required this.onTap,
  });

  final ContinueEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final showLabel = (entry.podcast?.title ?? 'EchoCast').toUpperCase();
    final title = entry.episode.title;
    final remainingMinutes =
        ((entry.duration - entry.position).inMinutes).clamp(0, 1 << 30);
    final progress = entry.progress;

    return GestureDetector(
      onTap: onTap,
      child: GlassPanel(
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Stack(
              children: [
                ArtworkImage(
                  url: artworkUrl(entry.podcast?.cover ?? '', width: 100),
                  width: 56,
                  height: 56,
                  radius: 12,
                ),
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: Colors.black.withValues(alpha: 0.2),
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
                    showLabel,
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
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ProgressBar(progress: progress),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '$remainingMinutes m left',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: AppColors.zinc500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  NEW EPISODES — latest from followed podcasts
// ═══════════════════════════════════════════════════════════════════

class _NewEpisodes extends ConsumerWidget {
  const _NewEpisodes({required this.onEpisodeTap});

  final ValueChanged<Episode> onEpisodeTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final episodes = ref.watch(newEpisodesProvider).value ?? const [];
    if (episodes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: SectionHeader(
            title: 'New Episodes',
            actionLabel: 'See all',
            onAction: () {},
          ),
        ),
        SizedBox(
          height: 120,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: episodes.length.clamp(0, 10),
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final ep = episodes[index];
              return GestureDetector(
                onTap: () => onEpisodeTap(ep),
                child: Container(
                  width: 200,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        ep.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.play_circle_outline, size: 14, color: AppColors.accent),
                          const SizedBox(width: 4),
                          Text(
                            ep.duration,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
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

// ═══════════════════════════════════════════════════════════════════
//  RECENTLY PLAYED — episodes the user was listening to
// ═══════════════════════════════════════════════════════════════════

class _RecentlyPlayed extends ConsumerWidget {
  const _RecentlyPlayed({required this.onEpisodeTap});

  final ValueChanged<ContinueEntry> onEpisodeTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(recentlyPlayedProvider).value ?? const [];
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: SectionHeader(
            title: 'Recently Played',
            actionLabel: 'See all',
            onAction: () {},
          ),
        ),
        SizedBox(
          height: 100,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: entries.length.clamp(0, 8),
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final progress = entry.duration.inSeconds > 0
                  ? entry.position.inSeconds / entry.duration.inSeconds
                  : 0.0;
              return GestureDetector(
                onTap: () => onEpisodeTap(entry),
                child: Container(
                  width: 160,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        entry.episode.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ProgressBar(progress: progress.clamp(0.0, 1.0)),
                      const SizedBox(height: 4),
                      Text(
                        '${(entry.duration.inSeconds - entry.position.inSeconds) ~/ 60}m left',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textTertiary,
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
