import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/router/app_routes.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/utils/accessibility.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/apple_search_field.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/category_badge.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/horizontal_scroll.dart';
import '../../core/widgets/live_badge.dart';
import '../../core/widgets/platform_icon.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/shell_scope.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/ecocast.dart' show playEpisodeAndOpen;
import '../../repositories/podcast_repository.dart';
import '../discover/discover_launch.dart';
import '../live/live_data.dart';
import '../live/live_room_screen.dart' show LiveRoomRouteArgs;
import '../player/player_provider.dart';
import '../../screens/main_shell.dart';
import '../search/search_overlay.dart' show SearchSurface;
import 'home_data.dart';
import 'home_models.dart';
import 'home_provider.dart';
import 'widgets/hero_carousel.dart';
import 'widgets/podcast_card.dart';

/// Production-ready Home dashboard.
///
/// Every section reads real repository data (Supabase-backed when a client
/// is configured), supports loading / empty / error / offline / retry, and
/// refreshes in place. The top bar shows the real signed-in user (greeting,
/// name, avatar), an Apple-style glass search pill that opens Discover, an
/// unread-notification badge (realtime), a creator-only wallet entry, and a
/// floating glass mini player that only appears while something is playing.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  static const int _tabIndex = 0;

  final ScrollController _scrollController = ScrollController();
  Timer? _greetingTimer;
  bool _active = false;

  /// True while the Apple-style in-place search surface is open — the pill
  /// morphs into the search field and the tab content stays mounted below it
  /// (scroll position preserved), with the floating nav still visible.
  bool _searchActive = false;

  /// Collapses the greeting header while scrolling (Apple-style).
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    _scheduleGreetingUpdate();
    _scrollController.addListener(_onScroll);
    _scrollController.addListener(_onScrollCompact);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    final active = scope != null && scope.currentIndex == _tabIndex;
    if (active && !_active) {
      _active = true;
      // Returning to Home: refresh the badge and in-progress row so reads
      // from the notifications screen / player reflect immediately.
      // Deferred — invalidating during the build phase is illegal.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.invalidate(unreadNotificationsProvider);
        ref.invalidate(continueListeningProvider);
      });
    } else if (!active && _active) {
      _active = false;
    }
  }

  @override
  void dispose() {
    _greetingTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  // ── Greeting (local time, auto-updates at 6/12/18h) ───────────────

  void _scheduleGreetingUpdate() {
    _greetingTimer?.cancel();
    final now = DateTime.now();
    final candidates = <DateTime>[
      DateTime(now.year, now.month, now.day, 6),
      DateTime(now.year, now.month, now.day, 12),
      DateTime(now.year, now.month, now.day, 18),
      DateTime(now.year, now.month, now.day + 1, 6),
    ];
    final next = candidates.firstWhere((t) => t.isAfter(now));
    _greetingTimer = Timer(
      next.difference(now) + const Duration(seconds: 1),
      () {
        if (!mounted) return;
        setState(_scheduleGreetingUpdate);
      },
    );
  }

  ({String label, AppIcon icon}) _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return (
        label: 'Good Morning',
        icon: const AppIcon(
          Icons.wb_sunny_rounded,
          cupertino: CupertinoIcons.sun_max,
        ),
      );
    }
    if (hour < 18) {
      return (
        label: 'Good Afternoon',
        icon: const AppIcon(
          Icons.wb_cloudy_rounded,
          cupertino: CupertinoIcons.cloud_sun,
        ),
      );
    }
    return (
      label: 'Good Evening',
      icon: const AppIcon(
        Icons.nightlight_round,
        cupertino: CupertinoIcons.moon,
      ),
    );
  }

  // ── Navigation helpers ────────────────────────────────────────────

  void _openPodcast(int id) =>
      context.push(AppRoutes.podcast.replaceFirst(':id', '$id'));

  /// Switches to the matching [MainShell] tab when the destination is one of
  /// the four shell tabs (0=Discover, 1=Live, 2=Library, 3=Profile);
  /// otherwise pushes the route over the shell.
  void _goToTab(String route) {
    const tabRoutes = {
      AppRoutes.discover: 0,
      AppRoutes.live: 1,
      AppRoutes.library: 2,
      AppRoutes.profile: 3,
    };
    final tabIndex = tabRoutes[route];
    if (tabIndex != null) {
      ref.read(mainShellTabProvider.notifier).switchTo(tabIndex);
    } else {
      context.push(route);
    }
  }

  void _openPlayer() => context.push(AppRoutes.player);

  /// Opens the tapped creator's public profile (never the signed-in user's
  /// own profile — that only opens from the Profile tab).
  void _openCreatorProfile(Creator creator) {
    final username = creator.handle.replaceFirst('@', '').trim();
    if (username.isEmpty) {
      _goToTab(AppRoutes.profile);
      return;
    }
    context.push(AppRoutes.publicProfile.replaceFirst(':username', username));
  }

  /// Opens a live room directly (Home → Live Room, no Live tab detour).
  void _openLiveRoom(HomeLiveRoom room) {
    context.push(
      AppRoutes.liveRoom,
      extra: LiveRoomRouteArgs(
        room: LiveRoom(
          id: room.id,
          title: room.title,
          host: Creator(
            id: 0,
            name: room.hostName,
            handle: '@host',
            avatar: room.hostAvatar,
            followers: room.listeners.toString(),
            category: room.category,
            verified: false,
            podcasts: 0,
          ),
          category: room.category,
          listeners: room.listeners.toString(),
          pinnedMessage: '',
          coverUrl: room.coverUrl,
        ),
      ),
    );
  }

  void _openDiscoverFiltered({
    String? category,
    String? query,
    bool trending = false,
    bool creators = false,
  }) {
    ref
        .read(discoverLaunchProvider.notifier)
        .launch(
          DiscoverLaunch(
            category: category,
            query: query,
            trending: trending,
            creators: creators,
          ),
        );
    _goToTab(AppRoutes.discover);
  }

  /// Resumes playback of an in-progress episode and opens the player.
  void _resumeEntry(ContinueEntry entry) {
    final episode = entry.episode;
    final podcast = entry.podcast;
    if (episode.id == null || podcast == null) {
      // Fall back to the detail page when the podcast can't be resolved.
      if (podcast != null) _openPodcast(podcast.id);
      return;
    }
    ref.read(playerProvider.notifier).start(podcast, episode);
    _openPlayer();
  }

  /// Apple-style instant resume: plays immediately, stays on Home, and lets
  /// the mini player appear/update — no navigation.
  void _resumePlay(ContinueEntry entry) {
    final episode = entry.episode;
    final podcast = entry.podcast;
    if (episode.id == null || podcast == null) {
      if (podcast != null) _openPodcast(podcast.id);
      return;
    }
    ref.read(playerProvider.notifier).start(podcast, episode);
  }

  void _onHeroPlay(int heroIndex) {
    final items = ref.read(homeHeroProvider).value ?? const <HeroItem>[];
    if (heroIndex >= items.length) return;
    final item = items[heroIndex];
    if (item.badge == 'LIVE') {
      // Live slide → open the live room directly (content-type aware),
      // matching the room to the host named on the slide.
      final rooms = ref.read(liveNowProvider).value ?? const <HomeLiveRoom>[];
      final hostName = item.subtitle.split('·').first.trim();
      for (final room in rooms) {
        if (room.hostName.toLowerCase() == hostName.toLowerCase()) {
          _openLiveRoom(room);
          return;
        }
      }
      // No live room matched (ended between refreshes) — land on Live.
      _goToTab(AppRoutes.live);
    } else {
      _openPodcast(item.id);
    }
  }

  /// Instant play: seeds the player with the podcast's latest episode and
  /// lets the mini player appear — no navigation, the user stays on Home.
  Future<void> _onCardPlay(Podcast p) async {
    try {
      final episodes = await ref
          .read(podcastRepositoryProvider)
          .getEpisodes(p.id);
      if (episodes.isEmpty) {
        _openPodcast(p.id);
        return;
      }
      if (!mounted) return;
      await ref.read(playerProvider.notifier).start(p, episodes.first);
    } catch (_) {
      _openPodcast(p.id);
    }
  }

  /// Apple-style: while scrolling the greeting collapses and the search pill
  /// moves up into the header (compact mode).

  // ── Pull-to-refresh + infinite scroll ─────────────────────────────

  Future<void> _refreshAll() async {
    await Future.wait([
      ref
          .refresh(trendingProvider.future)
          .catchError((_) => const TrendingState()),
      ref
          .refresh(continueListeningProvider.future)
          .catchError((_) => const <ContinueEntry>[]),
      ref
          .refresh(popularCreatorsProvider.future)
          .catchError((_) => const <Creator>[]),
      ref
          .refresh(recommendationsProvider.future)
          .catchError((_) => const <Podcast>[]),
      ref.refresh(homeUserProvider.future).catchError((_) => null),
      ref
          .refresh(homeHeroProvider.future)
          .catchError((_) => const <HeroItem>[]),
    ]);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 400) {
      ref.read(trendingProvider.notifier).loadMore();
    }
  }

  /// Apple-style header collapse: after a short scroll the greeting/username
  /// rows compact away and the search pill stays put.
  void _onScrollCompact() {
    if (!_scrollController.hasClients) return;
    final scrolled = _scrollController.offset > 48;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
  }

  // ── Build ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = AppColors.background;

    final userAsync = ref.watch(homeUserProvider);
    final trendingAsync = ref.watch(trendingProvider);
    final continueAsync = ref.watch(continueListeningProvider);
    final creatorsAsync = ref.watch(popularCreatorsProvider);
    final liveAsync = ref.watch(liveNowProvider);
    final recommendationsAsync = ref.watch(recommendationsProvider);
    final newEpisodesAsync = ref.watch(newEpisodesProvider);
    final heroAsync = ref.watch(homeHeroProvider);
    final player = ref.watch(playerProvider);

    final showMiniPlayer = player.podcast != null;
    final offline =
        trendingAsync.value?.fromCache == true &&
        trendingAsync.value?.error != null;

    // Hardware/system back while the in-place search is open closes the
    // search surface first (never pops the Home tab / exits the app).
    return PopScope(
      canPop: !_searchActive,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_searchActive) setState(() => _searchActive = false);
      },
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          top: true,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppConstants.phoneShellMaxWidth,
              ),
              child: Stack(
                children: [
                  // ── Home content (kept alive while searching so the ──
                  // ── scroll position survives the morph)             ──
                  Offstage(
                    offstage: _searchActive,
                    child: RefreshIndicator(
                      color: AppColors.accent,
                      backgroundColor: isDark
                          ? AppColors.darkSurface
                          : AppColors.lightSurface,
                      onRefresh: _refreshAll,
                      child: ListView(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.only(
                          bottom:
                              (showMiniPlayer
                                  ? AppSpacing.navBottomWithMiniPlayer
                                  : AppSpacing.navBottom) +
                              AppSpacing.xxl,
                        ),
                        children: [
                          if (offline) _OfflineBanner(isDark: isDark),
                          _buildTopBar(userAsync, isDark),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.xl,
                              0,
                              AppSpacing.xl,
                              AppSpacing.xxl,
                            ),
                            child: _buildHero(heroAsync, isDark),
                          ),
                          _buildTrending(trendingAsync, isDark),
                          _buildContinueListening(continueAsync, isDark),
                          _buildPopularCreators(creatorsAsync, isDark),
                          _buildLiveNow(liveAsync, isDark),
                          _buildRecommended(recommendationsAsync, isDark),
                          _buildNewEpisodes(newEpisodesAsync, isDark),
                          _buildCategories(isDark),
                        ],
                      ),
                    ),
                  ),

                  // ── Apple-style in-place search surface: morphs ──
                  // ── from the pill, floats the nav, never leaves ──
                  // ── the Home tab.                                 ──
                  Offstage(
                    offstage: !_searchActive,
                    child: TickerMode(
                      enabled: _searchActive,
                      child: SearchSurface(
                        onBack: () => setState(() => _searchActive = false),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Top app bar ──────────────────────────────────────────────────

  Widget _buildTopBar(AsyncValue<HomeUserInfo?> userAsync, bool isDark) {
    final user = userAsync.value;
    final greeting = _greeting();
    final name = user?.displayName ?? 'Listener';
    final isCreator = user?.isCreator ?? false;
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        _scrolled ? AppSpacing.m : AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Greeting + identity collapse while scrolling.
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeIn,
                        child: _scrolled
                            ? const SizedBox.shrink()
                            : Column(
                                key: const ValueKey('identity'),
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        greeting.label,
                                        style: TextStyle(
                                          fontFamily: AppTypography.fontFamily,
                                          fontSize: AppTypography.meta,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0.3,
                                          color: textSecondary,
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.xxs),
                                      PlatformIcon(
                                        icon: greeting.icon,
                                        size: 13,
                                        color: textSecondary,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily:
                                                AppTypography.fontFamily,
                                            fontSize: AppTypography.titleM,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: AppTypography
                                                .trackingTightSmall,
                                            color: textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (user?.isVerified ?? false) ...[
                                        const SizedBox(width: AppSpacing.xs),
                                        const Icon(
                                          Icons.verified_rounded,
                                          color: AppColors.indigo,
                                          size: AppIconSizes.verified,
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (user != null &&
                                      user.username.isNotEmpty) ...[
                                    const SizedBox(height: 1),
                                    Text(
                                      '@${user.username}',
                                      style: TextStyle(
                                        fontFamily: AppTypography.fontFamily,
                                        fontSize: AppTypography.caption,
                                        fontWeight: FontWeight.w500,
                                        color: textSecondary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              // ── Creator-only wallet ────────────────────────
              if (isCreator) ...[
                Semantics(
                  label: 'Wallet',
                  button: true,
                  child: _TopBarButton(
                    icon: Icons.account_balance_wallet_outlined,
                    onTap: () => context.push(AppRoutes.wallet),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
              ],
              // ── Notifications with realtime unread badge ──
              Semantics(
                label: 'Notifications',
                button: true,
                child: _TopBarButton(
                  icon: Icons.notifications_none_rounded,
                  showBadge: unread > 0,
                  badgeCount: unread,
                  onTap: () => context.push(AppRoutes.notifications),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              Semantics(
                label: 'Profile',
                button: true,
                child: GestureDetector(
                  onTap: () => _goToTab(AppRoutes.profile),
                  child: Avatar(
                    photoId: user?.avatarUrl ?? '',
                    size: 38,
                    ring: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.mPlus),
          // ── Apple-style glass search pill → morphs in place into ──
          // ── the universal search surface (stays on Home, the      ──
          // ── floating nav stays visible; back returns to the feed) ──
          Semantics(
            label: 'Search',
            button: true,
            child: AppleSearchField(
              hintText: 'Search podcasts, topics, creators',
              onTap: () => setState(() => _searchActive = true),
            ),
          ),
        ],
      ),
    );
  }

  // ── Hero carousel ────────────────────────────────────────────────

  Widget _buildHero(AsyncValue<List<HeroItem>> heroAsync, bool isDark) {
    return heroAsync.when(
      loading: () => _HeroSkeleton(isDark: isDark),
      error: (_, _) => _SectionError(
        message: 'Could not load featured content',
        onRetry: () => ref.invalidate(homeHeroProvider),
        isDark: isDark,
      ),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return HeroCarousel(items: items, onPlay: _onHeroPlay);
      },
    );
  }

  // ── Trending podcasts ─────────────────────────────────────────────

  Widget _buildTrending(AsyncValue<TrendingState> async, bool isDark) {
    return async.when(
      loading: () => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _HorizontalSkeleton(isDark: isDark),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _SectionError(
          message: 'Could not load trending podcasts',
          onRetry: () => ref.invalidate(trendingProvider),
          isDark: isDark,
        ),
      ),
      data: (state) {
        if (state.items.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.section),
            child: _SectionEmpty(
              message: 'No trending podcasts yet',
              onRetry: () => ref.invalidate(trendingProvider),
              isDark: isDark,
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                title: 'Trending Podcasts',
                onSeeAll: () => _openDiscoverFiltered(trending: true),
              ),
              HorizontalScroll(
                children: [
                  for (var i = 0; i < state.items.length; i++)
                    PodcastCard(
                      podcast: state.items[i],
                      rank: i + 1,
                      onTap: () => _openPodcast(state.items[i].id),
                      onPlay: () => _onCardPlay(state.items[i]),
                    ),
                ],
              ),
              if (state.loadingMore)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.m),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // ── Continue listening (resume positions, realtime) ───────────────

  Widget _buildContinueListening(
    AsyncValue<List<ContinueEntry>> async,
    bool isDark,
  ) {
    return async.when(
      loading: () => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _HorizontalSkeleton(isDark: isDark),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _SectionError(
          message: 'Could not load continue listening',
          onRetry: () => ref.invalidate(continueListeningProvider),
          isDark: isDark,
        ),
      ),
      data: (entries) {
        // Hidden entirely when the listener has no in-progress episodes.
        if (entries.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Continue Listening'),
              HorizontalScroll(
                children: [
                  for (final entry in entries)
                    _ContinueCard(
                      entry: entry,
                      isDark: isDark,
                      onTap: () => _resumeEntry(entry),
                      onPlay: () => _resumePlay(entry),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Popular creators (real ranking) ───────────────────────────────

  Widget _buildPopularCreators(AsyncValue<List<Creator>> async, bool isDark) {
    return async.when(
      loading: () => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _HorizontalSkeleton(isDark: isDark),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _SectionError(
          message: 'Could not load popular creators',
          onRetry: () => ref.invalidate(popularCreatorsProvider),
          isDark: isDark,
        ),
      ),
      data: (creators) {
        if (creators.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                title: 'Popular Creators',
                onSeeAll: () => _openDiscoverFiltered(creators: true),
              ),
              HorizontalScroll(
                children: [
                  for (final c in creators)
                    _CreatorCard(
                      creator: c,
                      isDark: isDark,
                      onTap: () => _openCreatorProfile(c),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Live Now (realtime only) ──────────────────────────────────────

  Widget _buildLiveNow(AsyncValue<List<HomeLiveRoom>> async, bool isDark) {
    return async.when(
      loading: () => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _HorizontalSkeleton(isDark: isDark, tall: true),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _SectionError(
          message: 'Could not load live rooms',
          onRetry: () => ref.invalidate(liveNowProvider),
          isDark: isDark,
        ),
      ),
      data: (rooms) {
        // No stale rooms: the realtime stream already dropped ended lives.
        if (rooms.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                title: 'Live Now',
                leading: const LiveDot(),
                onSeeAll: () => _goToTab(AppRoutes.live),
              ),
              HorizontalScroll(
                children: [
                  for (final room in rooms)
                    _LiveRoomCard(
                      room: room,
                      isDark: isDark,
                      onTap: () => _openLiveRoom(room),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Recommended for you ───────────────────────────────────────────

  Widget _buildRecommended(AsyncValue<List<Podcast>> async, bool isDark) {
    return async.when(
      loading: () => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _ListSkeleton(isDark: isDark),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _SectionError(
          message: 'Could not load recommendations',
          onRetry: () => ref.invalidate(recommendationsProvider),
          isDark: isDark,
        ),
      ),
      data: (podcasts) {
        if (podcasts.isEmpty) return const SizedBox.shrink();
        final titleColor = AppColors.textPrimary;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Recommended For You'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Column(
                  children: [
                    for (var i = 0; i < podcasts.length; i++) ...[
                      _recommendedRow(podcasts[i], isDark, titleColor),
                      if (i < podcasts.length - 1)
                        const SizedBox(height: AppSpacing.m),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── New Episodes (vertical list, Podbean-style) ───────────────────

  Widget _buildNewEpisodes(
    AsyncValue<List<NewEpisodeEntry>> async,
    bool isDark,
  ) {
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: _SectionError(
          message: 'Could not load new episodes',
          onRetry: () => ref.invalidate(newEpisodesProvider),
          isDark: isDark,
        ),
      ),
      data: (entries) {
        if (entries.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'New Episodes'),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 2),
                itemBuilder: (context, index) {
                  return _NewEpisodeTile(entry: entries[index]);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Browse categories ─────────────────────────────────────────────

  Widget _buildCategories(bool isDark) {
    final categories = ref.watch(homeCategoriesProvider);
    if (categories.isEmpty) return const SizedBox.shrink();
    final rows = (categories.length + 2) ~/ 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Browse Categories'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: Column(
            children: [
              for (var row = 0; row < rows; row++) ...[
                if (row > 0) const SizedBox(height: AppSpacing.sPlus),
                Row(
                  children: [
                    for (var col = 0; col < 3; col++) ...[
                      if (col > 0) const SizedBox(width: AppSpacing.sPlus),
                      Expanded(
                        child: _categoryTileAt(
                          categories,
                          row * 3 + col,
                          isDark,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _categoryTileAt(
    List<HomeCategory> categories,
    int index,
    bool isDark,
  ) {
    if (index >= categories.length) return const SizedBox();
    final category = categories[index];
    return _CategoryTile(
      category: category,
      isDark: isDark,
      onTap: () => _openDiscoverFiltered(category: category.label),
    );
  }

  // ── Shared section widgets ────────────────────────────────────────

  Widget _recommendedRow(Podcast p, bool isDark, Color titleColor) {
    return SurfaceCard(
      onTap: () => _openPodcast(p.id),
      color: isDark ? AppColors.darkSurfaceSoft : null,
      shadow: AppShadows.cardRaised,
      padding: const EdgeInsets.all(AppSpacing.m),
      child: Row(
        children: [
          Cover(photoId: p.cover, size: 64, radius: AppRadius.l),
          const SizedBox(width: AppSpacing.mPlus),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: CategoryBadge(label: p.category)),
                    if (p.isLive) ...[
                      const SizedBox(width: AppSpacing.s),
                      const LiveBadge(),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  p.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${p.creator} · ${p.duration}',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.m),
          GestureDetector(
            onTap: () => _onCardPlay(p),
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accent,
                boxShadow: AppShadows.buttonSmall(AppColors.accent),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: AppIconSizes.playCompact,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Top bar icon button with optional unread badge
// ═══════════════════════════════════════════════════════════════════
class _TopBarButton extends StatelessWidget {
  const _TopBarButton({
    required this.icon,
    required this.onTap,
    this.showBadge = false,
    this.badgeCount = 0,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool showBadge;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Tooltip(
      message: iconSemantics(icon, fallback: 'Button'),
      triggerMode: TooltipTriggerMode.longPress,
      child: Material(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: SizedBox(
            width: 38,
            height: 38,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Icon(
                    icon,
                    size: AppIconSizes.nav,
                    color: AppColors.textTertiary,
                  ),
                ),
                if (showBadge)
                  Positioned(
                    right: -2,
                    top: -4,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 17),
                      height: 17,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: AppColors.coral,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBackground
                              : AppColors.lightBackground,
                          width: 1.5,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1,
                          ),
                        ),
                      ),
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

// ═══════════════════════════════════════════════════════════════════
// Continue-listening card
// ═══════════════════════════════════════════════════════════════════
class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.entry,
    required this.isDark,
    required this.onTap,
    this.onPlay,
  });

  final ContinueEntry entry;
  final bool isDark;
  final VoidCallback onTap;

  /// Apple-style instant resume — plays immediately, stays on the current
  /// screen, and only updates the mini player (no navigation).
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final episode = entry.episode;
    final podcast = entry.podcast;
    final titleColor = AppColors.textPrimary;

    return Semantics(
      label: 'Resume ${episode.title}',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 280,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.mPlus,
            vertical: AppSpacing.m,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.l),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
            ),
            boxShadow: isDark ? null : AppShadows.cardRaised,
          ),
          child: Row(
            children: [
              Cover(
                photoId: podcast?.cover ?? '',
                size: 56,
                radius: AppRadius.thumb,
              ),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.cardTitle,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Episode ${episode.number} · ${episode.duration}',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xsPlus),
                    _ProgressBar(
                      percent: (entry.progress * 100).clamp(0, 100),
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
              if (onPlay != null) ...[
                const SizedBox(width: AppSpacing.m),
                // ── Apple-style instant play ───────────────────
                GestureDetector(
                  onTap: onPlay,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.accent,
                      boxShadow: AppShadows.buttonSmall(AppColors.accent),
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: AppIconSizes.playCompact,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Live-room card
// ═══════════════════════════════════════════════════════════════════
class _LiveRoomCard extends StatelessWidget {
  const _LiveRoomCard({
    required this.room,
    required this.isDark,
    required this.onTap,
  });

  final HomeLiveRoom room;
  final bool isDark;
  final VoidCallback onTap;

  static const double _width = 274;
  static const double _artworkSize = 274;
  static const double _radius = 20;
  static const Color _cardBackground = Color(0xFF191B24);
  static const Color _cardBorder = Color(0xFF49303B);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Listen to ${room.title} live, hosted by ${room.hostName}',
      button: true,
      child: SizedBox(
        width: _width,
        child: Material(
          color: _cardBackground,
          borderRadius: BorderRadius.circular(_radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_radius),
                border: Border.all(color: _cardBorder, width: 1.4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: _width,
                    height: _artworkSize,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(_radius - 1),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (room.coverUrl?.isNotEmpty == true)
                            AppNetworkImage(
                              url: room.coverUrl!,
                              fit: BoxFit.cover,
                            )
                          else if (room.hostAvatar.isNotEmpty)
                            AppNetworkImage(
                              url: room.hostAvatar,
                              fit: BoxFit.cover,
                            )
                          else
                            const ColoredBox(
                              color: Color(0xFF292B36),
                              child: Center(
                                child: Icon(
                                  Icons.mic_rounded,
                                  color: Color(0xFFB17AF4),
                                  size: 52,
                                ),
                              ),
                            ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x12000000),
                                  Colors.transparent,
                                  Color(0xB8000000),
                                ],
                                stops: [0, .48, 1],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 12,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE73342),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text(
                                'LIVE',
                                style: TextStyle(
                                  fontSize: 11,
                                  letterSpacing: .8,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 12,
                            left: 12,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xE6101117),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: .12),
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                room.category.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  letterSpacing: .7,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 16, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          room.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 20,
                            fontWeight: FontWeight.w750,
                            height: 1.25,
                            color: Color(0xFFF3F3F7),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                room.hostName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF9298AA),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.people_alt_rounded,
                              size: 14,
                              color: Color(0xFF9298AA),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatListeners(room.listeners),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF9298AA),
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
      ),
    );
  }

  static String _formatListeners(int count) {
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(count >= 10000 ? 0 : 1)}K';
    }
    return '$count';
  }
}

// ═══════════════════════════════════════════════════════════════════
// Creator card
// ═══════════════════════════════════════════════════════════════════
class _CreatorCard extends StatelessWidget {
  const _CreatorCard({
    required this.creator,
    required this.isDark,
    required this.onTap,
  });

  final Creator creator;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final nameColor = AppColors.textPrimary;

    return Semantics(
      label: 'View ${creator.name} profile',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 90,
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Avatar(photoId: creator.avatar, size: 64, ring: true),
                  if (creator.verified)
                    const Positioned(
                      right: -2,
                      bottom: -2,
                      child: Icon(
                        Icons.verified_rounded,
                        color: AppColors.indigo,
                        size: AppIconSizes.verified,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sPlus),
              Text(
                creator.name.split(' ').first,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: nameColor,
                ),
              ),
              Text(
                creator.followers,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Browse-category tile
// ═══════════════════════════════════════════════════════════════════
/// Compact new episode row with real artwork and direct playback.
class _NewEpisodeTile extends ConsumerWidget {
  const _NewEpisodeTile({required this.entry});

  final NewEpisodeEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final episode = entry.episode;
    final podcast = entry.podcast;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => playEpisodeAndOpen(context, ref, podcast, episode),
        borderRadius: BorderRadius.circular(AppRadius.s),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Cover(
                photoId: episode.artworkUrl?.isNotEmpty == true
                    ? episode.artworkUrl!
                    : podcast.cover,
                size: 56,
                radius: AppRadius.s,
              ),
              const SizedBox(width: 12),
              // Title + episode number + time
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      podcast.id == 0 ? podcast.creator : podcast.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      episode.date,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Duration
              Text(
                episode.duration,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.isDark,
    required this.onTap,
  });

  final HomeCategory category;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = category.color;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.l,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0x18 / 255 : 0x12 / 255),
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(color: color.withValues(alpha: 0x25 / 255)),
        ),
        child: Column(
          children: [
            PlatformIcon(icon: category.icon, size: 28, color: color),
            const SizedBox(height: AppSpacing.s),
            Text(
              category.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Continue-listening progress bar
// ═══════════════════════════════════════════════════════════════════
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.percent, required this.isDark});

  final double percent;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final track = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.black.withValues(alpha: 0.08);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.micro),
      child: SizedBox(
        height: 4,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: track),
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (percent.clamp(0, 100)) / 100,
                child: const ColoredBox(color: AppColors.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Loading / empty / error / offline building blocks
// ═══════════════════════════════════════════════════════════════════
class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final block = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.06);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xxl),
      child: Container(height: 220, color: block),
    );
  }
}

class _HorizontalSkeleton extends StatelessWidget {
  const _HorizontalSkeleton({required this.isDark, this.tall = false});

  final bool isDark;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final block = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.06);
    Widget card(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: block,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Row(
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.mPlus),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                card(tall ? 200 : 150, tall ? 120 : 150),
                const SizedBox(height: AppSpacing.sPlus),
                Container(
                  width: 100,
                  height: 12,
                  decoration: BoxDecoration(
                    color: block,
                    borderRadius: BorderRadius.circular(AppRadius.tiny),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final block = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.06);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.m),
            Container(
              height: 64,
              decoration: BoxDecoration(
                color: block,
                borderRadius: BorderRadius.circular(AppRadius.l),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionError extends StatelessWidget {
  const _SectionError({
    required this.message,
    required this.onRetry,
    required this.isDark,
  });

  final String message;
  final VoidCallback onRetry;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.s),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.cloud_off_rounded, size: 18, color: muted),
              const SizedBox(width: AppSpacing.s),
              Flexible(
                child: Text(
                  message,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w500,
                    color: muted,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              GestureDetector(
                onTap: onRetry,
                behavior: HitTestBehavior.opaque,
                child: Text(
                  'Retry',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
        ],
      ),
    );
  }
}

class _SectionEmpty extends StatelessWidget {
  const _SectionEmpty({
    required this.message,
    required this.onRetry,
    required this.isDark,
  });

  final String message;
  final VoidCallback onRetry;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            message,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          GestureDetector(
            onTap: onRetry,
            behavior: HitTestBehavior.opaque,
            child: Text(
              'Refresh',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w700,
                color: AppColors.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.s,
        AppSpacing.xl,
        0,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, size: 16, color: AppColors.amber),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Text(
              "You're offline — showing saved content",
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextExtra,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
