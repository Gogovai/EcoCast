import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../core/widgets/skeleton.dart';
import '../data/ecocast.dart';
import '../features/discover/discover_models.dart';
import '../features/home/home_data.dart';
import '../features/live/live_room_screen.dart' show LiveRoomRouteArgs;
import '../features/podcast/podcast_data.dart';
import '../repositories/podcast_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../features/home/widgets/mini_player.dart';
import '../features/player/player_provider.dart';

/// Trending searches for the pre-search state (Sprint 12).
final _trendingSearchesProvider = FutureProvider<List<TrendingSearch>>((ref) {
  return ref.watch(podcastRepositoryProvider).getTrendingSearches(limit: 8);
});

/// The signed-in user's own search history (Sprint 12).
final _searchHistoryProvider = FutureProvider<List<SearchHistoryEntry>>((ref) {
  return ref.watch(podcastRepositoryProvider).getSearchHistory();
});

/// Search results converted exactly from the EcoCast search page, now backed
/// by the shared [PodcastRepository.discoverSearch] (podcasts / creators /
/// live rooms, typo-tolerant, backend-powered).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery});

  /// Optional query pre-filled when opened from a trend chip / category.
  final String? initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  /// Accepts an initial query via the route `extra` (e.g. tapping a trend
  /// chip or category on Discover). No fake default query is used — an empty
  /// search shows the pre-search state (history / trending), never fabricated
  /// results.
  late final TextEditingController _searchController;
  int _tabIndex = 0;
  DiscoverSearchResults _results = const DiscoverSearchResults();
  bool _loading = false;
  String? _searchError;
  Timer? _debounce;
  bool _recorded = false;

  static const _tabs = ['All Results', 'Podcasts', 'Creators', 'Live Rooms', 'Episodes'];

  @override
  void initState() {
    super.initState();
    final initial = (widget.initialQuery ?? '').trim();
    _searchController = TextEditingController(text: initial);
    if (initial.isNotEmpty) {
      Future.microtask(_search);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Runs a debounced search (300ms) against the shared repository.
  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _search);
  }

  Future<void> _search() async {
    // Hashtags are stored (and searched) without the `#` prefix in both the
    // DB (`hashtags.tag`) and mock fixtures — strip it so tapping a trend
    // chip like `#AIRevolution` actually matches the tag and its podcasts.
    var query = _searchController.text.trim();
    if (query.startsWith('#')) query = query.substring(1).trim();
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _results = const DiscoverSearchResults();
          _loading = false;
          _searchError = null;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _searchError = null;
      });
    }
    try {
      final results = await ref
          .read(podcastRepositoryProvider)
          .discoverSearch(query, limit: 6);
      if (!mounted) return;
      setState(() {
        _results = results;
        _loading = false;
      });
      // Record the search once per query so history / trending searches
      // populate (Sprint 12). Best-effort — never blocks the UI.
      if (!_recorded) {
        _recorded = true;
        try {
          await ref.read(podcastRepositoryProvider).addSearchHistory(query);
        } catch (_) {}
      }
    } catch (error, stackTrace) {
      debugPrint('[discover_search] search failed: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _searchError =
            'Search is temporarily unavailable. Check your connection and try again.';
      });
    }
  }

  bool get _showPodcasts =>
      _tabIndex == 0 || _tabIndex == 1;
  bool get _showCreators =>
      _tabIndex == 0 || _tabIndex == 2;
  bool get _showRooms => _tabIndex == 0 || _tabIndex == 3;
  bool get _showEpisodes =>
      _tabIndex == 0 || _tabIndex == 4;

  void _openPodcast(Podcast podcast) {
    context.push(AppRoutes.podcast.replaceFirst(':id', '${podcast.id}'));
  }

  void _openCreator(Creator creator) {
    context.push(
      AppRoutes.publicProfile.replaceFirst(
        ':username',
        creator.handle.replaceFirst('@', ''),
      ),
    );
  }

  void _openRoom(DiscoverLiveRoom room) {
    context.push(
      AppRoutes.liveRoom,
      extra: LiveRoomRouteArgs(room: room.toLiveRoom()),
    );
  }

  Future<void> _playEpisodeHit(EpisodeHit hit) async {
    try {
      final repository = ref.read(podcastRepositoryProvider);
      Episode? episode;
      if (hit.audioUrl != null && hit.audioUrl!.isNotEmpty) {
        episode = Episode(
          id: hit.episodeId,
          number: 0,
          title: hit.title,
          duration: _EpisodeResults._fmtDuration(hit.durationSeconds),
          date: '',
          plays: hit.plays.toString(),
          audioUrl: hit.audioUrl,
          durationSeconds: hit.durationSeconds,
          description: hit.description,
          artworkUrl: hit.artworkUrl,
        );
      } else if (hit.podcastId > 0) {
        final episodes = await repository.getEpisodes(hit.podcastId);
        episode =
            episodes.where((item) => item.id == hit.episodeId).firstOrNull;
      }

      if (!mounted) return;
      if (episode == null || episode.audioUrl == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This episode is not available to play.'),
          ),
        );
        return;
      }

      final podcast = Podcast(
        id: hit.podcastId,
        title: hit.podcastId == 0 ? 'Standalone episode' : hit.podcastTitle,
        creator: hit.creatorName.isEmpty ? 'Creator' : hit.creatorName,
        creatorAvatar: hit.creatorAvatar,
        cover: hit.artworkUrl ?? episode.artworkUrl ?? '',
        duration: episode.duration,
        category: 'Episode',
        plays: hit.plays.toString(),
        isLive: false,
        episodes: 1,
        description: hit.description ?? '',
        creatorUsername: hit.creatorUsername,
      );
      ref.read(playerProvider.notifier).start(podcast, episode);
      context.push(AppRoutes.player);
    } catch (error, stackTrace) {
      debugPrint('[discover_search] could not open episode: $error\n$stackTrace');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open this episode. Try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          maxWidth: AppResponsive.maxColumnWidth,
          child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GlassIconButton(
                            icon: Icons.chevron_left,
                            iconSize: 20,
                            color: AppColors.textSecondary,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.evergreen.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: 16),
                            const Icon(Icons.search, size: 18, color: AppColors.evergreen),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                onChanged: _onQueryChanged,
                                onSubmitted: (_) => _search(),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textPrimary,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Search',
                                  hintStyle: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textTertiary,
                                  ),
                                  border: InputBorder.none,
                                  isCollapsed: true,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () {
                                _searchController.clear();
                                _search();
                              },
                              child: Padding(
                                padding: EdgeInsets.only(right: 16),
                                child: Icon(
                                  Icons.close,
                                  size: 18,
                                  color: AppColors.textTertiary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 40,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (var i = 0; i < _tabs.length; i++) ...[
                              IntrinsicWidth(
                                child: GestureDetector(
                                  onTap: () => setState(() => _tabIndex = i),
                                  child: Column(
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        child: Text(
                                          _tabs[i],
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: i == _tabIndex
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: i == _tabIndex
                                                ? Colors.white
                                                : AppColors.textTertiary,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        height: 2,
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          color: i == _tabIndex
                                              ? AppColors.evergreen
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(2),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 24),
                            ],
                          ],
                        ),
                      ),
                      Container(height: 0.5, color: AppColors.border.withValues(alpha: 0.5)),
                    ],
                  ),
                ),
                Expanded(
                  child: _loading
                      ? ListView(
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(16),
                          children: const [
                            SkeletonListRow(),
                            SkeletonListRow(),
                            SkeletonListRow(),
                            SkeletonListRow(),
                            SkeletonListRow(),
                            SkeletonListRow(),
                          ],
                        )
                      : _searchError != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.search_off_rounded,
                                      size: 32,
                                      color: AppColors.textTertiary,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _searchError!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    TextButton.icon(
                                      onPressed: _search,
                                      icon: const Icon(Icons.refresh_rounded),
                                      label: const Text('Try again'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : _results.isEmpty && _searchController.text.isEmpty
                              ? _PreSearchPanel(
                                  onQueryTap: (query) {
                                    _searchController.text = query;
                                    _recorded = false;
                                    _search();
                                  },
                                )
                              : ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    24,
                                    20,
                                    150,
                                  ),
                                  children: [
                                    if (_showPodcasts)
                                      _PodcastResults(
                                        podcasts: _results.podcasts,
                                        onPodcastTap: _openPodcast,
                                      ),
                                    if (_showCreators)
                                      _CreatorResults(
                                        creators: _results.creators,
                                        onCreatorTap: _openCreator,
                                      ),
                                    if (_showRooms)
                                      _LiveRoomResults(
                                        rooms: _results.liveRooms,
                                        onJoin: _openRoom,
                                      ),
                                    if (_showEpisodes)
                                      _EpisodeResults(
                                        episodes: _results.episodes,
                                        onEpisodeTap: _playEpisodeHit,
                                      ),
                                  ],
                                ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: MiniPlayer(
                onOpen: () => context.push(AppRoutes.player),
                onClose: () => ref.read(playerProvider.notifier).stop(),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// Pre-search state: real search history + trending searches (Sprint 12).
/// Replaces the static “Search podcasts…” hint — history is only useful if
/// it's surfaced, and it stays empty until the user actually searches.
class _PreSearchPanel extends ConsumerWidget {
  const _PreSearchPanel({required this.onQueryTap});

  final ValueChanged<String> onQueryTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(_searchHistoryProvider).value ?? const [];
    final trending =
        ref.watch(_trendingSearchesProvider).value ?? const [];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 150),
      children: [
        if (trending.isNotEmpty) ...[          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: _SectionHeading(title: 'Trending Searches'),
          ),
          for (final t in trending) ...[            GestureDetector(
              onTap: () => onQueryTap(t.query),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.trending_up_rounded,
                      size: 16,
                      color: AppColors.evergreenBright,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t.query,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      '${t.searchCount} searches',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Divider(color: AppColors.border, height: 1),
          ],
          const SizedBox(height: 24),
        ],
        if (history.isNotEmpty) ...[          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: _SectionHeading(title: 'Recent Searches'),
          ),
          for (final h in history) ...[            GestureDetector(
              onTap: () => onQueryTap(h.query),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        h.query,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (h.isPinned)
                      const Icon(
                        Icons.push_pin_rounded,
                        size: 14,
                        color: AppColors.evergreenBright,
                      ),
                  ],
                ),
              ),
            ),
            Divider(color: AppColors.border, height: 1),
          ],
        ],
        if (history.isEmpty && trending.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Search podcasts, creators, live rooms…',
              style: TextStyle(fontSize: 13, color: AppColors.textTertiary),
            ),
          ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.action});

  final String title;
  final String? action;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: AppColors.textPrimary,
          ),
        ),
        if (action != null)
          Text(
            action!,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.evergreenBright,
            ),
          ),
      ],
    );
  }
}

class _PodcastResults extends StatelessWidget {
  const _PodcastResults({
    required this.podcasts,
    required this.onPodcastTap,
  });

  final List<Podcast> podcasts;
  final ValueChanged<Podcast> onPodcastTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: _SectionHeading(title: 'Podcasts', action: 'See all'),
        ),
        if (podcasts.isEmpty)
          Text(
            'No podcasts found.',
            style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
          )
        else
          for (final podcast in podcasts) ...[
            GestureDetector(
              onTap: () => onPodcastTap(podcast),
              child: _PodcastResult(
                imageUrl: artworkUrl(podcast.cover),
                title: podcast.title,
                meta: 'by ${podcast.creator} • ${podcast.plays} plays',
                tags: [podcast.category],
              ),
            ),
            const SizedBox(height: 16),
          ],
        const SizedBox(height: 32),
      ],
    );
  }
}

class _PodcastResult extends StatelessWidget {
  const _PodcastResult({
    required this.imageUrl,
    required this.title,
    required this.meta,
    required this.tags,
  });

  final String imageUrl;
  final String title;
  final String meta;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ArtworkImage(url: imageUrl, width: 64, height: 64, radius: 12),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                const SizedBox(height: 4),
                Text(
                  meta,
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final tag in tags) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.border.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          tag.toUpperCase(),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
            ),
            child: const Icon(Icons.add, size: 18, color: AppColors.evergreenBright),
          ),
        ],
      ),
    );
  }
}

class _EpisodeResults extends StatelessWidget {
  const _EpisodeResults({
    required this.episodes,
    required this.onEpisodeTap,
  });

  final List<EpisodeHit> episodes;
  final ValueChanged<EpisodeHit> onEpisodeTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: _SectionHeading(title: 'Episodes', action: 'See all'),
        ),
        if (episodes.isEmpty)
          Text(
            'No episodes found.',
            style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
          )
        else
          for (final e in episodes) ...[
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onEpisodeTap(e),
                child: GlassPanel(
                  radius: 16,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          artworkUrl(e.artworkUrl ?? '', width: 128),
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 64,
                            height: 64,
                            color: AppColors.border.withValues(alpha: 0.6),
                            child: const Icon(
                              Icons.graphic_eq_rounded,
                              size: 22,
                              color: AppColors.evergreenBright,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.title,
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
                              '${e.podcastId == 0 ? (e.creatorName.isEmpty ? 'Standalone episode' : e.creatorName) : e.podcastTitle} · ${_fmtDuration(e.durationSeconds)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              e.plays > 0 ? '${e.plays} plays' : 'New',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.play_circle_outline_rounded,
                        color: AppColors.evergreenBright,
                        size: 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 32),
      ],
    );
  }

  static String _fmtDuration(int seconds) {
    if (seconds <= 0) return '';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  }
}

class _CreatorResults extends StatelessWidget {
  const _CreatorResults({
    required this.creators,
    required this.onCreatorTap,
  });

  final List<Creator> creators;
  final ValueChanged<Creator> onCreatorTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: _SectionHeading(title: 'Creators', action: 'See all'),
        ),
        if (creators.isEmpty)
          Text(
            'No creators found.',
            style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
          )
        else
          SizedBox(
            height: 190,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: creators.length,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (context, index) {
                final c = creators[index];
                return _CreatorCard(
                  avatarId: c.avatar,
                  name: c.name,
                  role: c.category.isEmpty ? 'Creator' : c.category,
                  verified: c.verified,
                  onTap: () => onCreatorTap(c),
                );
              },
            ),
          ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _CreatorCard extends StatelessWidget {
  const _CreatorCard({
    required this.avatarId,
    required this.name,
    required this.role,
    required this.verified,
    this.onTap,
  });

  final String avatarId;
  final String name;
  final String role;
  final bool verified;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 160,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border),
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
                      avatarUrl(avatarId, width: 150),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: AppColors.surfaceSubtle),
                    ),
                  ),
                ),
              if (verified)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: AppColors.evergreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.background, width: 2),
                    ),
                    child: const Icon(Icons.check, size: 12, color: Colors.white),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            role,
            style: TextStyle(fontSize: 10, color: AppColors.textTertiary),
          ),
          const Spacer(),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: verified ? Colors.white : AppColors.border,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Follow',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: verified ? Colors.black : Colors.white,
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}

class _LiveRoomResults extends StatelessWidget {
  const _LiveRoomResults({
    required this.rooms,
    required this.onJoin,
  });

  final List<DiscoverLiveRoom> rooms;
  final ValueChanged<DiscoverLiveRoom> onJoin;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: _SectionHeading(title: 'Live Rooms'),
        ),
        if (rooms.isEmpty)
          Text(
            'No live rooms found.',
            style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
          )
        else
          for (final room in rooms.take(3)) ...[
            GestureDetector(
              onTap: () => onJoin(room),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  color: AppColors.surfaceSubtle.withValues(alpha: 0.85),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            PulsingDot(size: 8),
                            SizedBox(width: 8),
                            Text(
                              'LIVE NOW',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: AppColors.red,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.group_outlined,
                                  size: 10, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                '${room.listenersLabel} listeners',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      room.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Hosted by ${room.hostName}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Icon(
                          Icons.radio_button_checked_rounded,
                          size: 14,
                          color: AppColors.red,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Join Room',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
      ],
    );
  }
}
