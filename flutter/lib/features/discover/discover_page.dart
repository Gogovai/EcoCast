import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/animations/app_animations.dart';
import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/cover.dart';
import '../../core/widgets/horizontal_scroll.dart';
import '../../core/widgets/live_badge.dart';
import '../../core/widgets/platform_icon.dart';
import '../../core/widgets/section_entrance.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/surface_card.dart';
import '../../core/widgets/shell_scope.dart';
import '../../repositories/offline_cache_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart';
import '../live/live_room_screen.dart' show LiveRoomRouteArgs;
import 'discover_launch.dart';
import 'discover_models.dart';
import 'discover_provider.dart';

/// Production-ready Discover: backend-driven search (grouped results with
/// typo tolerance + pagination), persistent search history, trending
/// searches, DB categories with counts, backend featured collections, real
/// creator ranking, discovery shelves, combinable filters, offline caching
/// and retry — no hard-coded data.
class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});

  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage>
    with SingleTickerProviderStateMixin {
  /// This tab's branch index inside the shell (Home=0, Discover=1, …).
  static const int _tabIndex = 1;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  bool _active = false;
  bool _loading = false; // one-time skeleton on first activation
  final Set<int> _followedCreators = <int>{};

  // ── Search state ──────────────────────────────────────────────────
  Timer? _searchDebounce;
  bool _searching = false;
  bool _searchError = false;
  DiscoverSearchResults? _searchResults;
  int _searchOffset = 0;
  bool _searchLoadingMore = false;

  /// Per-section pagination cursors (Sprint 12) — episodes and creators can
  /// be lazily extended independently of the podcast section.
  int _episodeOffset = 0;
  int _creatorOffset = 0;

  // ── Browse / grid state ───────────────────────────────────────────
  /// 'shelf' → curated shelves; 'filtered' → combinable filters.
  String _gridMode = 'shelf';
  String _shelf = 'trending'; // trending | newest | popular | editors | recommended
  String? _activeCategory; // category chip selection (null = All)
  DiscoverFilters _filters = const DiscoverFilters();
  List<Podcast> _gridPodcasts = [];
  bool _gridHasMore = false;
  bool _gridLoadingMore = false;
  bool _gridError = false;
  bool _gridLoaded = false;
  final ScrollController _scrollController = ScrollController();

  /// Scroll target for the "See All Creators" launch.
  final GlobalKey _creatorsSectionKey = GlobalKey();

  /// Drives the skeleton "loading placeholder" pulse.
  late final AnimationController _pulseController;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onSearchFocusChanged);
    _scrollController.addListener(_onScroll);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulse = Tween<double>(begin: 0.4, end: 0.85).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pulseController.repeat(reverse: true);
    _loadGrid(reset: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    final active = scope != null && scope.currentIndex == _tabIndex;

    if (active && !_active) {
      _active = true;
      if (!_loading) {
        // One-time loading placeholders on first activation.
        _loading = true;
        Future<void>.delayed(const Duration(milliseconds: 900), () {
          if (!mounted) return;
          setState(() => _loading = false);
        });
      }
      // Returning to Discover: refresh trending searches + grid so new
      // content from other tabs appears immediately. Deferred — invalidating
      // during the build phase is illegal.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.invalidate(trendingHashtagsProvider);
        ref.invalidate(trendingProvider);
        ref.invalidate(trendingSearchesProvider);
        if (_gridMode == 'shelf' && _gridLoaded) _loadGrid(reset: true);
      });
    } else if (!active && _active) {
      _active = false;
    }

    // Consume a one-shot launch from the Home dashboard ("See All" actions,
    // category tiles, search pill). Applied once, then cleared. Deferred:
    // clearing + applying inside a widget lifecycle violates Riverpod 3's
    // no-writes-during-build rule.
    final launch = ref.read(discoverLaunchProvider);
    if (launch != null && !launch.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(discoverLaunchProvider.notifier).clear();
        _applyLaunch(launch);
      });
    }
  }

  /// Applies a [DiscoverLaunch] from the Home dashboard.
  void _applyLaunch(DiscoverLaunch launch) {
    _searchDebounce?.cancel();
    if (launch.trending) {
      _searchController.clear();
      setState(() {
        _gridMode = 'shelf';
        _shelf = 'trending';
        _activeCategory = null;
        _filters = const DiscoverFilters();
        _clearSearchState();
      });
      _loadGrid(reset: true);
      return;
    }
    if (launch.category != null) {
      _searchController.clear();
      setState(() {
        _gridMode = 'filtered';
        _activeCategory = launch.category;
        _filters = const DiscoverFilters();
        _clearSearchState();
      });
      _loadGrid(reset: true);
      return;
    }
    if (launch.creators) {
      _searchController.clear();
      setState(() => _clearSearchState());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = _creatorsSectionKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
          );
        }
      });
      return;
    }
    if (launch.query != null && launch.query!.trim().isNotEmpty) {
      _searchController.value = TextEditingValue(
        text: launch.query!,
        selection: TextSelection.collapsed(offset: launch.query!.length),
      );
      _onSearchChanged(launch.query!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus
      ..removeListener(_onSearchFocusChanged)
      ..dispose();
    _scrollController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() => setState(() {});

  void _clearSearchState() {
    _searchResults = null;
    _searching = false;
    _searchError = false;
    _searchOffset = 0;
    _episodeOffset = 0;
    _creatorOffset = 0;
    _searchLoadingMore = false;
  }

  // ── Grid data (shelves + combinable filters) ──────────────────────

  bool get _filtersActive =>
      _activeCategory != null ||
      _filters.language != null ||
      _filters.creatorName != null ||
      _filters.hashtag != null ||
      _filters.minMinutes != null ||
      _filters.maxMinutes != null ||
      _filters.from != null ||
      _filters.to != null ||
      _filters.sort != DiscoverSort.popular;

  /// Sort mapping for shelf → `get_filtered_podcasts`.
  DiscoverSort _sortForShelf(String shelf) => switch (shelf) {
        'newest' => DiscoverSort.newest,
        _ => DiscoverSort.popular,
      };

  /// Loads the grid. In shelf mode with no filters it uses the curated
  /// shelf rows; once any filter/sort is active it switches to the
  /// paginated backend query (combinable filters).
  Future<void> _loadGrid({bool reset = false}) async {
    if (reset) {
      setState(() {
        _gridPodcasts = [];
        _gridHasMore = false;
        _gridError = false;
        _gridLoaded = false;
      });
    }
    final repo = ref.read(podcastRepositoryProvider);

    try {
      if (_gridMode == 'shelf' && !_filtersActive) {
        // For You reads the personal feed (server-side recommendation cache);
        // the curated shelves use the shared shelf RPC.
        if (_shelf == 'recommended') {
          final feed = await ref.read(personalFeedProvider.future);
          if (!mounted) return;
          setState(() {
            _gridPodcasts = feed;
            _gridHasMore = false;
            _gridLoaded = true;
            _gridError = false;
          });
          return;
        }
        final shelves = await ref.read(discoverShelvesProvider.future);
        if (!mounted) return;
        setState(() {
          _gridPodcasts = switch (_shelf) {
            'newest' => shelves.newest,
            'popular' => shelves.popular,
            'editors' => shelves.editors,
            _ => shelves.trending,
          };
          _gridHasMore = false;
          _gridLoaded = true;
        });
        return;
      }

      final filters = _withCategory(DiscoverFilters(
        language: _filters.language,
        creatorName: _filters.creatorName,
        hashtag: _filters.hashtag,
        minMinutes: _filters.minMinutes,
        maxMinutes: _filters.maxMinutes,
        from: _filters.from,
        to: _filters.to,
        sort: _filtersActive ? _filters.sort : _sortForShelf(_shelf),
      ));
      final rows = await repo.getFilteredPodcasts(
        filters,
        limit: 30,
        offset: 0,
      );
      if (!mounted) return;
      setState(() {
        _gridPodcasts = rows;
        _gridHasMore = rows.length >= 30;
        _gridError = false;
        _gridLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _gridError = true;
        _gridLoaded = true;
      });
    }
  }

  DiscoverFilters _withCategory(DiscoverFilters base) =>
      _activeCategory == null || _activeCategory == 'All'
          ? base
          : base.copyWith(category: _activeCategory);

  Future<void> _loadMoreGrid() async {
    if (_gridLoadingMore || !_gridHasMore) return;
    setState(() => _gridLoadingMore = true);
    try {
      final filters = _withCategory(DiscoverFilters(
        language: _filters.language,
        creatorName: _filters.creatorName,
        hashtag: _filters.hashtag,
        minMinutes: _filters.minMinutes,
        maxMinutes: _filters.maxMinutes,
        from: _filters.from,
        to: _filters.to,
        sort: _filtersActive ? _filters.sort : _sortForShelf(_shelf),
      ));
      final more = await ref
          .read(podcastRepositoryProvider)
          .getFilteredPodcasts(filters, limit: 30, offset: _gridPodcasts.length);
      if (!mounted) return;
      final seen = <int>{for (final p in _gridPodcasts) p.id};
      setState(() {
        for (final p in more) {
          if (seen.add(p.id)) _gridPodcasts.add(p);
        }
        _gridHasMore = more.length >= 30;
        _gridLoadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _gridLoadingMore = false);
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 600) {
      if (_gridMode == 'filtered' || _filtersActive) _loadMoreGrid();
    }
  }

  // ── Search ────────────────────────────────────────────────────────

  /// Debounced backend search — grouped results, no client-side filtering
  /// of large datasets.
  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _clearSearchState();
        _searchController.clear();
      });
      return;
    }
    setState(() => _searching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      _runSearch(offset: 0);
    });
  }

  Future<void> _runSearch({int offset = 0}) async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _searchError = false;
      if (offset == 0) _searchLoadingMore = false;
    });
    try {
      final results = await ref
          .read(podcastRepositoryProvider)
          .discoverSearch(query, limit: 6, offset: offset);
      if (!mounted || _searchController.text.trim() != query) return;
      setState(() {
        if (offset == 0) {
          _searchResults = results;
          _episodeOffset = 6;
          _creatorOffset = 6;
        } else {
          final prev = _searchResults ?? const DiscoverSearchResults();
          final seen = <int>{for (final p in prev.podcasts) p.id};
          _searchResults = DiscoverSearchResults(
            podcasts: [...prev.podcasts, ...results.podcasts.where((p) => seen.add(p.id))],
            episodes: results.episodes.isEmpty ? prev.episodes : results.episodes,
            creators: results.creators.isEmpty ? prev.creators : results.creators,
            liveRooms: results.liveRooms.isEmpty ? prev.liveRooms : results.liveRooms,
            hashtags: results.hashtags.isEmpty ? prev.hashtags : results.hashtags,
            categories: results.categories.isEmpty ? prev.categories : results.categories,
          );
        }
        _searchOffset = offset + 6;
        _searching = false;
      });
      // Cache the first committed page so an offline re-search can show it.
      if (offset == 0) {
        unawaited(
          cacheSearchResults(
            ref.read(offlineCacheRepositoryProvider),
            results,
          ),
        );
      }
    } catch (_) {
      if (!mounted || _searchController.text.trim() != query) return;
      // Offline fallback: show the last committed results so the screen
      // never dead-ends when the network drops mid-search.
      final cached = await loadDiscoverCache(
        ref.read(offlineCacheRepositoryProvider),
      );
      final lastResults = cached?.lastResults;
      if (lastResults != null && !lastResults.isEmpty) {
        if (!mounted || _searchController.text.trim() != query) return;
        setState(() {
          _searchResults = lastResults;
          _searching = false;
          _searchError = false;
        });
        return;
      }
      setState(() {
        _searching = false;
        _searchError = true;
      });
    }
  }

  Future<void> _loadMoreSearch() async {
    if (_searchLoadingMore || _searching) return;
    setState(() => _searchLoadingMore = true);
    await _runSearch(offset: _searchOffset);
    if (mounted) setState(() => _searchLoadingMore = false);
  }

  /// Lazily extends one search section independently (episodes / creators)
  /// using the backend's per-section offsets.
  Future<void> _loadMoreSection(String section) async {
    if (_searchLoadingMore || _searching) return;
    final prev = _searchResults;
    if (prev == null) return;
    setState(() => _searchLoadingMore = true);
    final query = _searchController.text.trim();
    try {
      final more = await ref.read(podcastRepositoryProvider).discoverSearch(
            query,
            episodeOffset: section == 'episodes' ? _episodeOffset : null,
            creatorOffset: section == 'creators' ? _creatorOffset : null,
          );
      if (!mounted || _searchController.text.trim() != query) return;
      setState(() {
        final current = _searchResults ?? prev;
        if (section == 'episodes') {
          final seen = <int>{for (final e in current.episodes) e.episodeId};
          _searchResults = DiscoverSearchResults(
            podcasts: current.podcasts,
            episodes: [
              ...current.episodes,
              ...more.episodes.where((e) => seen.add(e.episodeId)),
            ],
            creators: current.creators,
            liveRooms: current.liveRooms,
            hashtags: current.hashtags,
            categories: current.categories,
          );
          _episodeOffset = _searchResults!.episodes.length;
        } else {
          final seen = <String>{for (final c in current.creators) c.name};
          _searchResults = DiscoverSearchResults(
            podcasts: current.podcasts,
            episodes: current.episodes,
            creators: [
              ...current.creators,
              ...more.creators.where((c) => seen.add(c.name)),
            ],
            liveRooms: current.liveRooms,
            hashtags: current.hashtags,
            categories: current.categories,
          );
          _creatorOffset = _searchResults!.creators.length;
        }
        _searchLoadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _searchLoadingMore = false);
    }
  }

  /// Records a committed search (submit / chip tap / result tap) into the
  /// persistent history (backend-synced, capped at 20).
  void _commitSearch(String query) {
    ref.read(searchHistoryProvider.notifier).add(query);
  }

  void _submitSearch(String query) {
    if (query.trim().isEmpty) return;
    _commitSearch(query);
    _searchFocus.unfocus();
  }

  void _selectHashtag(String tag) {
    final q = tag.startsWith('#') ? tag.substring(1) : tag;
    _searchController.value = TextEditingValue(
      text: q,
      selection: TextSelection.collapsed(offset: q.length),
    );
    _commitSearch(q);
    _onSearchChanged(q);
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _clearSearchState());
  }

  void _toggleFollow(int id) {
    setState(() {
      if (!_followedCreators.add(id)) _followedCreators.remove(id);
    });
  }

  void _openPodcast(int id) =>
      context.push(AppRoutes.podcast.replaceFirst(':id', '$id'));

  void _openEpisode(int podcastId) {
    if (podcastId > 0) {
      context.push(AppRoutes.podcast.replaceFirst(':id', '$podcastId'));
    }
  }

  /// Opens the tapped creator's public profile (never the signed-in user's
  /// own profile — that only opens from the Profile tab).
  void _openCreator(Creator creator) {
    final username = creator.handle.replaceFirst('@', '').trim();
    if (username.isEmpty) return;
    context.push(
      AppRoutes.publicProfile.replaceFirst(':username', username),
    );
  }

  /// Saves the current query to the user's saved searches (optimistic).
  void _saveCurrentSearch() {
    final q = _searchController.text.trim();
    if (q.isEmpty) return;
    ref.read(savedSearchesProvider.notifier).save(q);
  }

  /// Renames a saved search via a small inline dialog.
  Future<void> _renameSavedSearch(SavedSearch search) async {
    final controller = TextEditingController(text: search.title);
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename search'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(
            hintText: 'New name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (title == null || title.isEmpty || title == search.title) return;
    ref.read(savedSearchesProvider.notifier).rename(search.id, title);
  }

  /// Voice-search foundation: the affordance lives in the search bar; the
  /// speech engine arrives with platform permission setup. The sheet keeps
  /// the entry point discoverable without shipping a broken recorder.
  Future<void> _openVoiceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const _VoiceSearchSheet(),
    );
  }

  void _openLiveRoom(DiscoverLiveRoom room) {
    context.push(
      AppRoutes.liveRoom,
      extra: LiveRoomRouteArgs(room: room.toLiveRoom()),
    );
  }

  /// Pull-to-refresh: reload every section from the repositories.
  Future<void> _onRefresh() async {
    await Future.wait([
      _loadGrid(reset: true),
      ref.refresh(trendingHashtagsProvider.future).catchError((_) => const <DiscoverHashtag>[]),
      ref.refresh(trendingProvider.future).catchError((_) => const TrendingResults()),
      ref.refresh(trendingSearchesProvider.future).catchError((_) => const <TrendingSearch>[]),
      ref.refresh(personalFeedProvider.future).catchError((_) => const <Podcast>[]),
      ref.refresh(savedSearchesProvider.future).catchError((_) => const <SavedSearch>[]),
      ref.refresh(discoverCategoriesProvider.future).catchError((_) => const <DiscoverCategory>[]),
      ref.refresh(featuredCollectionsProvider.future).catchError((_) => const <FeaturedCollection>[]),
      ref.refresh(discoverShelvesProvider.future).catchError((_) => const DiscoverShelves()),
      if (_searchController.text.trim().isNotEmpty) _runSearch(offset: 0),
    ]);
  }

  // ── Build ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background =
        AppColors.background;

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        top: true,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.phoneShellMaxWidth,
            ),
            child: RefreshIndicator(
              color: AppColors.eco,
              backgroundColor:
                  AppColors.surface,
              onRefresh: _onRefresh,
              child: ListView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: AppSpacing.navBottom + AppSpacing.xxl,
                ),
                children: [
                  _wrapEntrance(0, _buildHeader(isDark)),
                  if (_searchController.text.trim().isNotEmpty)
                    ..._buildSearchSections(isDark)
                  else ...[
                    _wrapEntrance(1, _buildRecentSearches(isDark)),
                    _wrapEntrance(2, _buildSavedSearches(isDark)),
                    _wrapEntrance(3, _buildTrendingSearches(isDark)),
                    _wrapEntrance(4, _buildTrendingTopics(isDark)),
                    _wrapEntrance(5, _buildTrendingLive(isDark)),
                    _wrapEntrance(6, _buildCategoryChips(isDark)),
                    _wrapEntrance(7, _buildFeaturedCollections(isDark)),
                    _wrapEntrance(8, _buildShelfSelector(isDark)),
                    _wrapEntrance(9, _buildGrid(isDark)),
                    _wrapEntrance(10, _buildCreators(isDark)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Staggered fade-in-up entrance, replayed whenever this tab becomes the
  /// active shell branch (the tab stays alive in the IndexedStack otherwise).
  Widget _wrapEntrance(int index, Widget child) {
    if (!_active) return child;
    return SectionEntrance(index: index, child: child);
  }

  // ── Header + search field ─────────────────────────────────────────

  Widget _buildHeader(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Discover',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.headlineS,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
              color:
                  AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 18),
          _buildSearchBar(isDark),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  /// Apple-style search: frosted glass, thin border, search icon, clear
  /// button, and a loading indicator while a backend query is in flight.
  Widget _buildSearchBar(bool isDark) {
    final muted =
        AppColors.textSecondary;
    final textColor =
        AppColors.textPrimary;
    final borderColor = _searchFocus.hasFocus
        ? (isDark
            ? Colors.white.withValues(alpha: 0.25)
            : Colors.black.withValues(alpha: 0.18))
        : (isDark
            ? Colors.white.withValues(alpha: 0.09)
            : Colors.black.withValues(alpha: 0.07));

    return AnimatedContainer(
      duration: AppAnimations.hover,
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : AppColors.lightSurface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: isDark ? null : AppShadows.cardHover,
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: AppIconSizes.action, color: muted),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocus,
              onChanged: _onSearchChanged,
              onSubmitted: _submitSearch,
              onTapOutside: (_) => _searchFocus.unfocus(),
              textInputAction: TextInputAction.search,
              cursorColor: AppColors.accent,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.bodyL,
                color: textColor,
              ),
              decoration: InputDecoration(
                hintText: 'Search podcasts, episodes, creators...',
                hintStyle: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyL,
                  color: muted,
                ),
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          if (_searching) ...[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
          ],
          if (_searchController.text.isNotEmpty) ...[
            GestureDetector(
              key: const ValueKey('save-search'),
              onTap: _saveCurrentSearch,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: Icon(
                  Icons.star_outline_rounded,
                  size: AppIconSizes.compact,
                  color: muted,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            GestureDetector(
              onTap: _clearSearch,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: Icon(
                  Icons.cancel_rounded,
                  size: AppIconSizes.compact,
                  color: muted,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s),
          ],
          GestureDetector(
            key: const ValueKey('voice-search'),
            onTap: _openVoiceSheet,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: PlatformIcon(
                icon: const AppIcon(
                  Icons.mic_rounded,
                  cupertino: CupertinoIcons.mic_fill,
                ),
                size: AppIconSizes.compact,
                color: muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Search mode: grouped results ──────────────────────────────────

  List<Widget> _buildSearchSections(bool isDark) {
    final results = _searchResults;
    return [
      // Type-ahead suggestions while the first commit is still in flight.
      if (results == null) _wrapEntrance(1, _buildSuggestions(isDark)),
      _wrapEntrance(2, _buildSearchStatus(isDark)),
      if (results != null) ...[
        if (!results.isEmpty) _wrapEntrance(2, _buildTopResults(results, isDark)),
        if (results.podcasts.isNotEmpty)
          _wrapEntrance(3, _buildSearchPodcasts(results, isDark)),
        if (results.episodes.isNotEmpty)
          _wrapEntrance(4, _buildSearchEpisodes(results, isDark)),
        if (results.creators.isNotEmpty)
          _wrapEntrance(5, _buildSearchCreators(results, isDark)),
        if (results.liveRooms.isNotEmpty)
          _wrapEntrance(6, _buildSearchLiveRooms(results, isDark)),
        if (results.hashtags.isNotEmpty)
          _wrapEntrance(7, _buildSearchHashtags(results, isDark)),
        if (results.categories.isNotEmpty)
          _wrapEntrance(8, _buildSearchCategories(results, isDark)),
      ],
    ];
  }

  Widget _buildSearchStatus(bool isDark) {
    if (_searchError) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xl),
        child: _SectionNote(
          icon: Icons.cloud_off_rounded,
          title: 'Search failed',
          subtitle: 'Check your connection and try again.',
          onRetry: () => _runSearch(offset: 0),
          isDark: isDark,
        ),
      );
    }
    if (_searching && _searchResults == null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xl),
        child: _SectionNote(
          icon: Icons.search_rounded,
          title: 'Searching…',
          subtitle: 'Looking across podcasts, episodes, creators and topics',
          isDark: isDark,
          showProgress: true,
        ),
      );
    }
    if (_searchResults != null && _searchResults!.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xl),
        child: _SectionNote(
          icon: Icons.search_off_rounded,
          title: 'No results for “${_searchController.text.trim()}”',
          subtitle: 'Try a different spelling or a broader term',
          isDark: isDark,
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildTopResults(DiscoverSearchResults r, bool isDark) {
    final topPodcast = r.podcasts.isNotEmpty ? r.podcasts.first : null;
    final topEpisode = r.episodes.isNotEmpty ? r.episodes.first : null;
    final topCreator = r.creators.isNotEmpty ? r.creators.first : null;
    if (topPodcast == null && topEpisode == null && topCreator == null) {
      return const SizedBox.shrink();
    }
    final title = topPodcast?.title ??
        (topEpisode?.podcastTitle ?? topCreator!.name);
    final subtitle = topPodcast != null
        ? '${topPodcast.creator} · Podcast'
        : topEpisode != null
            ? '${topEpisode.podcastTitle} · Episode'
            : topCreator!.handle;
    final coverId =
        topPodcast?.cover ?? (topCreator?.avatar ?? '');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Top Results'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: SurfaceCard(
              onTap: () =>
                  topPodcast != null ? _openPodcast(topPodcast.id) : null,
              color: isDark ? AppColors.darkSurfaceSoft : null,
              shadow: AppShadows.cardRaised,
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Row(
                children: [
                  Cover(photoId: coverId, size: 56, radius: AppRadius.m),
                  const SizedBox(width: AppSpacing.mPlus),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.lightTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
                  const Icon(
                    Icons.play_circle_outline_rounded,
                    color: AppColors.eco,
                    size: 32,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchPodcasts(DiscoverSearchResults r, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Podcasts'),
          HorizontalScroll(
            children: [
              for (final p in r.podcasts)
                PodcastSearchCard(
                  title: p.title,
                  creator: p.creator,
                  cover: p.cover,
                  isDark: isDark,
                  onTap: () => _openPodcast(p.id),
                ),
            ],
          ),
          if (r.podcasts.length >= 6) ...[
            const SizedBox(height: AppSpacing.m),
            Center(
              child: _searchLoadingMore
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton(
                      onPressed: _loadMoreSearch,
                      child: const Text('Load more podcasts'),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchEpisodes(DiscoverSearchResults r, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Episodes'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Column(
              children: [
                for (final e in r.episodes) ...[
                  _EpisodeRow(
                    hit: e,
                    isDark: isDark,
                    onTap: () => _openEpisode(e.podcastId),
                  ),
                  if (e != r.episodes.last)
                    const SizedBox(height: AppSpacing.m),
                ],
              ],
            ),
          ),
          if (r.episodes.length >= 6) ...[
            const SizedBox(height: AppSpacing.m),
            Center(
              child: _searchLoadingMore
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton(
                      onPressed: () => _loadMoreSection('episodes'),
                      child: const Text('Load more episodes'),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchCreators(DiscoverSearchResults r, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Creators'),
          HorizontalScroll(
            children: [
              for (final c in r.creators)
                _SearchCreatorCard(
                  creator: c,
                  isDark: isDark,
                  onTap: () => _openCreator(c),
                ),
            ],
          ),
          if (r.creators.length >= 6) ...[
            const SizedBox(height: AppSpacing.m),
            Center(
              child: _searchLoadingMore
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton(
                      onPressed: () => _loadMoreSection('creators'),
                      child: const Text('Load more creators'),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchHashtags(DiscoverSearchResults r, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Hashtags'),
          HorizontalScroll(
            children: [
              for (final h in r.hashtags)
                _HashtagPill(
                  tag: h.tag,
                  usage: h.usageCount,
                  isDark: isDark,
                  onTap: () => _selectHashtag(h.tag),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchCategories(DiscoverSearchResults r, bool isDark) {
    if (r.categories.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Categories'),
          HorizontalScroll(
            children: [
              for (final c in r.categories)
                _CategoryChip(
                  label: c.name,
                  color: c.color,
                  count: null,
                  selected: false,
                  isDark: isDark,
                  onTap: () {
                    setState(() {
                      _gridMode = 'filtered';
                      _activeCategory = c.name;
                      _clearSearchState();
                    });
                    _loadGrid(reset: true);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Sprint 12: suggestions / saved / trending ───────────────────────

  /// Type-ahead suggestions shown while the first search commit loads.
  Widget _buildSuggestions(bool isDark) {
    final query = _searchController.text.trim();
    if (query.isEmpty) return const SizedBox.shrink();
    final suggestions = ref.watch(searchSuggestionsProvider(query)).value;
    if (suggestions == null || suggestions.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Suggestions'),
          const SizedBox(height: AppSpacing.m),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Column(
              children: [
                for (final q in suggestions.recent)
                  _SuggestionTile(
                    icon: Icons.history_rounded,
                    title: q,
                    isDark: isDark,
                    onTap: () => _runSuggestion(q),
                  ),
                for (final t in suggestions.trending)
                  _SuggestionTile(
                    icon: Icons.local_fire_department_rounded,
                    title: t.query,
                    subtitle: '${t.searchCount} searches',
                    isDark: isDark,
                    onTap: () => _runSuggestion(t.query),
                  ),
                for (final p in suggestions.podcasts)
                  _SuggestionTile(
                    icon: Icons.podcasts_rounded,
                    title: p.title,
                    subtitle: p.creatorName,
                    isDark: isDark,
                    onTap: () => _runSuggestion(p.title),
                  ),
                for (final c in suggestions.creators)
                  _SuggestionTile(
                    icon: Icons.person_rounded,
                    title: c.name,
                    subtitle: c.handle,
                    isDark: isDark,
                    onTap: () => _runSuggestion(c.name),
                  ),
                for (final h in suggestions.hashtags)
                  _SuggestionTile(
                    icon: Icons.tag_rounded,
                    title: '#${h.tag}',
                    subtitle: '${h.usageCount} posts',
                    isDark: isDark,
                    onTap: () => _runSuggestion(h.tag),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Commits a tapped suggestion into the search field + backend search.
  void _runSuggestion(String query) {
    _searchController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    _commitSearch(query);
    _onSearchChanged(query);
  }

  /// Live rooms matching the query (searched in the same RPC).
  Widget _buildSearchLiveRooms(DiscoverSearchResults r, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Live Now'),
          HorizontalScroll(
            children: [
              for (final room in r.liveRooms)
                _LiveRoomSearchCard(
                  room: room,
                  isDark: isDark,
                  onTap: () => _openLiveRoom(room),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Saved searches (owner-only) — tap to re-run, × to delete.
  Widget _buildSavedSearches(bool isDark) {
    final saved = ref.watch(savedSearchesProvider).value;
    if (saved == null || saved.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Saved Searches'),
          const SizedBox(height: AppSpacing.m),
          HorizontalScroll(
            children: [
              for (final s in saved)
                _SavedSearchChip(
                  search: s,
                  isDark: isDark,
                  onTap: () {
                    _searchController.value = TextEditingValue(
                      text: s.query,
                      selection: TextSelection.collapsed(
                        offset: s.query.length,
                      ),
                    );
                    _commitSearch(s.query);
                    _onSearchChanged(s.query);
                  },
                  onRename: () => _renameSavedSearch(s),
                  onDelete: () =>
                      ref.read(savedSearchesProvider.notifier).remove(s.query),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Trending searches within the rolling 24h window.
  Widget _buildTrendingSearches(bool isDark) {
    final trending = ref.watch(trendingSearchesProvider).value;
    if (trending == null || trending.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Trending Searches'),
          const SizedBox(height: AppSpacing.m),
          HorizontalScroll(
            children: [
              for (final t in trending)
                _TrendingSearchPill(
                  search: t,
                  isDark: isDark,
                  onTap: () {
                    _searchController.value = TextEditingValue(
                      text: t.query,
                      selection: TextSelection.collapsed(offset: t.query.length),
                    );
                    _commitSearch(t.query);
                    _onSearchChanged(t.query);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Trending live rooms (realtime popularity) with skeleton / empty / retry.
  Widget _buildTrendingLive(bool isDark) {
    final trendingAsync = ref.watch(trendingProvider);
    final rooms =
        trendingAsync.value?.liveRooms ?? const <DiscoverLiveRoom>[];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Trending Live'),
          // A failed provider rebuild surfaces as AsyncLoading-with-error
          // (Riverpod retains the last error while refetching) — the error
          // state must win over the loading skeleton or the section would
          // pulse forever.
          if (trendingAsync.hasError)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: _SectionNote(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load trending',
                subtitle: 'Check your connection and try again.',
                onRetry: () => ref.invalidate(trendingProvider),
                isDark: isDark,
              ),
            )
          else if (trendingAsync.isLoading)
            const _HorizontalSkeleton()
          else if (rooms.isEmpty)
            const SizedBox.shrink()
          else
            HorizontalScroll(
              children: [
                for (final room in rooms)
                  _LiveRoomSearchCard(
                    room: room,
                    isDark: isDark,
                    onTap: () => _openLiveRoom(room),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  // ── Browse mode sections ──────────────────────────────────────────

  /// Persistent recent searches with per-item delete + clear-all.
  Widget _buildRecentSearches(bool isDark) {
    final history = ref.watch(searchHistoryProvider).value ?? const [];
    if (history.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent Searches',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleS,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => ref.read(searchHistoryProvider.notifier).clear(),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    child: Text(
                      'Clear all',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w600,
                        color: AppColors.eco,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          HorizontalScroll(
            children: [
              for (final entry in history)
                _RecentSearchChip(
                  query: entry.query,
                  isPinned: entry.isPinned,
                  isDark: isDark,
                  onTap: () {
                    _searchController.value = TextEditingValue(
                      text: entry.query,
                      selection: TextSelection.collapsed(
                        offset: entry.query.length,
                      ),
                    );
                    _commitSearch(entry.query);
                    _onSearchChanged(entry.query);
                  },
                  onTogglePin: () => ref
                      .read(searchHistoryProvider.notifier)
                      .setPinned(entry.query, pinned: !entry.isPinned),
                  onDelete: () =>
                      ref.read(searchHistoryProvider.notifier).remove(entry.query),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Trending topics from the DB hashtags table (usage + trend score).
  Widget _buildTrendingTopics(bool isDark) {
    final hashtags = ref.watch(trendingHashtagsProvider).value;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Trending Topics'),
          if (hashtags == null)
            const _HorizontalSkeleton()
          else if (hashtags.isEmpty)
            const SizedBox.shrink()
          else
            HorizontalScroll(
              children: [
                for (final h in hashtags)
                  _HashtagPill(
                    tag: h.tag,
                    usage: h.usageCount,
                    isDark: isDark,
                    onTap: () => _selectHashtag(h.tag),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Backend-driven categories with live podcast counts. Tapping filters
  /// the grid (category page → filtered Discover).
  Widget _buildCategoryChips(bool isDark) {
    final categories = ref.watch(discoverCategoriesProvider).value;
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xxl,
        ),
        child: categories == null
            ? Row(
                children: [
                  for (var i = 0; i < 5; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.s),
                      child: Container(
                        width: 96,
                        height: 34,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(AppRadius.circle),
                        ),
                      ),
                    ),
                ],
              )
            : Row(
                children: [
                  _CategoryChip(
                    label: 'All',
                    color: null,
                    count: null,
                    selected: _activeCategory == null,
                    isDark: isDark,
                    onTap: () {
                      setState(() {
                        _activeCategory = null;
                        _gridMode = 'shelf';
                      });
                      _loadGrid(reset: true);
                    },
                  ),
                  const SizedBox(width: AppSpacing.s),
                  for (final c in categories) ...[
                    _CategoryChip(
                      label: c.name,
                      color: c.color,
                      count: c.podcastCount,
                      selected: _activeCategory == c.name,
                      isDark: isDark,
                      onTap: () {
                        setState(() {
                          _activeCategory = c.name;
                          _gridMode = 'filtered';
                        });
                        _loadGrid(reset: true);
                      },
                    ),
                    if (c != categories.last)
                      const SizedBox(width: AppSpacing.s),
                  ],
                ],
              ),
      ),
    );
  }

  /// Backend-configurable featured collections (Editor Picks, Trending This
  /// Week, New Releases, Most Shared, category picks).
  Widget _buildFeaturedCollections(bool isDark) {
    final collections = ref.watch(featuredCollectionsProvider).value;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Featured Collections'),
          if (collections == null)
            const _HorizontalSkeleton(tall: true)
          else if (collections.isEmpty)
            const SizedBox.shrink()
          else
            HorizontalScroll(
              children: [
                for (final c in collections)
                  _CollectionCard(
                    collection: c,
                    isDark: isDark,
                    onTap: () {
                      switch (c.collectionType) {
                        case 'new_releases':
                          setState(() {
                            _gridMode = 'shelf';
                            _shelf = 'newest';
                            _activeCategory = null;
                            _filters = const DiscoverFilters();
                          });
                        case 'editor_picks':
                          setState(() {
                            _gridMode = 'shelf';
                            _shelf = 'editors';
                            _activeCategory = null;
                            _filters = const DiscoverFilters();
                          });
                        case 'most_shared':
                          setState(() {
                            _gridMode = 'shelf';
                            _shelf = 'popular';
                            _activeCategory = null;
                            _filters = const DiscoverFilters();
                          });
                        case 'category':
                          setState(() {
                            _gridMode = 'filtered';
                            _activeCategory = c.category;
                            _filters = const DiscoverFilters();
                          });
                        default:
                          setState(() {
                            _gridMode = 'shelf';
                            _shelf = 'trending';
                            _activeCategory = null;
                            _filters = const DiscoverFilters();
                          });
                      }
                      _loadGrid(reset: true);
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Discovery shelf selector: Newest / Trending / Recommended / Popular /
  /// Editor's Choice.
  Widget _buildShelfSelector(bool isDark) {
    final shelves = [
      ('trending', 'Trending'),
      ('newest', 'Newest'),
      ('popular', 'Popular'),
      ('editors', "Editor's Choice"),
      ('recommended', 'For You'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.m),
      child: SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: Row(
            children: [
              for (final (key, label) in shelves) ...[
                _ShelfChip(
                  label: label,
                  selected: _gridMode == 'shelf' && _shelf == key,
                  isDark: isDark,
                  onTap: () {
                    setState(() {
                      _gridMode = 'shelf';
                      _shelf = key;
                      _activeCategory = null;
                      _filters = const DiscoverFilters();
                    });
                    _loadGrid(reset: true);
                  },
                ),
                if (key != shelves.last.$1)
                  const SizedBox(width: AppSpacing.s),
              ],
              const SizedBox(width: AppSpacing.s),
              _ShelfChip(
                label: 'Filter',
                icon: Icons.tune_rounded,
                selected: _gridMode == 'filtered' && !_filtersActive &&
                    _activeCategory == null,
                isDark: isDark,
                accent: true,
                onTap: _openFilterSheet,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Filter sheet (combinable filters) ─────────────────────────────

  Future<void> _openFilterSheet() async {
    final categories =
        ref.read(discoverCategoriesProvider).value ?? const <DiscoverCategory>[];
    final languages =
        ref.read(discoverLanguagesProvider).value ?? const <String>[];
    final creators =
        ref.read(discoverCreatorsProvider).value ?? const <Creator>[];

    final result = await showModalBottomSheet<DiscoverFilters>(
      // The shell keeps each tab in its own branch Navigator, so a sheet
      // must go on the ROOT navigator or the FloatingNav would overlap it.
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(
        initial: _filters,
        category: _activeCategory,
        categories: categories,
        languages: languages,
        creators: creators,
        isDark: Theme.of(context).brightness == Brightness.dark,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _filters = result;
      _activeCategory = result.category;
      _gridMode = 'filtered';
    });
    _loadGrid(reset: true);
  }

  // ── Grid ──────────────────────────────────────────────────────────

  Widget _buildGrid(bool isDark) {
    final title = switch (_gridMode) {
      'filtered' when _activeCategory != null => _activeCategory!,
      'filtered' when _filtersActive => 'Filtered',
      'shelf' => switch (_shelf) {
          'newest' => 'New Releases',
          'popular' => 'Most Popular',
          'editors' => "Editor's Choice",
          'recommended' => 'Recommended For You',
          _ => 'Trending Podcasts',
        },
      _ => 'All Podcasts',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              children: [
                Expanded(
                  child: SectionHeader(
                    title: title,
                    // When the Clear chip is shown the grid is already in
                    // filtered mode — the chip is the affordance, so don't
                    // also render a "See All" that can overflow the row.
                    onSeeAll: null,
                  ),
                ),
                if (_gridMode == 'filtered' && _filtersActive)
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _filters = const DiscoverFilters();
                        _activeCategory = null;
                        _gridMode = 'shelf';
                      });
                      _loadGrid(reset: true);
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      child: Text(
                        'Clear (${_filters.activeCount})',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          fontWeight: FontWeight.w600,
                          color: AppColors.eco,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          if (_gridError)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: _SectionNote(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load podcasts',
                subtitle: 'Check your connection and try again.',
                onRetry: () => _loadGrid(reset: true),
                isDark: isDark,
              ),
            )
          else if (_gridPodcasts.isEmpty && _gridLoaded)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: _SectionNote(
                icon: Icons.radio_button_checked_rounded,
                title: 'Nothing here yet',
                subtitle: 'Try a different category or clear your filters',
                onRetry: () => _loadGrid(reset: true),
                isDark: isDark,
              ),
            )
          else if (_gridPodcasts.isEmpty)
            _SkeletonGrid(pulse: _pulse, isDark: isDark)
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                children: [
                  for (var row = 0;
                      row < ((_gridPodcasts.length + 1) ~/ 2);
                      row++) ...[
                    if (row > 0) const SizedBox(height: AppSpacing.mPlus),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var col = 0; col < 2; col++) ...[
                          if (col > 0)
                            const SizedBox(width: AppSpacing.mPlus),
                          Expanded(
                            child: (row * 2 + col) < _gridPodcasts.length
                                ? _GridCell(
                                    podcast: _gridPodcasts[row * 2 + col],
                                    isDark: isDark,
                                    onTap: () => _openPodcast(
                                      _gridPodcasts[row * 2 + col].id,
                                    ),
                                  )
                                : const SizedBox(),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (_gridLoadingMore)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.l),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── Popular creators (real ranking) ───────────────────────────────

  Widget _buildCreators(bool isDark) {
    final creators = ref.watch(discoverCreatorsProvider).value;
    return KeyedSubtree(
      key: _creatorsSectionKey,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.section),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(title: 'Popular Creators', onSeeAll: _noop),
            if (creators == null)
              const _HorizontalSkeleton()
            else if (creators.isEmpty)
              const SizedBox.shrink()
            else
              HorizontalScroll(
                children: [
                  for (final creator in creators)
                    _CreatorCard(
                      creator: creator,
                      followed: _followedCreators.contains(creator.id),
                      isDark: isDark,
                      onTap: () => _openCreator(creator),
                      onFollow: () => _toggleFollow(creator.id),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static void _noop() {}
}

// ═══════════════════════════════════════════════════════════════════
// Recent search chip (delete one / tap to re-search)
// ═══════════════════════════════════════════════════════════════════
class _RecentSearchChip extends StatelessWidget {
  const _RecentSearchChip({
    required this.query,
    required this.isPinned,
    required this.isDark,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
  });

  final String query;
  final bool isPinned;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final muted =
        AppColors.textSecondary;
    return Container(
      margin: const EdgeInsets.only(right: AppSpacing.s),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.circle),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.09)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(left: 14, top: 8, bottom: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history_rounded, size: 14, color: muted),
                  const SizedBox(width: 6),
                  Text(
                    query,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w500,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            key: ValueKey('pin-search-$query'),
            onTap: onTogglePin,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Icon(
                isPinned
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
                size: 14,
                color: isPinned
                    ? AppColors.eco
                    : muted.withValues(alpha: 0.8),
              ),
            ),
          ),
          GestureDetector(
            key: ValueKey('delete-search-$query'),
            onTap: onDelete,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: muted.withValues(alpha: 0.8),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Type-ahead suggestion tile (Sprint 12)
// ═══════════════════════════════════════════════════════════════════
class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({
    required this.icon,
    required this.title,
    required this.isDark,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted =
        AppColors.textSecondary;
    final primary =
        AppColors.textPrimary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.s),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.mPlus,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.eco.withValues(alpha: 0x14 / 255),
              ),
              child: Icon(icon, size: 16, color: AppColors.eco),
            ),
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w600,
                      color: primary,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        color: muted,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded, size: 12, color: muted),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Live-room card for search + trending sections (Sprint 12)
// ═══════════════════════════════════════════════════════════════════
class _LiveRoomSearchCard extends StatelessWidget {
  const _LiveRoomSearchCard({
    required this.room,
    required this.isDark,
    required this.onTap,
  });

  final DiscoverLiveRoom room;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted =
        AppColors.textSecondary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 210,
        margin: const EdgeInsets.only(right: AppSpacing.mPlus),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.group),
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.lightSurface,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.05),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.coral,
                    borderRadius: BorderRadius.circular(AppRadius.s),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    room.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      fontWeight: FontWeight.w600,
                      color: AppColors.eco,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sPlus),
            Text(
              room.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w800,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            Row(
              children: [
                Avatar(photoId: room.hostAvatar, size: 26),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Text(
                    room.hostName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: muted,
                    ),
                  ),
                ),
                Icon(Icons.headphones_rounded, size: 14, color: muted),
                const SizedBox(width: 4),
                Text(
                  room.listenersLabel,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Saved-search chip (Sprint 12) — tap re-runs, × deletes
// ═══════════════════════════════════════════════════════════════════
class _SavedSearchChip extends StatelessWidget {
  const _SavedSearchChip({
    required this.search,
    required this.isDark,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final SavedSearch search;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final muted =
        AppColors.textSecondary;
    return Container(
      margin: const EdgeInsets.only(right: AppSpacing.s),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.circle),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.09)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(left: 14, top: 8, bottom: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bookmark_rounded, size: 14, color: AppColors.eco),
                  const SizedBox(width: 6),
                  Text(
                    search.title,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            key: ValueKey('rename-saved-${search.query}'),
            onTap: onRename,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Icon(
                Icons.edit_rounded,
                size: 14,
                color: muted.withValues(alpha: 0.8),
              ),
            ),
          ),
          GestureDetector(
            key: ValueKey('delete-saved-${search.query}'),
            onTap: onDelete,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: muted.withValues(alpha: 0.8),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Trending-search pill (Sprint 12, rolling 24h window)
// ═══════════════════════════════════════════════════════════════════
class _TrendingSearchPill extends StatelessWidget {
  const _TrendingSearchPill({
    required this.search,
    required this.isDark,
    required this.onTap,
  });

  final TrendingSearch search;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted =
        AppColors.textSecondary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(right: AppSpacing.s),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : AppColors.eco.withValues(alpha: 0x0F / 255),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.09)
                : AppColors.eco.withValues(alpha: 0x2E / 255),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_fire_department_rounded,
              size: 14,
              color: AppColors.coral,
            ),
            const SizedBox(width: 6),
            Text(
              search.query,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${search.searchCount}',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Voice-search foundation sheet (Sprint 12)
// ═══════════════════════════════════════════════════════════════════
class _VoiceSearchSheet extends StatelessWidget {
  const _VoiceSearchSheet();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = AppColors.surface;
    final muted =
        AppColors.textSecondary;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: background,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.group),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.m,
          AppSpacing.xl,
          AppSpacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: muted.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.eco.withValues(alpha: 0x18 / 255),
              ),
              child: const Icon(Icons.mic_rounded, size: 30, color: AppColors.eco),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              'Voice Search',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.titleS,
                fontWeight: FontWeight.w800,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            Text(
              'Voice search is on its way. The foundation is in place — tap a '
              'trending or recent search below, or type to search podcasts, '
              'episodes, creators, live rooms and topics.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.eco,
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text(
                'Got it',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Hashtag pill with usage count
// ═══════════════════════════════════════════════════════════════════
class _HashtagPill extends StatelessWidget {
  const _HashtagPill({
    required this.tag,
    required this.usage,
    required this.isDark,
    required this.onTap,
  });

  final String tag;
  final int usage;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(right: AppSpacing.s),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : AppColors.eco.withValues(alpha: 0x12 / 255),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.09)
                : AppColors.eco.withValues(alpha: 0x30 / 255),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '#$tag',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w600,
                color: AppColors.eco,
              ),
            ),
            if (usage > 0)
              Text(
                '$usage posts',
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
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Category pill (backend category with count + color)
// ═══════════════════════════════════════════════════════════════════
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.color,
    required this.count,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final Color? color;
  final int? count;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AppColors.eco;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: isDark ? 0.28 : 0.16)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.7)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (color != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? accent
                    : (isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Text(
                '$count',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Shelf chip (Newest / Trending / Popular / Editor's Choice / For You)
// ═══════════════════════════════════════════════════════════════════
class _ShelfChip extends StatelessWidget {
  const _ShelfChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
    this.icon,
    this.accent = false,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;
  final IconData? icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final fg = accent
        ? AppColors.eco
        : (AppColors.textPrimary);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? (accent
                    ? AppColors.eco.withValues(alpha: isDark ? 0.28 : 0.14)
                    : isDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : Colors.black.withValues(alpha: 0.06))
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.03)),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: selected
                ? (accent
                      ? AppColors.eco.withValues(alpha: 0.7)
                      : isDark
                          ? Colors.white.withValues(alpha: 0.25)
                          : Colors.black.withValues(alpha: 0.18))
                : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.05)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Featured collection card (backend-driven)
// ═══════════════════════════════════════════════════════════════════
class _CollectionCard extends StatelessWidget {
  const _CollectionCard({
    required this.collection,
    required this.isDark,
    required this.onTap,
  });

  final FeaturedCollection collection;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cover = collection.podcasts.isNotEmpty
        ? collection.podcasts.first.cover
        : null;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 240,
        height: 150,
        margin: const EdgeInsets.only(right: AppSpacing.mPlus),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.group),
          boxShadow: isDark ? null : AppShadows.cardRaised,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.group),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cover != null && cover.isNotEmpty)
                AppNetworkImage(
                  url:
                      'https://images.unsplash.com/photo-$cover?w=480&h=280&fit=crop&auto=format',
                )
              else
                ColoredBox(color: collection.accent),
              const DecoratedBox(
                decoration: BoxDecoration(gradient: AppGradients.cardScrim),
              ),
              // ── Accent label ─────────────────────────────────
              Positioned(
                top: AppSpacing.m,
                left: AppSpacing.m,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sPlus,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: collection.accent,
                    borderRadius: BorderRadius.circular(AppRadius.s),
                  ),
                  child: Text(
                    'COLLECTION',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w700,
                      letterSpacing: AppTypography.trackingWide,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              // ── Title + description ─────────────────────────
              Positioned(
                left: AppSpacing.mPlus,
                right: AppSpacing.mPlus,
                bottom: AppSpacing.mPlus,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      collection.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        shadows: const [
                          Shadow(
                            color: Color(0x80000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      collection.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w500,
                        color: AppColors.onImageSecondary,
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

// ═══════════════════════════════════════════════════════════════════
// Podcast search result card
// ═══════════════════════════════════════════════════════════════════
class PodcastSearchCard extends StatelessWidget {
  const PodcastSearchCard({
    super.key,
    required this.title,
    required this.creator,
    required this.cover,
    required this.isDark,
    required this.onTap,
  });

  final String title;
  final String creator;
  final String cover;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 150,
        margin: const EdgeInsets.only(right: AppSpacing.mPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.l),
              child: SizedBox(
                width: 150,
                height: 150,
                child: AppNetworkImage(
                  url:
                      'https://images.unsplash.com/photo-$cover?w=300&h=300&fit=crop&auto=format',
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sPlus),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              creator,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Episode search result row
// ═══════════════════════════════════════════════════════════════════
class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    required this.hit,
    required this.isDark,
    required this.onTap,
  });

  final EpisodeHit hit;
  final bool isDark;
  final VoidCallback onTap;

  String get _duration {
    if (hit.durationSeconds <= 0) return '—';
    final m = hit.durationSeconds ~/ 60;
    if (m >= 60) {
      final h = m ~/ 60;
      final rem = m % 60;
      return rem == 0 ? '${h}h' : '${h}h ${rem}m';
    }
    return '$m min';
  }

  @override
  Widget build(BuildContext context) {
    final titleColor =
        AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return SurfaceCard(
      onTap: onTap,
      color: isDark ? AppColors.darkSurfaceSoft : null,
      shadow: AppShadows.cardRaised,
      padding: const EdgeInsets.all(AppSpacing.m),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.eco.withValues(alpha: 0x12 / 255),
            ),
            child: const Icon(
              Icons.graphic_eq_rounded,
              color: AppColors.eco,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSpacing.mPlus),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hit.title,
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
                  '${hit.podcastTitle} · $_duration',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.m),
          const Icon(
            Icons.play_circle_outline_rounded,
            color: AppColors.eco,
            size: 28,
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Creator search result card
// ═══════════════════════════════════════════════════════════════════
class _SearchCreatorCard extends StatelessWidget {
  const _SearchCreatorCard({
    required this.creator,
    required this.isDark,
    required this.onTap,
  });

  final Creator creator;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 132,
        margin: const EdgeInsets.only(right: AppSpacing.mPlus),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Avatar(photoId: creator.avatar, size: 72, ring: true),
                if (creator.verified)
                  const Positioned(
                    right: -2,
                    bottom: -2,
                    child: Icon(
                      Icons.verified_rounded,
                      color: AppColors.eco,
                      size: AppIconSizes.verified,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              creator.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              creator.handle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Creator card with follow micro-interaction (browse section)
// ═══════════════════════════════════════════════════════════════════
class _CreatorCard extends StatelessWidget {
  const _CreatorCard({
    required this.creator,
    required this.followed,
    required this.isDark,
    required this.onTap,
    required this.onFollow,
  });

  final Creator creator;
  final bool followed;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onFollow;

  @override
  Widget build(BuildContext context) {
    final nameColor =
        AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return SizedBox(
      width: 160,
      child: SurfaceCard(
        onTap: onTap,
        shadow: AppShadows.cardRaised,
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Avatar(photoId: creator.avatar, size: 48, ring: true),
                    if (creator.verified)
                      const Positioned(
                        right: -2,
                        bottom: -2,
                        child: Icon(
                          Icons.verified_rounded,
                          color: AppColors.eco,
                          size: AppIconSizes.verified,
                        ),
                      ),
                  ],
                ),
                const Spacer(),
              ],
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              creator.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w700,
                color: nameColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${creator.handle} · ${creator.followers}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w500,
                color: muted,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            SizedBox(
              width: double.infinity,
              child: _FollowButton(followed: followed, onTap: onFollow),
            ),
          ],
        ),
      ),
    );
  }
}

class _FollowButton extends StatelessWidget {
  const _FollowButton({required this.followed, required this.onTap});

  final bool followed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        curve: AppAnimations.springOut,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
        decoration: BoxDecoration(
          gradient: followed ? AppGradients.primary : null,
          color: followed
              ? null
              : AppColors.eco.withValues(alpha: 0x12 / 255),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: followed
              ? null
              : Border.all(
                  color: AppColors.eco.withValues(alpha: 0x25 / 255),
                ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (followed) ...[
              const Icon(Icons.check_rounded, size: 14, color: Colors.white),
              const SizedBox(width: AppSpacing.xxs),
            ],
            Text(
              followed ? 'Following' : 'Follow',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                fontWeight: FontWeight.w700,
                color: followed ? Colors.white : AppColors.eco,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Podcast grid cell (2-column grid card)
// ═══════════════════════════════════════════════════════════════════
class _GridCell extends StatelessWidget {
  const _GridCell({
    required this.podcast,
    required this.isDark,
    required this.onTap,
  });

  final Podcast podcast;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final titleColor =
        AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.l),
            child: SizedBox(
              height: 140,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppNetworkImage(
                    url:
                        'https://images.unsplash.com/photo-${podcast.cover}?w=300&h=280&fit=crop&auto=format',
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(gradient: AppGradients.gridScrim),
                  ),
                  if (podcast.isLive)
                    const Positioned(
                      top: 8,
                      left: 8,
                      child: LiveBadge(),
                    ),
                  Positioned(
                    right: AppSpacing.s,
                    bottom: AppSpacing.s,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.playCircleWhite,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: AppColors.eco,
                        size: AppIconSizes.playInline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sPlus),
          Text(
            podcast.title,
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
            '${podcast.creator} · ${podcast.duration}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Filter bottom sheet (combinable filters)
// ═══════════════════════════════════════════════════════════════════
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.category,
    required this.categories,
    required this.languages,
    required this.creators,
    required this.isDark,
  });

  final DiscoverFilters initial;
  final String? category;
  final List<DiscoverCategory> categories;
  final List<String> languages;
  final List<Creator> creators;
  final bool isDark;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? _category;
  late String? _language;
  late String? _creatorName;
  late int? _minMinutes;
  late int? _maxMinutes;
  late DateTime? _from;
  late DateTime? _to;
  late DiscoverSort _sort;
  late int _datePresetDays;

  static const List<(int?, int?, String)> _durationPresets = [
    (null, null, 'Any length'),
    (null, 15, 'Under 15 min'),
    (15, 30, '15–30 min'),
    (30, 60, '30–60 min'),
    (60, null, 'Over 60 min'),
  ];

  /// 0 = any time, then days-ago windows.
  static const List<(int, String)> _datePresets = [
    (0, 'Any time'),
    (7, 'Past week'),
    (30, 'Past month'),
    (365, 'Past year'),
  ];

  @override
  void initState() {
    super.initState();
    _category = widget.category;
    _language = widget.initial.language;
    _creatorName = widget.initial.creatorName;
    _minMinutes = widget.initial.minMinutes;
    _maxMinutes = widget.initial.maxMinutes;
    _sort = widget.initial.sort;
    _from = widget.initial.from;
    _to = widget.initial.to;
    _datePresetDays = _presetFor(_from, _to);
  }

  /// Maps a from/to range back onto the preset list (0 = any time).
  int _presetFor(DateTime? from, DateTime? to) {
    if (from == null) return 0;
    final days = DateTime.now().difference(from).inDays;
    for (final (d, _) in _datePresets) {
      if (d > 0 && days >= d - 1 && days <= d + 1) return d;
    }
    return 0;
  }

  bool get _hasChanges =>
      _category != widget.category ||
      _language != widget.initial.language ||
      _creatorName != widget.initial.creatorName ||
      _minMinutes != widget.initial.minMinutes ||
      _maxMinutes != widget.initial.maxMinutes ||
      _from != widget.initial.from ||
      _to != widget.initial.to ||
      _sort != widget.initial.sort;

  void _apply() {
    Navigator.of(context).pop(DiscoverFilters(
      category: _category,
      language: _language,
      creatorName: _creatorName,
      minMinutes: _minMinutes,
      maxMinutes: _maxMinutes,
      from: _from,
      to: _to,
      sort: _sort,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final titleColor =
        AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;
    final surface = AppColors.surface;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.m,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: muted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.mPlus),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Filters',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.titleM,
                        fontWeight: FontWeight.w800,
                        color: titleColor,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _category = null;
                        _language = null;
                        _creatorName = null;
                        _minMinutes = null;
                        _maxMinutes = null;
                        _from = null;
                        _to = null;
                        _sort = DiscoverSort.popular;
                        _datePresetDays = 0;
                      });
                    },
                    child: const Text('Reset'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.m),

              // ── Category ──────────────────────────────────
              Text(
                'Category',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              _wrapChips(
                [
                  _optionChip('All', _category == null, () {
                    setState(() => _category = null);
                  }),
                  for (final c in widget.categories)
                    _optionChip(c.name, _category == c.name, () {
                      setState(() => _category = c.name);
                    }, color: c.color),
                ],
              ),
              const SizedBox(height: AppSpacing.l),

              // ── Language ──────────────────────────────────
              Text(
                'Language',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              if (widget.languages.isEmpty)
                Text(
                  'No language filters available',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: muted,
                  ),
                )
              else
                _wrapChips([
                  _optionChip('Any', _language == null, () {
                    setState(() => _language = null);
                  }),
                  for (final l in widget.languages)
                    _optionChip(l, _language == l, () {
                      setState(() => _language = l);
                    }),
                ]),
              const SizedBox(height: AppSpacing.l),

              // ── Duration ──────────────────────────────────
              Text(
                'Duration',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              _wrapChips([
                for (final (min, max, label) in _durationPresets)
                  _optionChip(
                    label,
                    _minMinutes == min && _maxMinutes == max,
                    () => setState(() {
                      _minMinutes = min;
                      _maxMinutes = max;
                    }),
                  ),
              ]),
              const SizedBox(height: AppSpacing.l),

              // ── Date ─────────────────────────────────────
              Text(
                'Release Date',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              _wrapChips([
                for (final (days, label) in _datePresets)
                  _optionChip(
                    label,
                    _datePresetDays == days,
                    () => setState(() {
                      _datePresetDays = days;
                      _from = days > 0 ? _daysAgo(days) : null;
                      _to = null;
                    }),
                  ),
              ]),
              const SizedBox(height: AppSpacing.l),

              // ── Creator ──────────────────────────────────
              if (widget.creators.isNotEmpty) ...[
                Text(
                  'Creator',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                _wrapChips([
                  _optionChip('Any creator', _creatorName == null, () {
                    setState(() => _creatorName = null);
                  }),
                  for (final c in widget.creators.take(8))
                    _optionChip(c.name, _creatorName == c.name, () {
                      setState(() => _creatorName = c.name);
                    }),
                ]),
                const SizedBox(height: AppSpacing.l),
              ],

              // ── Sort ─────────────────────────────────────
              Text(
                'Sort by',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              _wrapChips([
                _optionChip('Popularity', _sort == DiscoverSort.popular, () {
                  setState(() => _sort = DiscoverSort.popular);
                }),
                _optionChip('Newest', _sort == DiscoverSort.newest, () {
                  setState(() => _sort = DiscoverSort.newest);
                }),
                _optionChip('Oldest', _sort == DiscoverSort.oldest, () {
                  setState(() => _sort = DiscoverSort.oldest);
                }),
              ]),
              const SizedBox(height: AppSpacing.xl),

              // ── Apply ────────────────────────────────────
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _apply,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.eco,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.l),
                    ),
                  ),
                  child: Text(
                    _hasChanges ? 'Apply Filters' : 'Close',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  DateTime? _daysAgo(int days) =>
      DateTime.now().subtract(Duration(days: days)).toUtc();

  Widget _optionChip(
    String label,
    bool selected,
    VoidCallback onTap, {
    Color? color,
  }) {
    final accent = color ?? AppColors.eco;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: widget.isDark ? 0.28 : 0.14)
              : (widget.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.7)
                : (widget.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.cardTitle,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? accent
                : (widget.isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary),
          ),
        ),
      ),
    );
  }

  Widget _wrapChips(List<Widget> chips) {
    return Wrap(
      spacing: AppSpacing.s,
      runSpacing: AppSpacing.s,
      children: chips,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Shared note / error / empty state
// ═══════════════════════════════════════════════════════════════════
class _SectionNote extends StatelessWidget {
  const _SectionNote({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isDark,
    this.onRetry,
    this.showProgress = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;
  final VoidCallback? onRetry;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final muted =
        AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxxl),
      child: Column(
        children: [
          if (showProgress)
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          else
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.eco.withValues(alpha: 0x12 / 255),
              ),
              child: Icon(icon, color: AppColors.eco, size: 24),
            ),
          const SizedBox(height: AppSpacing.m),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.mPlus),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Horizontal skeleton placeholder
// ═══════════════════════════════════════════════════════════════════
class _HorizontalSkeleton extends StatelessWidget {
  const _HorizontalSkeleton({this.tall = false});

  final bool tall;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final block = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);
    return SizedBox(
      height: tall ? 150 : 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.mPlus),
        itemBuilder: (_, _) => Container(
          width: tall ? 220 : 140,
          decoration: BoxDecoration(
            color: block,
            borderRadius: BorderRadius.circular(AppRadius.l),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Loading skeleton grid
// ═══════════════════════════════════════════════════════════════════
class _SkeletonGrid extends StatelessWidget {
  const _SkeletonGrid({required this.pulse, required this.isDark});

  final Animation<double> pulse;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final block = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.07);

    Widget cell() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FadeTransition(
              opacity: pulse,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.l),
                child: Container(height: 140, color: block),
              ),
            ),
            const SizedBox(height: AppSpacing.sPlus),
            FadeTransition(
              opacity: Tween<double>(begin: 0.5, end: 0.9).animate(pulse),
              child: Container(
                width: double.infinity,
                height: 12,
                decoration: BoxDecoration(
                  color: block,
                  borderRadius: BorderRadius.circular(AppRadius.tiny),
                ),
              ),
            ),
            const SizedBox(height: 3),
            FadeTransition(
              opacity: Tween<double>(begin: 0.35, end: 0.7).animate(pulse),
              child: Container(
                width: 72,
                height: 10,
                decoration: BoxDecoration(
                  color: block,
                  borderRadius: BorderRadius.circular(AppRadius.tiny),
                ),
              ),
            ),
          ],
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        children: [
          for (var row = 0; row < 3; row++) ...[
            if (row > 0) const SizedBox(height: AppSpacing.mPlus),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cell()),
                const SizedBox(width: AppSpacing.mPlus),
                Expanded(child: cell()),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
