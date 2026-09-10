import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import '../core/theme/app_colors.dart';
import '../features/discover/discover_data.dart'
    show mockDiscoverCategories, mockDiscoverHashtags, mockFeaturedCollections;
import '../features/discover/discover_models.dart';
import '../features/home/home_data.dart';
import '../features/live/live_data.dart' show LiveRoom, mockLiveRooms;
import '../features/podcast/podcast_data.dart';

/// Extracts an Unsplash photo id from a full `images.unsplash.com` URL so the
/// [Cover] / [Avatar] widgets (which build their own URLs from a photo id)
/// keep rendering seeded artwork. Non-Unsplash URLs (e.g. Supabase Storage
/// object URLs) pass through untouched.
String photoIdFromUrl(String url) {
  const prefix = 'https://images.unsplash.com/photo-';
  if (url.startsWith(prefix)) {
    final rest = url.substring(prefix.length);
    final end = rest.indexOf('?');
    return end == -1 ? rest : rest.substring(0, end);
  }
  return url;
}

/// An in-progress episode with its saved resume position — the Home
/// "Continue Listening" row.
class ContinueEntry {
  const ContinueEntry({
    required this.episode,
    required this.position,
    required this.duration,
    this.podcast,
  });

  final Episode episode;
  final Duration position;
  final Duration duration;

  /// The episode's podcast, when resolvable — lets the Home row resume
  /// playback directly instead of only deep-linking to the detail page.
  final Podcast? podcast;

  /// 0..1 playback fraction for the progress bar.
  double get progress {
    if (duration.inSeconds <= 0) return 0;
    return (position.inSeconds / duration.inSeconds).clamp(0.0, 1.0);
  }
}

/// A single listening-history row with everything the Library needs to
/// render and resume: the episode, its podcast, the saved position and the
/// last-played time.
class LibraryHistoryEntry {
  const LibraryHistoryEntry({
    required this.episode,
    required this.position,
    required this.duration,
    this.podcast,
    this.playedAt,
  });

  final Episode episode;
  final Duration position;
  final Duration duration;

  /// The episode's podcast, when resolvable.
  final Podcast? podcast;

  /// When the entry was last played (drives "2h ago" labels).
  final DateTime? playedAt;

  /// 0..1 playback fraction (1.0 = finished).
  double get progress {
    if (duration.inSeconds <= 0) return 0;
    return (position.inSeconds / duration.inSeconds).clamp(0.0, 1.0);
  }

  /// True when the episode is still in progress (started, not finished).
  bool get inProgress => progress > 0 && progress < 1;
}

/// A downloaded episode with its podcast — the Library "Downloads" section.
class LibraryDownload {
  const LibraryDownload({required this.podcast, required this.episode});

  final Podcast podcast;
  final Episode episode;
}

/// Abstract interface for podcast and episode data.
abstract class PodcastRepository {
  /// All podcasts.
  Future<List<Podcast>> getPodcasts();

  /// Published podcasts owned by [creatorUserId] (public creator profile).
  Future<List<Podcast>> getPodcastsForCreator(String creatorUserId);

  /// A single podcast by id.
  Future<Podcast> getPodcast(int id);

  /// Episodes for a podcast.
  Future<List<Episode>> getEpisodes(int podcastId);

  /// Podcasts matching a category.
  Future<List<Podcast>> getPodcastsByCategory(String category);

  /// Trending / featured podcasts (paginated).
  Future<List<Podcast>> getTrendingPodcasts({int limit = 10, int offset = 0});

  /// Hero carousel items.
  Future<List<HeroItem>> getHeroItems();

  /// Browse categories.
  Future<List<HomeCategory>> getCategories();

  // ── Home dashboard ───────────────────────────────────────────────────

  /// Creators ranked by followers / plays / likes / activity for the Home
  /// "Popular Creators" section (real ranking, no mock order).
  Future<List<Creator>> getPopularCreators();

  /// Personalized podcast recommendations built from the signed-in user's
  /// listening history + followed podcasts (category affinity), excluding
  /// what they already listened to. Falls back to trending for new users.
  Future<List<Podcast>> getRecommendedPodcasts();

  /// Latest episodes from followed podcasts (for "New Episodes" home section).
  Future<List<Episode>> getNewEpisodes({int limit = 10});

  // ── Search ───────────────────────────────────────────────────────────

  /// Podcasts matching a free-text query (title / subtitle / description).
  Future<List<Podcast>> searchPodcasts(String query);

  // ── Discover (Sprint 3) ──────────────────────────────────────────────

  /// Grouped, typo-tolerant search across podcasts / episodes / creators /
  /// live rooms / hashtags / categories. Returns up to [limit] per group.
  /// Each section can be paginated independently via its own offset (falls
  /// back to [offset] when null) — lazy loading per section.
  Future<DiscoverSearchResults> discoverSearch(
    String query, {
    int limit = 6,
    int offset = 0,
    int? podcastOffset,
    int? episodeOffset,
    int? creatorOffset,
    int? roomOffset,
    int? hashtagOffset,
    int? categoryOffset,
  });

  /// Backend-driven browse categories with live podcast counts.
  Future<List<DiscoverCategory>> getDiscoverCategories();

  /// Trending hashtags (aggregated from podcast / episode tags).
  Future<List<DiscoverHashtag>> getTrendingHashtags({int limit = 10});

  /// Backend-configurable featured collections (Editor Picks, Trending This
  /// Week, New Releases, Most Shared, category picks) with resolved podcasts.
  Future<List<FeaturedCollection>> getFeaturedCollections();

  /// The five discovery shelves: newest / trending / popular / editors /
  /// recommended.
  Future<DiscoverShelves> getDiscoverShelves();

  /// Combinable filtered podcast query (category, language, creator,
  /// hashtag, duration range, date range, sort) with pagination.
  Future<List<Podcast>> getFilteredPodcasts(
    DiscoverFilters filters, {
    int limit = 30,
    int offset = 0,
  });

  /// Distinct languages among published podcasts (filter options).
  Future<List<String>> getPodcastLanguages();

  // ── Search history (persistent, capped at 20, backend-synced) ────────

  /// The signed-in user's recent searches, pinned first, then recency.
  Future<List<SearchHistoryEntry>> getSearchHistory();

  /// Records a search (dedupes, caps at 20, syncs to the backend).
  Future<void> addSearchHistory(String query);

  /// Removes a single search history entry.
  Future<void> deleteSearchHistory(String query);

  /// Clears all search history.
  Future<void> clearSearchHistory();

  /// Pins or unpins a search-history entry so it survives the cap and
  /// sorts to the top of the recent-searches row.
  Future<void> setSearchPinned(String query, {required bool pinned});

  // ── Discover (Sprint 12: trending / suggestions / saved / feed) ────────

  /// Backend-computed trending across podcasts / episodes / creators /
  /// hashtags / categories / live rooms using rolling 7-day windows.
  Future<TrendingResults> getTrending({int limit = 10});

  /// Type-ahead suggestions while typing: recent + trending searches plus
  /// prefix-matched podcasts / creators / hashtags.
  Future<SearchSuggestionSet> getSearchSuggestions(
    String query, {
    int limit = 5,
  });

  /// Trending searches within a rolling 24h window.
  Future<List<TrendingSearch>> getTrendingSearches({int limit = 12});

  /// The signed-in user's saved searches.
  Future<List<SavedSearch>> getSavedSearches();

  /// Saves a search (upserts by query, case-insensitively deduped).
  Future<void> saveSearch(String query, {String? title});

  /// Removes a saved search by its query.
  Future<void> deleteSavedSearch(String query);

  /// Renames a saved search.
  Future<void> renameSavedSearch(int id, String title);

  /// Personalized feed served from the server-side recommendation cache.
  Future<List<Podcast>> getPersonalFeed({int limit = 12});

  // ── Following ─────────────────────────────────────────────────────────

  /// Podcasts the signed-in user follows.
  Future<List<Podcast>> getFollowingPodcasts();

  /// Whether the signed-in user follows the podcast.
  Future<bool> isFollowing(int podcastId);

  /// Toggle follow state for a podcast.
  Future<void> toggleFollow(int podcastId);

  // ── Bookmarks ─────────────────────────────────────────────────────────

  /// Podcasts the signed-in user bookmarked.
  Future<List<Podcast>> getBookmarkedPodcasts();

  /// Whether the podcast is bookmarked by the signed-in user.
  Future<bool> isBookmarked(int podcastId);

  /// Toggle bookmark state for a podcast.
  Future<void> toggleBookmark(int podcastId);

  // ── Likes ─────────────────────────────────────────────────────────────

  /// Podcasts the signed-in user liked.
  Future<List<Podcast>> getLikedPodcasts();

  /// Whether the podcast is liked by the signed-in user.
  Future<bool> isLiked(int podcastId);

  /// Toggle like state for a podcast.
  Future<void> toggleLike(int podcastId);

  // ── Play counts / continue listening / history ─────────────────────────

  /// Records a play for an episode (bumps counters and updates the
  /// user's listening history / continue-listening position).
  Future<void> recordPlay(
    int episodeId, {
    Duration? position,
    Duration? duration,
  });

  /// Saves the resume position for an episode without touching play
  /// counters (used while paused / seeking so continue-listening resumes
  /// exactly where the listener left off).
  Future<void> savePosition(
    int episodeId, {
    required Duration position,
    Duration? duration,
  });

  /// Episodes still in progress (continue listening).
  Future<List<Episode>> getContinueListening();

  /// Episodes still in progress with their saved resume positions — the
  /// Home "Continue Listening" row. Hidden when empty.
  Future<List<ContinueEntry>> getContinueEntries();

  /// Full listening history (most recently played first).
  Future<List<Episode>> getHistory();

  /// Full listening history with podcast context, resume position and the
  /// last-played timestamp — the Library "History" section.
  Future<List<LibraryHistoryEntry>> getHistoryEntries();

  /// Removes one history entry (best-effort no-op when the episode was
  /// never played).
  Future<void> removeHistoryEntry(int episodeId);

  /// Clears the listener's entire listening history.
  Future<void> clearHistory();

  // ── Downloads ─────────────────────────────────────────────────────────

  /// Episodes the signed-in user downloaded.
  Future<List<Episode>> getDownloadedEpisodes();

  /// Downloaded episodes with their podcasts — the Library "Downloads"
  /// section (covers + titles render without extra lookups).
  Future<List<LibraryDownload>> getDownloadedEntries();

  /// Whether the episode is downloaded by the signed-in user.
  Future<bool> isDownloaded(int episodeId);

  /// Toggle download state for an episode.
  Future<void> toggleDownload(int episodeId);

  // ── Episode engagement ────────────────────────────────────────────────

  /// Whether the episode is liked by the signed-in user.
  Future<bool> isEpisodeLiked(int episodeId);

  /// Toggle like state for an episode.
  Future<void> toggleEpisodeLike(int episodeId);

  /// Whether the episode is bookmarked by the signed-in user.
  Future<bool> isEpisodeBookmarked(int episodeId);

  /// Toggle bookmark state for an episode.
  Future<void> toggleEpisodeBookmark(int episodeId);

  // ── Playback resume / recently played ─────────────────────────────────

  /// Resume position for an episode (`listening_history` position), or
  /// `Duration.zero` when the user never played it.
  Future<Duration> getResumePosition(int episodeId);

  /// Recently played episodes (most recently updated first).
  Future<List<Episode>> getRecentlyPlayed();

  // ── Episode statistics ────────────────────────────────────────────────

  /// Aggregated statistics for an episode (plays / likes / comments /
  /// downloads / bookmarks).
  Future<EpisodeStats?> getEpisodeStats(int episodeId);

  // ── Waveform metadata ─────────────────────────────────────────────────

  /// Waveform amplitude metadata for an episode, or `null` when absent.
  Future<List<double>?> getWaveform(int episodeId);

  /// Persists waveform amplitude metadata for an episode (creator only).
  Future<void> saveWaveform(int episodeId, List<double> waveform);
}

/// Mock implementation backed by the current [mockPodcasts] / [mockEpisodes]
/// / [mockHeroItems] / [mockHomeCategories] constants.
class MockPodcastRepository implements PodcastRepository {
  MockPodcastRepository() {
    _seedHistory();
  }

  /// Mutable in-memory history seeded from the demo fixtures (demo mode /
  /// widget tests) so delete / clear operations have real state to act on.
  final List<LibraryHistoryEntry> _history = [];

  /// Mutable downloaded set so remove / add flows are observable in tests.
  final List<LibraryDownload> _downloaded = [];

  void _seedHistory() {
    const seeds = [
      (0, 1, Duration(minutes: 32), Duration(minutes: 42)),
      (4, 3, Duration(minutes: 16), Duration(minutes: 38)),
      (3, 0, Duration(minutes: 51), Duration(minutes: 58)),
      (5, 2, Duration(minutes: 7), Duration(minutes: 47)),
    ];
    for (var i = 0; i < seeds.length; i++) {
      final (podcastIndex, episodeIndex, position, duration) = seeds[i];
      _history.add(
        LibraryHistoryEntry(
          episode: mockEpisodes[episodeIndex],
          podcast: mockPodcasts[podcastIndex],
          position: position,
          duration: duration,
          playedAt: DateTime.now().subtract(Duration(hours: 2 + i * 20)),
        ),
      );
    }
    _downloaded.addAll([
      LibraryDownload(podcast: mockPodcasts[0], episode: mockEpisodes[0]),
      LibraryDownload(podcast: mockPodcasts[2], episode: mockEpisodes[1]),
      LibraryDownload(podcast: mockPodcasts[4], episode: mockEpisodes[3]),
    ]);
  }
  @override
  Future<List<Podcast>> getPodcasts() async =>
      Future.delayed(const Duration(milliseconds: 50), () => mockPodcasts);

  @override
  Future<List<Podcast>> getPodcastsForCreator(String creatorUserId) async =>
      Future.delayed(
        const Duration(milliseconds: 50),
        () => mockPodcasts.where((p) => p.creator == 'Sarah Chen').toList(),
      );

  @override
  Future<Podcast> getPodcast(int id) async {
    await Future.delayed(const Duration(milliseconds: 30));
    return mockPodcasts.firstWhere(
      (p) => p.id == id,
      orElse: () => mockPodcasts.first,
    );
  }

  @override
  Future<List<Episode>> getEpisodes(int podcastId) async =>
      Future.delayed(const Duration(milliseconds: 40), () => mockEpisodes);

  @override
  Future<List<Podcast>> getPodcastsByCategory(String category) async {
    await Future.delayed(const Duration(milliseconds: 30));
    if (category == 'All') return mockPodcasts;
    return mockPodcasts.where((p) => p.category == category).toList();
  }

  @override
  Future<List<Podcast>> getTrendingPodcasts({
    int limit = 10,
    int offset = 0,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    return mockPodcasts.skip(offset).take(limit).toList();
  }

  @override
  Future<List<HeroItem>> getHeroItems() async =>
      Future.delayed(const Duration(milliseconds: 30), () => mockHeroItems);

  @override
  Future<List<HomeCategory>> getCategories() async =>
      Future.delayed(
        const Duration(milliseconds: 20),
        () => mockHomeCategories,
      );

  @override
  Future<List<Podcast>> searchPodcasts(String query) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return mockPodcasts;
    return mockPodcasts
        .where(
          (p) =>
              p.title.toLowerCase().contains(q) ||
              p.description.toLowerCase().contains(q) ||
              p.creator.toLowerCase().contains(q),
        )
        .toList();
  }

  // ── Discover (Sprint 3) — mock ────────────────────────────────────────

  @override
  Future<DiscoverSearchResults> discoverSearch(
    String query, {
    int limit = 6,
    int offset = 0,
    int? podcastOffset,
    int? episodeOffset,
    int? creatorOffset,
    int? roomOffset,
    int? hashtagOffset,
    int? categoryOffset,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const DiscoverSearchResults();

    final podcasts = mockPodcasts
        .where(
          (p) =>
              p.title.toLowerCase().contains(q) ||
              p.description.toLowerCase().contains(q) ||
              p.creator.toLowerCase().contains(q),
        )
        .skip(offset)
        .take(limit)
        .toList();
    final creators = mockCreators
        .where((c) => c.name.toLowerCase().contains(q))
        .skip(offset)
        .take(limit)
        .toList();
    final hashtags = mockDiscoverHashtags
        .where((h) => h.tag.toLowerCase().contains(q))
        .skip(offset)
        .take(limit)
        .toList();
    final categories = mockDiscoverCategories
        .where((c) => c.name.toLowerCase().contains(q))
        .skip(offset)
        .take(limit)
        .toList();
    final liveRooms = mockLiveRooms
        .where((r) =>
            r.title.toLowerCase().contains(q) ||
            r.category.toLowerCase().contains(q))
        .skip(offset)
        .take(limit)
        .map(_roomToHit)
        .toList();
    final episodes = mockEpisodes
        .where((e) => e.title.toLowerCase().contains(q))
        .take(limit)
        .map(
          (e) => EpisodeHit(
            episodeId: e.id ?? 0,
            title: e.title,
            durationSeconds: e.durationSeconds ?? 0,
            publishedAt: DateTime.now(),
            plays: 0,
            podcastId: mockPodcasts.first.id,
            podcastTitle: mockPodcasts.first.title,
          ),
        )
        .toList();

    return DiscoverSearchResults(
      podcasts: podcasts,
      episodes: episodes,
      creators: creators,
      liveRooms: liveRooms,
      hashtags: hashtags,
      categories: categories,
    );
  }

  static DiscoverLiveRoom _roomToHit(LiveRoom room) => DiscoverLiveRoom(
        id: room.id,
        title: room.title,
        hostName: room.host.name,
        hostAvatar: room.host.avatar,
        category: room.category,
        listenerCount: int.tryParse(room.listeners.replaceAll(',', '')) ?? 0,
      );

  @override
  Future<List<DiscoverCategory>> getDiscoverCategories() async =>
      Future.delayed(
        const Duration(milliseconds: 20),
        () => mockDiscoverCategories,
      );

  @override
  Future<List<DiscoverHashtag>> getTrendingHashtags({int limit = 10}) async =>
      Future.delayed(
        const Duration(milliseconds: 20),
        () => mockDiscoverHashtags.take(limit).toList(),
      );

  @override
  Future<List<FeaturedCollection>> getFeaturedCollections() async =>
      Future.delayed(
        const Duration(milliseconds: 30),
        () => mockFeaturedCollections,
      );

  @override
  Future<DiscoverShelves> getDiscoverShelves() async {
    await Future.delayed(const Duration(milliseconds: 40));
    return DiscoverShelves(
      newest: mockPodcasts.take(6).toList(),
      trending: mockPodcasts.take(6).toList(),
      popular: mockPodcasts.take(6).toList(),
      editors: mockPodcasts.take(6).toList(),
      recommended: mockPodcasts.skip(2).take(6).toList(),
    );
  }

  @override
  Future<List<Podcast>> getFilteredPodcasts(
    DiscoverFilters filters, {
    int limit = 30,
    int offset = 0,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    var list = mockPodcasts;
    if (filters.category != null && filters.category != 'All') {
      list = list.where((p) => p.category == filters.category).toList();
    }
    if (filters.hashtag != null) {
      list = list.where((p) => p.title.contains(filters.hashtag!)).toList();
    }
    if (filters.minMinutes != null) {
      list = list.where((p) => p.duration != '—').toList();
    }
    switch (filters.sort) {
      case DiscoverSort.newest:
        list = [...list].reversed.toList();
      case DiscoverSort.popular:
        break;
      case DiscoverSort.oldest:
        list = list.toList();
    }
    return list.skip(offset).take(limit).toList();
  }

  @override
  Future<List<String>> getPodcastLanguages() async =>
      Future.delayed(
        const Duration(milliseconds: 15),
        () => ['English', 'Spanish', 'Hindi'],
      );

  // In-memory search history (per-instance so each provider container /
  // test starts clean; capped at 20 to mirror the backend contract).
  final List<String> _searchHistory = <String>[];

  /// Queries pinned in the recent-searches row (Sprint 12).
  final Set<String> _pinned = {};

  @override
  Future<List<SearchHistoryEntry>> getSearchHistory() async {
    await Future.delayed(const Duration(milliseconds: 10));
    final pinned =
        _searchHistory.where((e) => _pinned.contains(e.toLowerCase())).toList();
    final rest = _searchHistory
        .where((e) => !_pinned.contains(e.toLowerCase()))
        .toList();
    return [
      for (final q in [...pinned, ...rest])
        SearchHistoryEntry(query: q, isPinned: _pinned.contains(q.toLowerCase())),
    ];
  }

  @override
  Future<void> addSearchHistory(String query) async {
    await Future.delayed(const Duration(milliseconds: 10));
    final q = query.trim();
    if (q.isEmpty) return;
    _searchHistory
      ..removeWhere((e) => e.toLowerCase() == q.toLowerCase())
      ..insert(0, q);
    if (_searchHistory.length > 20) {
      _searchHistory.removeRange(20, _searchHistory.length);
    }
  }

  @override
  Future<void> deleteSearchHistory(String query) async {
    await Future.delayed(const Duration(milliseconds: 10));
    final key = query.trim().toLowerCase();
    _searchHistory.removeWhere((e) => e.toLowerCase() == key);
    _pinned.remove(key);
  }

  @override
  Future<void> clearSearchHistory() async {
    await Future.delayed(const Duration(milliseconds: 10));
    _searchHistory.clear();
    _pinned.clear();
  }

  @override
  Future<void> setSearchPinned(String query, {required bool pinned}) async {
    await Future.delayed(const Duration(milliseconds: 10));
    final key = query.trim().toLowerCase();
    if (pinned) {
      _pinned.add(key);
    } else {
      _pinned.remove(key);
    }
  }

  // ── Discover (Sprint 12) — mock ──────────────────────────────────────

  /// Seed trending searches (matches the backend contract).
  static const List<TrendingSearch> mockTrendingSearches = [
    TrendingSearch(query: 'ai', searchCount: 1284),
    TrendingSearch(query: 'mindfulness', searchCount: 987),
    TrendingSearch(query: 'startup', searchCount: 862),
    TrendingSearch(query: 'finance', searchCount: 740),
    TrendingSearch(query: 'space', searchCount: 655),
  ];

  /// In-memory saved searches (per-instance, like search history) — starts
  /// empty so browse mode hides the section until the user saves a search.
  final List<SavedSearch> _savedSearches = [];

  @override
  Future<TrendingResults> getTrending({int limit = 10}) async {
    await Future.delayed(const Duration(milliseconds: 30));
    return TrendingResults(
      podcasts: mockPodcasts.take(limit).toList(),
      episodes: mockEpisodes
          .take(limit)
          .map(
            (e) => EpisodeHit(
              episodeId: e.id ?? 0,
              title: e.title,
              durationSeconds: e.durationSeconds ?? 0,
              publishedAt: DateTime.now(),
              plays: 0,
              podcastId: mockPodcasts.first.id,
              podcastTitle: mockPodcasts.first.title,
            ),
          )
          .toList(),
      creators: mockCreators.take(limit).toList(),
      hashtags: mockDiscoverHashtags.take(limit).toList(),
      categories: mockDiscoverCategories.take(limit).toList(),
      liveRooms: mockLiveRooms.take(limit).map(_roomToHit).toList(),
    );
  }

  @override
  Future<SearchSuggestionSet> getSearchSuggestions(
    String query, {
    int limit = 5,
  }) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const SearchSuggestionSet();
    return SearchSuggestionSet(
      recent: _searchHistory
          .where((e) => e.toLowerCase().startsWith(q))
          .take(3)
          .toList(),
      trending: mockTrendingSearches
          .where((t) => t.query.startsWith(q))
          .take(limit)
          .toList(),
      podcasts: mockPodcasts
          .where((p) => p.title.toLowerCase().startsWith(q))
          .take(limit)
          .map(
            (p) => PodcastSuggestion(
              title: p.title,
              creatorName: p.creator,
              creatorAvatar: p.cover,
            ),
          )
          .toList(),
      creators: mockCreators
          .where((c) => c.name.toLowerCase().startsWith(q))
          .take(limit)
          .toList(),
      hashtags: mockDiscoverHashtags
          .where((h) => h.tag.toLowerCase().startsWith(q))
          .take(limit)
          .toList(),
    );
  }

  @override
  Future<List<TrendingSearch>> getTrendingSearches({int limit = 12}) async =>
      Future.delayed(
        const Duration(milliseconds: 20),
        () => mockTrendingSearches.take(limit).toList(),
      );

  @override
  Future<List<SavedSearch>> getSavedSearches() async {
    await Future.delayed(const Duration(milliseconds: 15));
    return List.of(_savedSearches);
  }

  @override
  Future<void> saveSearch(String query, {String? title}) async {
    await Future.delayed(const Duration(milliseconds: 15));
    final q = query.trim();
    if (q.isEmpty) return;
    _savedSearches.removeWhere((s) => s.query.toLowerCase() == q.toLowerCase());
    _savedSearches.insert(
      0,
      SavedSearch(
        id: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
        query: q,
        title: (title == null || title.trim().isEmpty) ? q : title.trim(),
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> deleteSavedSearch(String query) async {
    await Future.delayed(const Duration(milliseconds: 15));
    _savedSearches.removeWhere(
      (s) => s.query.toLowerCase() == query.trim().toLowerCase(),
    );
  }

  @override
  Future<void> renameSavedSearch(int id, String title) async {
    await Future.delayed(const Duration(milliseconds: 15));
    final index = _savedSearches.indexWhere((s) => s.id == id);
    if (index != -1) {
      final s = _savedSearches[index];
      _savedSearches[index] = SavedSearch(
        id: s.id,
        query: s.query,
        title: title.trim().isEmpty ? s.query : title.trim(),
        createdAt: s.createdAt,
      );
    }
  }

  @override
  Future<List<Podcast>> getPersonalFeed({int limit = 12}) async {
    await Future.delayed(const Duration(milliseconds: 30));
    return mockPodcasts.skip(2).take(limit).toList();
  }

  @override
  Future<List<Podcast>> getFollowingPodcasts() async =>
      Future.delayed(const Duration(milliseconds: 30), () => mockPodcasts.take(3).toList());

  @override
  Future<bool> isFollowing(int podcastId) async => false;

  @override
  Future<void> toggleFollow(int podcastId) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<List<Podcast>> getBookmarkedPodcasts() async =>
      Future.delayed(const Duration(milliseconds: 30), () => mockPodcasts.take(2).toList());

  @override
  Future<bool> isBookmarked(int podcastId) async => false;

  @override
  Future<void> toggleBookmark(int podcastId) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<List<Podcast>> getLikedPodcasts() async =>
      Future.delayed(const Duration(milliseconds: 30), () => mockPodcasts.take(2).toList());

  @override
  Future<bool> isLiked(int podcastId) async => false;

  @override
  Future<void> toggleLike(int podcastId) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<void> recordPlay(
    int episodeId, {
    Duration? position,
    Duration? duration,
  }) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<void> savePosition(
    int episodeId, {
    required Duration position,
    Duration? duration,
  }) async {}

  @override
  Future<List<Episode>> getContinueListening() async =>
      Future.delayed(const Duration(milliseconds: 30), () => mockEpisodes.take(2).toList());

  @override
  Future<List<ContinueEntry>> getContinueEntries() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return [
      ContinueEntry(
        episode: mockEpisodes[0],
        position: const Duration(minutes: 12),
        duration: const Duration(minutes: 42),
        podcast: mockPodcasts[0],
      ),
      ContinueEntry(
        episode: mockEpisodes[1],
        position: const Duration(minutes: 31),
        duration: const Duration(minutes: 58),
        podcast: mockPodcasts[1],
      ),
    ];
  }

  @override
  Future<List<Creator>> getPopularCreators() async =>
      Future.delayed(const Duration(milliseconds: 40), () => mockCreators);

  @override
  Future<List<Podcast>> getRecommendedPodcasts() async {
    await Future.delayed(const Duration(milliseconds: 45));
    return mockPodcasts.skip(2).take(6).toList();
  }

  @override
  Future<List<Episode>> getNewEpisodes({int limit = 10}) async {
    await Future.delayed(const Duration(milliseconds: 40));
    return mockEpisodes.take(limit).toList();
  }

  @override
  Future<List<Episode>> getHistory() async =>
      Future.delayed(const Duration(milliseconds: 30), () => mockEpisodes);

  @override
  Future<List<LibraryHistoryEntry>> getHistoryEntries() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return [..._history];
  }

  @override
  Future<void> removeHistoryEntry(int episodeId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _history.removeWhere((e) => e.episode.id == episodeId);
  }

  @override
  Future<void> clearHistory() async {
    await Future.delayed(const Duration(milliseconds: 20));
    _history.clear();
  }

  @override
  Future<List<Episode>> getDownloadedEpisodes() async =>
      Future.delayed(const Duration(milliseconds: 30), () => mockEpisodes.take(2).toList());

  @override
  Future<List<LibraryDownload>> getDownloadedEntries() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return [..._downloaded];
  }

  @override
  Future<bool> isDownloaded(int episodeId) async =>
      _downloaded.any((d) => d.episode.id == episodeId);

  @override
  Future<void> toggleDownload(int episodeId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final existing = _downloaded.where((d) => d.episode.id == episodeId).toList();
    if (existing.isNotEmpty) {
      _downloaded.removeWhere((d) => d.episode.id == episodeId);
      return;
    }
    final episode = mockEpisodes.firstWhere(
      (e) => e.id == episodeId,
      orElse: () => mockEpisodes.first,
    );
    _downloaded.add(LibraryDownload(podcast: mockPodcasts.first, episode: episode));
  }

  @override
  Future<bool> isEpisodeLiked(int episodeId) async => false;

  @override
  Future<void> toggleEpisodeLike(int episodeId) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<bool> isEpisodeBookmarked(int episodeId) async => false;

  @override
  Future<void> toggleEpisodeBookmark(int episodeId) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<Duration> getResumePosition(int episodeId) async => Duration.zero;

  @override
  Future<List<Episode>> getRecentlyPlayed() async =>
      Future.delayed(const Duration(milliseconds: 30), () => mockEpisodes);

  @override
  Future<EpisodeStats?> getEpisodeStats(int episodeId) async => null;

  @override
  Future<List<double>?> getWaveform(int episodeId) async => null;

  @override
  Future<void> saveWaveform(int episodeId, List<double> waveform) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation reading from the `podcasts` / `episodes`
/// tables (EF-style, PascalCase columns) and the engagement tables
/// (`podcast_follows`, `bookmarks`, `likes`, `episode_downloads`,
/// `listening_history`). Public catalog reads require no session; the
/// engagement / history / download methods act on `auth.uid()`.
class SupabasePodcastRepository implements PodcastRepository {
  SupabasePodcastRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('PodcastRepository engagement methods require a signed-in user.');
    }
    return user.id;
  }

  static const List<String> _podcastColumns = [
    '"Id"',
    '"PublicId"',
    '"CreatorId"',
    '"Title"',
    '"Description"',
    '"Subtitle"',
    '"Category"',
    '"Language"',
    '"Country"',
    '"CoverImageUrl"',
    '"BannerImageUrl"',
    '"IsPublic"',
    '"IsVerified"',
    '"FollowersCount"',
    '"EpisodeCount"',
    '"TotalPlays"',
    '"Status"',
    '"ScheduledFor"',
    '"PublishedAt"',
    '"Tags"',
  ];

  static const List<String> _episodeColumns = [
    '"Id"',
    '"PublicId"',
    '"PodcastId"',
    '"Title"',
    '"Description"',
    '"EpisodeNumber"',
    '"Duration"',
    '"AudioUrl"',
    '"ThumbnailUrl"',
    '"PublishedAt"',
    '"PlayCount"',
    '"IsPublished"',
    '"IsPremium"',
  ];

  // ── Read: podcasts ────────────────────────────────────────────────────

  Future<List<Podcast>> _fetchPodcasts({
    String? category,
    String? search,
    bool trending = false,
    int limit = 30,
    int offset = 0,
  }) async {
    var query = _client.from('podcasts').select(_podcastColumns.join(','));
    query = query.eq('Status', 'published');
    if (category != null && category != 'All') {
      query = query.eq('Category', category);
    }
    if (search != null && search.trim().isNotEmpty) {
      final q = search.trim();
      query = query.or(
        'Title.ilike.%$q%,Subtitle.ilike.%$q%,Description.ilike.%$q%',
      );
    }
    var ordered = query.order(
      trending ? 'TotalPlays' : 'CreatedAt',
      ascending: false,
    );
    if (offset > 0) {
      ordered = ordered.range(offset, offset + limit - 1);
    } else {
      ordered = ordered.limit(limit);
    }
    final rows = await ordered;
    return _mapPodcastRows(rows);
  }

  Future<Map<String, dynamic>?> _podcastRowByPublicId(int publicId) async {
    final row = await _client
        .from('podcasts')
        .select(_podcastColumns.join(','))
        .eq('PublicId', publicId)
        .maybeSingle();
    return row;
  }

  /// Maps DB rows onto the UI [Podcast] model, resolving creator names /
  /// avatars from the `users` table and latest-episode durations in batched
  /// queries (no N+1).
  Future<List<Podcast>> _mapPodcastRows(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return const [];

    // Creator names + avatars for all rows in one query.
    final creatorIds = rows
        .map((r) => r['CreatorId'] as String)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    final creators = <String, Map<String, dynamic>>{};
    if (creatorIds.isNotEmpty) {
      // Public creator identity lives on `profiles` (public RLS); `users`
      // is owner-only, so cross-user lookups there would return nothing.
      final userRows = await _client
          .from('profiles')
          .select('id,display_name,username,avatar_url')
          .inFilter('id', creatorIds);
      for (final u in userRows) {
        creators[u['id'] as String] = u;
      }
    }

    // Latest episode duration per podcast (one query).
    final podcastIds = rows.map((r) => r['Id'] as String).toList();
    final durations = <String, int>{};
    final episodeRows = await _client
        .from('episodes')
        .select('"PodcastId","Duration","PublishedAt"')
        .inFilter('PodcastId', podcastIds)
        .order('PublishedAt', ascending: false);
    for (final e in episodeRows) {
      final pid = e['PodcastId'] as String?;
      if (pid == null || durations.containsKey(pid)) continue;
      durations[pid] = _intervalMinutes(e['Duration']);
    }

    return rows.map((row) {
      final creator = creators[row['CreatorId'] as String? ?? ''];
      final pid = row['Id'] as String;
      return Podcast(
        id: (row['PublicId'] as num).toInt(),
        title: row['Title'] as String? ?? '',
        creator: creator?['display_name'] as String? ?? 'EcoCast Creator',
        creatorAvatar: photoIdFromUrl(creator?['avatar_url'] as String? ?? ''),
        cover: photoIdFromUrl(row['CoverImageUrl'] as String? ?? ''),
        duration: _formatMinutes(durations[pid] ?? 0),
        category: row['Category'] as String? ?? '',
        plays: _formatCount((row['TotalPlays'] as num?)?.toInt() ?? 0),
        isLive: false,
        episodes: (row['EpisodeCount'] as num?)?.toInt() ?? 0,
        description: row['Description'] as String? ?? '',
        creatorUsername: creator?['username'] as String? ?? '',
      );
    }).toList();
  }

  // ── Read: episodes ────────────────────────────────────────────────────

  Future<String?> _podcastUuidByPublicId(int publicId) async {
    final row = await _client
        .from('podcasts')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  Future<String?> _episodeUuidByPublicId(int publicId) async {
    final row = await _client
        .from('episodes')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  Future<List<Episode>> _fetchEpisodes({
    String? podcastUuid,
    List<String>? episodeUuids,
  }) async {
    if (podcastUuid == null && (episodeUuids == null || episodeUuids.isEmpty)) {
      return const [];
    }
    var query = _client.from('episodes').select(_episodeColumns.join(','));
    if (podcastUuid != null) {
      query = query.eq('PodcastId', podcastUuid).eq('IsPublished', true);
    } else {
      query = query.inFilter('Id', episodeUuids!);
    }
    final rows = await query.order('EpisodeNumber', ascending: false);
    return rows.map(_episodeFromRow).toList();
  }

  Episode _episodeFromRow(Map<String, dynamic> row) => Episode(
        id: (row['PublicId'] as num?)?.toInt(),
        number: (row['EpisodeNumber'] as num?)?.toInt() ?? 0,
        title: row['Title'] as String? ?? '',
        duration: _formatMinutes(_intervalMinutes(row['Duration'])),
        date: _formatDate(dbDateTime(row['PublishedAt'])),
        plays: _formatCount((row['PlayCount'] as num?)?.toInt() ?? 0),
        audioUrl: row['AudioUrl'] as String?,
        durationSeconds: _intervalSeconds(row['Duration']),
        isPremium: row['IsPremium'] as bool? ?? false,
      );

  // ── Interface: read ───────────────────────────────────────────────────

  @override
  Future<List<Podcast>> getPodcasts() => _fetchPodcasts();

  @override
  Future<List<Podcast>> getPodcastsForCreator(String creatorUserId) async {
    final rows = await _client
        .from('podcasts')
        .select(_podcastColumns.join(','))
        .eq('CreatorId', creatorUserId)
        .eq('Status', 'published')
        .order('"TotalPlays"', ascending: false);
    return _mapPodcastRows(rows);
  }

  @override
  Future<Podcast> getPodcast(int id) async {
    final row = await _podcastRowByPublicId(id);
    if (row == null) {
      throw StateError('Podcast $id not found.');
    }
    final list = await _mapPodcastRows([row]);
    return list.first;
  }

  @override
  Future<List<Episode>> getEpisodes(int podcastId) async {
    final uuid = await _podcastUuidByPublicId(podcastId);
    return _fetchEpisodes(podcastUuid: uuid);
  }

  @override
  Future<List<Podcast>> getPodcastsByCategory(String category) =>
      _fetchPodcasts(category: category);

  @override
  Future<List<Podcast>> getTrendingPodcasts({
    int limit = 10,
    int offset = 0,
  }) =>
      _fetchPodcasts(trending: true, limit: limit, offset: offset);

  @override
  Future<List<HeroItem>> getHeroItems() async {
    final top = await _fetchPodcasts(trending: true, limit: 4);
    if (top.isEmpty) return mockHeroItems;
    const badges = ['Trending', 'LIVE', 'Featured', 'LIVE'];
    const badgeColors = [AppColors.indigo, AppColors.coral, AppColors.eco, AppColors.coral];
    const gradients = [
      (AppColors.indigo, Color(0xFF140A3C)),
      (AppColors.eco, Color(0xFF1A1208)),
      (AppColors.coral, Color(0xFF280A00)),
      (AppColors.purple, Color(0xFF140A2E)),
    ];
    return List.generate(top.length, (i) {
      final p = top[i];
      final g = gradients[i % gradients.length];
      return HeroItem(
        id: p.id,
        title: p.title,
        subtitle: '${p.creator} · ${p.category}',
        cover: p.cover,
        badge: badges[i % badges.length],
        badgeColor: badgeColors[i % badgeColors.length],
        gradientFrom: g.$1,
        gradientTo: g.$2,
      );
    });
  }

  @override
  Future<List<HomeCategory>> getCategories() async =>
      Future.value(mockHomeCategories);

  // ── Interface: home dashboard ───────────────────────────────────────────

  @override
  Future<List<Creator>> getPopularCreators() async {
    try {
      final rows = await _client.rpc(
        'get_popular_creators',
        params: {'p_limit': 12},
      );
      if (rows is List && rows.isNotEmpty) {
        return rows.map((r) {
          final row = Map<String, dynamic>.from(r as Map);
          return Creator(
            id: 0,
            name: row['full_name'] as String? ?? 'Creator',
            handle: '@${row['username'] as String? ?? 'creator'}',
            avatar: photoIdFromUrl(row['avatar_url'] as String? ?? ''),
            followers: _formatCount((row['followers'] as num?)?.toInt() ?? 0),
            category: '',
            verified: row['is_verified'] as bool? ?? false,
            podcasts: (row['podcast_count'] as num?)?.toInt() ?? 0,
          );
        }).toList();
      }
    } catch (_) {
      // RPC not applied yet — fall back to the client-side ranking below.
    }
    return _popularCreatorsFallback();
  }

  /// Client-side ranking used when the `get_popular_creators` RPC is not
  /// deployed yet: aggregates published podcasts per creator (plays +
  /// followers), then orders by followers then plays.
  Future<List<Creator>> _popularCreatorsFallback() async {
    final rows = await _client
        .from('podcasts')
        .select('"CreatorId","FollowersCount","TotalPlays"')
        .eq('Status', 'published');
    if (rows.isEmpty) return const [];

    final totals = <String, (int followers, int plays)>{};
    for (final r in rows) {
      final cid = r['CreatorId'] as String?;
      if (cid == null) continue;
      final prev = totals[cid] ?? (0, 0);
      totals[cid] = (
        prev.$1 + ((r['FollowersCount'] as num?)?.toInt() ?? 0),
        prev.$2 + ((r['TotalPlays'] as num?)?.toInt() ?? 0),
      );
    }
    final sorted = totals.entries.toList()
      ..sort((a, b) {
        if (b.value.$1 != a.value.$1) return b.value.$1.compareTo(a.value.$1);
        return b.value.$2.compareTo(a.value.$2);
      });
    if (sorted.isEmpty) return const [];

    final ids = sorted.take(12).map((e) => e.key).toList();
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,username,avatar_url')
        .inFilter('id', ids);
    final byId = {
      for (final p in profileRows) p['id'] as String: p,
    };
    return [
      for (final entry in sorted.take(12))
        if (byId.containsKey(entry.key))
          Creator(
            id: 0,
            name: byId[entry.key]!['display_name'] as String? ?? 'Creator',
            handle:
                '@${byId[entry.key]!['username'] as String? ?? 'creator'}',
            avatar:
                photoIdFromUrl(byId[entry.key]!['avatar_url'] as String? ?? ''),
            followers: _formatCount(entry.value.$1),
            category: '',
            verified: false,
            podcasts: 0,
          ),
    ];
  }

  @override
  Future<List<Podcast>> getRecommendedPodcasts() async {
    try {
      final rows = await _client.rpc(
        'get_recommendations',
        params: {'p_limit': 12},
      );
      if (rows is List && rows.isNotEmpty) {
        return await _mapPodcastRows(rows.cast<Map<String, dynamic>>());
      }
    } catch (_) {
      // RPC not applied yet — fall back to trending below.
    }
    // New listener / RPC missing: trending is the sensible default feed.
    return await getTrendingPodcasts(limit: 12);
  }

  @override
  Future<List<Episode>> getNewEpisodes({int limit = 10}) async {
    try {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) return [];
      final rows = await _client
          .from('episodes')
          .select('id,episode_number,title,duration,created_at,audio_url,duration_seconds')
          .inFilter('podcast_id', [
            await _client
                .from('user_follows')
                .select('following_id')
                .eq('follower_id', uid)
          ])
          .order('created_at', ascending: false)
          .limit(limit);
      return rows.map((r) => Episode(
        id: (r['id'] as num?)?.toInt(),
        number: (r['episode_number'] as num?)?.toInt() ?? 0,
        title: r['title'] as String? ?? '',
        duration: r['duration'] as String? ?? '',
        date: r['created_at'] as String? ?? '',
        plays: '',
        audioUrl: r['audio_url'] as String?,
        durationSeconds: (r['duration_seconds'] as num?)?.toInt(),
      )).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<List<ContinueEntry>> getContinueEntries() async {
    final uid = _userId;
    final rows = await _client
        .from('listening_history')
        .select('episode_id,position_seconds,duration_seconds')
        .eq('user_id', uid)
        .gt('progress', 0)
        .lt('progress', 1)
        .order('updated_at', ascending: false)
        .limit(20);
    if (rows.isEmpty) return const [];

    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    if (episodeIds.isEmpty) return const [];
    final episodeRows = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .inFilter('Id', episodeIds);
    final byUuid = {
      for (final r in episodeRows) r['Id'] as String: r,
    };

    // Resolve each episode's podcast in one batched query so the Home row
    // can resume playback directly.
    final podcastUuids = episodeRows
        .map((r) => r['PodcastId'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final podcastsByPublicId = <int, Podcast>{};
    if (podcastUuids.isNotEmpty) {
      final podcastRows = await _client
          .from('podcasts')
          .select(_podcastColumns.join(','))
          .inFilter('Id', podcastUuids);
      final mapped = await _mapPodcastRows(podcastRows);
      for (var i = 0; i < podcastRows.length && i < mapped.length; i++) {
        podcastsByPublicId[(podcastRows[i]['PublicId'] as num).toInt()] =
            mapped[i];
      }
    }

    final result = <ContinueEntry>[];
    for (final row in rows) {
      final eid = row['episode_id'] as String?;
      final episodeRow = eid == null ? null : byUuid[eid];
      if (episodeRow == null) continue;
      final episode = _episodeFromRow(episodeRow);
      if (episode.id == null) continue;
      result.add(ContinueEntry(
        episode: episode,
        position:
            Duration(seconds: (row['position_seconds'] as num?)?.toInt() ?? 0),
        duration:
            Duration(seconds: (row['duration_seconds'] as num?)?.toInt() ?? 0),
        podcast: podcastsByPublicId[episode.id],
      ));
    }
    return result;
  }

  // ── Interface: search ─────────────────────────────────────────────────

  @override
  Future<List<Podcast>> searchPodcasts(String query) =>
      _fetchPodcasts(search: query);

  // ── Interface: discover (Sprint 3) ────────────────────────────────────

  /// Maps a creator search row (`discover_search` / `get_popular_creators`)
  /// onto the UI [Creator] model.
  Creator _creatorFromRow(Map<String, dynamic> row) => Creator(
        id: 0,
        name: row['full_name'] as String? ?? 'Creator',
        handle: '@${row['username'] as String? ?? 'creator'}',
        avatar: photoIdFromUrl(row['avatar_url'] as String? ?? ''),
        followers: _formatCount((row['followers'] as num?)?.toInt() ?? 0),
        category: '',
        verified: row['is_verified'] as bool? ?? false,
        podcasts: 0,
      );

  @override
  Future<DiscoverSearchResults> discoverSearch(
    String query, {
    int limit = 6,
    int offset = 0,
    int? podcastOffset,
    int? episodeOffset,
    int? creatorOffset,
    int? roomOffset,
    int? hashtagOffset,
    int? categoryOffset,
  }) async {
    final result = await _client.rpc('discover_search', params: {
      'p_query': query,
      'p_limit': limit,
      'p_offset': offset,
      'p_podcast_offset': podcastOffset,
      'p_episode_offset': episodeOffset,
      'p_creator_offset': creatorOffset,
      'p_room_offset': roomOffset,
      'p_hashtag_offset': hashtagOffset,
      'p_category_offset': categoryOffset,
    });
    final map = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
    if (map.isEmpty) return const DiscoverSearchResults();

    List<Map<String, dynamic>> list(String key) =>
        ((map[key] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

    final podcasts = await _mapPodcastRows(list('podcasts'));
    final creators = list('creators').map(_creatorFromRow).toList();
    final hashtags = list('hashtags')
        .map(DiscoverHashtag.fromJson)
        .toList();
    final categories = list('categories')
        .map(DiscoverCategory.fromJson)
        .toList();
    final episodes =
        list('episodes').map(EpisodeHit.fromJson).toList();
    final liveRooms = list('live_rooms')
        .map(DiscoverLiveRoom.fromJson)
        .toList();

    return DiscoverSearchResults(
      podcasts: podcasts,
      episodes: episodes,
      creators: creators,
      liveRooms: liveRooms,
      hashtags: hashtags,
      categories: categories,
    );
  }

  @override
  Future<List<DiscoverCategory>> getDiscoverCategories() async {
    final result = await _client.rpc('get_categories_with_counts');
    if (result is! List) return const [];
    return result
        .map((e) => DiscoverCategory.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<List<DiscoverHashtag>> getTrendingHashtags({int limit = 10}) async {
    final result = await _client.rpc('get_trending_hashtags', params: {'p_limit': limit});
    if (result is! List) return const [];
    return result
        .map((e) => DiscoverHashtag.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<List<FeaturedCollection>> getFeaturedCollections() async {
    final result = await _client.rpc('get_featured_collections');
    if (result is! List) return const [];
    final collections = <FeaturedCollection>[];
    for (final raw in result) {
      final map = Map<String, dynamic>.from(raw as Map);
      final collection = FeaturedCollection.fromJson(map);
      final rows = ((map['podcasts'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      collections.add(FeaturedCollection(
        slug: collection.slug,
        title: collection.title,
        description: collection.description,
        accentHex: collection.accentHex,
        coverUrl: collection.coverUrl,
        collectionType: collection.collectionType,
        category: collection.category,
        podcasts: await _mapPodcastRows(rows),
      ));
    }
    return collections;
  }

  @override
  Future<DiscoverShelves> getDiscoverShelves() async {
    final result = await _client.rpc('get_discover_shelves');
    if (result is! Map) return const DiscoverShelves();
    final map = Map<String, dynamic>.from(result);
    Future<List<Podcast>> shelf(String key) async {
      final rows = ((map[key] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      return _mapPodcastRows(rows);
    }

    return DiscoverShelves(
      newest: await shelf('newest'),
      trending: await shelf('trending'),
      popular: await shelf('popular'),
      editors: await shelf('editors'),
      recommended: await shelf('recommended'),
    );
  }

  @override
  Future<List<Podcast>> getFilteredPodcasts(
    DiscoverFilters filters, {
    int limit = 30,
    int offset = 0,
  }) async {
    final result = await _client.rpc(
      'get_filtered_podcasts',
      params: filters.toRpcParams(limit: limit, offset: offset),
    );
    if (result is! List) return const [];
    return _mapPodcastRows(
      result.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    );
  }

  @override
  Future<List<String>> getPodcastLanguages() async {
    final result = await _client.rpc('get_podcast_languages');
    if (result is! List) return const [];
    return result
        .map((e) => (e as Map)['language'] as String? ?? '')
        .where((l) => l.isNotEmpty)
        .toList();
  }

  // ── Interface: search history ─────────────────────────────────────────

  @override
  Future<List<SearchHistoryEntry>> getSearchHistory() async {
    final result = await _client.rpc('get_search_history');
    if (result is! List) return const [];
    return result
        .map(
          (e) => SearchHistoryEntry.fromJson(e as Map<String, dynamic>),
        )
        .where((entry) => entry.query.isNotEmpty)
        .toList();
  }

  @override
  Future<void> setSearchPinned(
    String query, {
    required bool pinned,
  }) async {
    await _client.rpc(
      'set_search_pinned',
      params: {'p_query': query, 'p_pinned': pinned},
    );
  }

  @override
  Future<void> addSearchHistory(String query) async {
    // record_search also bumps the rolling search_trends window.
    await _client.rpc('record_search', params: {'p_query': query});
  }

  @override
  Future<void> deleteSearchHistory(String query) async {
    await _client.rpc('delete_search_history', params: {'p_query': query});
  }

  @override
  Future<void> clearSearchHistory() async {
    await _client.rpc('clear_search_history');
  }

  // ── Interface: discover (Sprint 12) ──────────────────────────────────

  @override
  Future<TrendingResults> getTrending({int limit = 10}) async {
    final result = await _client.rpc('get_trending', params: {'p_limit': limit});
    final map =
        result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
    if (map.isEmpty) return const TrendingResults();

    List<Map<String, dynamic>> list(String key) =>
        ((map[key] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

    return TrendingResults(
      podcasts: await _mapPodcastRows(list('podcasts')),
      episodes: list('episodes').map(EpisodeHit.fromJson).toList(),
      creators: list('creators').map(_creatorFromRow).toList(),
      hashtags: list('hashtags').map(DiscoverHashtag.fromJson).toList(),
      categories: list('categories')
          .map((e) => DiscoverCategory.fromJson(<String, dynamic>{
                ...e,
                'podcast_count': e['plays_7d'],
              }))
          .toList(),
      liveRooms: list('live_rooms').map(DiscoverLiveRoom.fromJson).toList(),
    );
  }

  @override
  Future<SearchSuggestionSet> getSearchSuggestions(
    String query, {
    int limit = 5,
  }) async {
    final result = await _client.rpc(
      'get_search_suggestions',
      params: {'p_query': query, 'p_limit': limit},
    );
    if (result is! Map) return const SearchSuggestionSet();
    return SearchSuggestionSet.fromJson(Map<String, dynamic>.from(result));
  }

  @override
  Future<List<TrendingSearch>> getTrendingSearches({int limit = 12}) async {
    final result = await _client.rpc(
      'get_trending_searches',
      params: {'p_limit': limit},
    );
    if (result is! List) return const [];
    return result
        .map((e) => TrendingSearch.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<List<SavedSearch>> getSavedSearches() async {
    final result = await _client.rpc('get_saved_searches');
    if (result is! List) return const [];
    return result
        .map((e) => SavedSearch.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<void> saveSearch(String query, {String? title}) async {
    await _client.rpc(
      'save_search',
      params: {'p_query': query, 'p_title': title},
    );
  }

  @override
  Future<void> deleteSavedSearch(String query) async {
    await _client.rpc('delete_saved_search', params: {'p_query': query});
  }

  @override
  Future<void> renameSavedSearch(int id, String title) async {
    await _client.rpc(
      'rename_saved_search',
      params: {'p_id': id, 'p_title': title},
    );
  }

  @override
  Future<List<Podcast>> getPersonalFeed({int limit = 12}) async {
    final result = await _client.rpc(
      'get_personal_feed',
      params: {'p_limit': limit, 'p_force': false},
    );
    if (result is! List) return const [];
    return _mapPodcastRows(
      result.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    );
  }

  // ── Interface: following ──────────────────────────────────────────────

  @override
  Future<List<Podcast>> getFollowingPodcasts() =>
      _podcastsForEngagement('podcast_follows');

  @override
  Future<bool> isFollowing(int podcastId) =>
      _engagementExists('podcast_follows', podcastId);

  @override
  Future<void> toggleFollow(int podcastId) =>
      _toggleEngagement('podcast_follows', podcastId);

  // ── Interface: bookmarks ──────────────────────────────────────────────

  @override
  Future<List<Podcast>> getBookmarkedPodcasts() =>
      _podcastsForEngagement('bookmarks', contentType: 'podcast');

  @override
  Future<bool> isBookmarked(int podcastId) =>
      _engagementExists('bookmarks', podcastId, contentType: 'podcast');

  @override
  Future<void> toggleBookmark(int podcastId) =>
      _toggleEngagement('bookmarks', podcastId, contentType: 'podcast');

  // ── Interface: likes ──────────────────────────────────────────────────

  @override
  Future<List<Podcast>> getLikedPodcasts() =>
      _podcastsForEngagement('likes', contentType: 'podcast');

  @override
  Future<bool> isLiked(int podcastId) =>
      _engagementExists('likes', podcastId, contentType: 'podcast');

  @override
  Future<void> toggleLike(int podcastId) =>
      _toggleEngagement('likes', podcastId, contentType: 'podcast');

  // ── Engagement helpers ────────────────────────────────────────────────

  Future<List<Podcast>> _podcastsForEngagement(
    String table, {
    String? contentType,
  }) async {
    final uid = _userId;
    // podcast_follows stores `podcast_id`; bookmarks/likes store
    // `content_id` — select only the column that exists on the table.
    final column = contentType == null ? 'podcast_id' : 'content_id';
    var query = _client.from(table).select(column).eq('user_id', uid);
    if (contentType != null) {
      query = query.eq('content_type', contentType);
    }
    final rows = await query;
    final podcastIds = rows
        .map((r) => r[column] as String?)
        .whereType<String>()
        .toList();
    if (podcastIds.isEmpty) return const [];
    final podcastRows = await _client
        .from('podcasts')
        .select(_podcastColumns.join(','))
        .inFilter('Id', podcastIds);
    return _mapPodcastRows(podcastRows);
  }

  Future<bool> _engagementExists(
    String table,
    int podcastId, {
    String? contentType,
  }) async {
    final uuid = await _podcastUuidByPublicId(podcastId);
    if (uuid == null) return false;
    final uid = _userId;
    // podcast_follows has a composite PK (no `id`); bookmarks/likes have `id`.
    final column = contentType == null ? 'podcast_id' : 'id';
    var query = _client
        .from(table)
        .select(column)
        .eq('user_id', uid);
    if (contentType != null) {
      query = query
          .eq('content_type', contentType)
          .eq('content_id', uuid);
    } else {
      query = query.eq('podcast_id', uuid);
    }
    final res = await query.limit(1);
    return res.isNotEmpty;
  }

  Future<void> _toggleEngagement(
    String table,
    int podcastId, {
    String? contentType,
  }) async {
    final uuid = await _podcastUuidByPublicId(podcastId);
    if (uuid == null) return;
    final uid = _userId;

    if (contentType == null) {
      // podcast_follows: composite PK (user_id, podcast_id).
      final existing = await _client
          .from(table)
          .select('podcast_id')
          .eq('user_id', uid)
          .eq('podcast_id', uuid)
          .maybeSingle();
      if (existing != null) {
        await _client
            .from(table)
            .delete()
            .eq('user_id', uid)
            .eq('podcast_id', uuid);
      } else {
        await _client.from(table).insert({'user_id': uid, 'podcast_id': uuid});
      }
      return;
    }

    // bookmarks / likes: unique (user_id, content_type, content_id).
    final existing = await _client
        .from(table)
        .select('id')
        .eq('user_id', uid)
        .eq('content_type', contentType)
        .eq('content_id', uuid)
        .maybeSingle();
    if (existing != null) {
      await _client
          .from(table)
          .delete()
          .eq('user_id', uid)
          .eq('content_type', contentType)
          .eq('content_id', uuid);
    } else {
      await _client.from(table).insert({
        'user_id': uid,
        'content_type': contentType,
        'content_id': uuid,
      });
    }
  }

  // ── Interface: play counts / continue listening / history ──────────────

  @override
  Future<void> recordPlay(
    int episodeId, {
    Duration? position,
    Duration? duration,
  }) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return;
    await _client.rpc('record_play', params: {
      'p_episode_id': uuid,
      'p_position_seconds': position?.inSeconds ?? 0,
      'p_duration_seconds': duration?.inSeconds ?? 0,
    });
  }

  @override
  Future<void> savePosition(
    int episodeId, {
    required Duration position,
    Duration? duration,
  }) async {
    final episodeUuid = await _episodeUuidByPublicId(episodeId);
    if (episodeUuid == null) return;
    final row = await _client
        .from('episodes')
        .select('"PodcastId"')
        .eq('"Id"', episodeUuid)
        .maybeSingle();
    final podcastUuid = row?['PodcastId'] as String?;
    if (podcastUuid == null) return;
    final durationSeconds = duration?.inSeconds ?? 0;
    await _client.from('listening_history').upsert(
      {
        'user_id': _userId,
        'episode_id': episodeUuid,
        'podcast_id': podcastUuid,
        'position_seconds': position.inSeconds,
        'duration_seconds': durationSeconds,
        'progress': durationSeconds > 0
            ? (position.inSeconds / durationSeconds).clamp(0.0, 1.0)
            : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,episode_id',
    );
  }

  @override
  Future<List<Episode>> getContinueListening() =>
      _historyEpisodes(inProgressOnly: true);

  @override
  Future<List<Episode>> getHistory() => _historyEpisodes();

  Future<List<Episode>> _historyEpisodes({bool inProgressOnly = false}) async {
    final uid = _userId;
    var query = _client
        .from('listening_history')
        .select('episode_id')
        .eq('user_id', uid);
    if (inProgressOnly) {
      query = query.gt('progress', 0).lt('progress', 1);
    }
    final rows = await query.order('updated_at', ascending: false);
    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    return _fetchEpisodes(episodeUuids: episodeIds);
  }

  @override
  Future<List<LibraryHistoryEntry>> getHistoryEntries() async {
    final uid = _userId;
    final rows = await _client
        .from('listening_history')
        .select(
            'episode_id,podcast_id,position_seconds,duration_seconds,updated_at')
        .eq('user_id', uid)
        .order('updated_at', ascending: false)
        .limit(100);
    if (rows.isEmpty) return const [];

    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    final episodeRows = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .inFilter('Id', episodeIds);
    final byUuid = {
      for (final r in episodeRows) r['Id'] as String: r,
    };

    // Resolve podcasts in one batched query.
    final podcastUuids = rows
        .map((r) => r['podcast_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final podcastsByPublicId = <int, Podcast>{};
    if (podcastUuids.isNotEmpty) {
      final podcastRows = await _client
          .from('podcasts')
          .select(_podcastColumns.join(','))
          .inFilter('Id', podcastUuids);
      final mapped = await _mapPodcastRows(podcastRows);
      for (var i = 0; i < podcastRows.length && i < mapped.length; i++) {
        podcastsByPublicId[(podcastRows[i]['PublicId'] as num).toInt()] =
            mapped[i];
      }
    }

    final result = <LibraryHistoryEntry>[];
    for (final row in rows) {
      final eid = row['episode_id'] as String?;
      final episodeRow = eid == null ? null : byUuid[eid];
      if (episodeRow == null) continue;
      final episode = _episodeFromRow(episodeRow);
      if (episode.id == null) continue;
      result.add(LibraryHistoryEntry(
        episode: episode,
        podcast: podcastsByPublicId[episode.id],
        position:
            Duration(seconds: (row['position_seconds'] as num?)?.toInt() ?? 0),
        duration:
            Duration(seconds: (row['duration_seconds'] as num?)?.toInt() ?? 0),
        playedAt: dbDateTime(row['updated_at']),
      ));
    }
    return result;
  }

  @override
  Future<void> removeHistoryEntry(int episodeId) async {
    await _client.rpc(
      'delete_listening_history_entry',
      params: {'p_episode_public_id': episodeId},
    );
  }

  @override
  Future<void> clearHistory() async {
    await _client.rpc('clear_listening_history');
  }

  // ── Interface: downloads ───────────────────────────────────────────────

  @override
  Future<List<Episode>> getDownloadedEpisodes() async {
    final uid = _userId;
    final rows = await _client
        .from('episode_downloads')
        .select('episode_id')
        .eq('user_id', uid);
    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    return _fetchEpisodes(episodeUuids: episodeIds);
  }

  @override
  Future<List<LibraryDownload>> getDownloadedEntries() async {
    final uid = _userId;
    final rows = await _client
        .from('episode_downloads')
        .select('episode_id')
        .eq('user_id', uid)
        .order('downloaded_at', ascending: false)
        .limit(100);
    if (rows.isEmpty) return const [];
    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    final episodeRows = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .inFilter('Id', episodeIds);
    final byUuid = {
      for (final r in episodeRows) r['Id'] as String: r,
    };

    final podcastUuids = episodeRows
        .map((r) => r['PodcastId'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final podcastsByUuid = <String, Podcast>{};
    if (podcastUuids.isNotEmpty) {
      final podcastRows = await _client
          .from('podcasts')
          .select(_podcastColumns.join(','))
          .inFilter('Id', podcastUuids);
      final mapped = await _mapPodcastRows(podcastRows);
      for (var i = 0; i < podcastRows.length && i < mapped.length; i++) {
        podcastsByUuid[podcastRows[i]['Id'] as String] = mapped[i];
      }
    }

    final result = <LibraryDownload>[];
    for (final row in rows) {
      final eid = row['episode_id'] as String?;
      final episodeRow = eid == null ? null : byUuid[eid];
      if (episodeRow == null) continue;
      final episode = _episodeFromRow(episodeRow);
      if (episode.id == null) continue;
      final podcast = podcastsByUuid[episodeRow['PodcastId'] as String?];
      if (podcast == null) continue;
      result.add(LibraryDownload(podcast: podcast, episode: episode));
    }
    return result;
  }

  @override
  Future<bool> isDownloaded(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return false;
    final res = await _client
        .from('episode_downloads')
        .select('episode_id')
        .eq('user_id', _userId)
        .eq('episode_id', uuid)
        .limit(1);
    return res.isNotEmpty;
  }

  @override
  Future<void> toggleDownload(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return;
    final uid = _userId;
    final existing = await _client
        .from('episode_downloads')
        .select('episode_id')
        .eq('user_id', uid)
        .eq('episode_id', uuid)
        .limit(1)
        .maybeSingle();
    if (existing != null) {
      await _client
          .from('episode_downloads')
          .delete()
          .eq('user_id', uid)
          .eq('episode_id', uuid);
    } else {
      await _client
          .from('episode_downloads')
          .insert({'user_id': uid, 'episode_id': uuid});
    }
  }

  // ── Episode engagement ────────────────────────────────────────────────

  /// Generic exists-check for episode content engagement rows
  /// (`content_type = 'episode'`).
  Future<bool> _episodeEngagementExists(String table, int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return false;
    final rows = await _client
        .from(table)
        .select('id')
        .eq('user_id', _userId)
        .eq('content_type', 'episode')
        .eq('content_id', uuid)
        .limit(1);
    return rows.isNotEmpty;
  }

  /// Generic toggle for episode content engagement rows.
  Future<void> _toggleEpisodeEngagement(String table, int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return;
    final uid = _userId;
    final existing = await _client
        .from(table)
        .select('id')
        .eq('user_id', uid)
        .eq('content_type', 'episode')
        .eq('content_id', uuid)
        .limit(1)
        .maybeSingle();
    if (existing != null) {
      await _client
          .from(table)
          .delete()
          .eq('user_id', uid)
          .eq('content_type', 'episode')
          .eq('content_id', uuid);
    } else {
      await _client.from(table).insert({
        'user_id': uid,
        'content_type': 'episode',
        'content_id': uuid,
      });
    }
  }

  @override
  Future<bool> isEpisodeLiked(int episodeId) =>
      _episodeEngagementExists('likes', episodeId);

  @override
  Future<void> toggleEpisodeLike(int episodeId) =>
      _toggleEpisodeEngagement('likes', episodeId);

  @override
  Future<bool> isEpisodeBookmarked(int episodeId) =>
      _episodeEngagementExists('bookmarks', episodeId);

  @override
  Future<void> toggleEpisodeBookmark(int episodeId) =>
      _toggleEpisodeEngagement('bookmarks', episodeId);

  // ── Playback resume / recently played ─────────────────────────────────

  @override
  Future<Duration> getResumePosition(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return Duration.zero;
    final row = await _client
        .from('listening_history')
        .select('position_seconds')
        .eq('user_id', _userId)
        .eq('episode_id', uuid)
        .maybeSingle();
    return Duration(seconds: (row?['position_seconds'] as num?)?.toInt() ?? 0);
  }

  @override
  Future<List<Episode>> getRecentlyPlayed() async {
    final uid = _userId;
    final rows = await _client
        .from('listening_history')
        .select('episode_id')
        .eq('user_id', uid)
        .order('updated_at', ascending: false)
        .limit(20);
    final episodeIds = rows
        .map((r) => r['episode_id'] as String?)
        .whereType<String>()
        .toList();
    return _fetchEpisodes(episodeUuids: episodeIds);
  }

  // ── Episode statistics ────────────────────────────────────────────────

  @override
  Future<EpisodeStats?> getEpisodeStats(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return null;
    final result = await _client.rpc(
      'get_episode_stats',
      params: {'p_episode_id': uuid},
    );
    if (result == null || result is! Map) return null;
    final map = Map<String, dynamic>.from(result);

    return EpisodeStats(
      episodeId: (map['public_id'] as num?)?.toInt() ?? episodeId,
      plays: (map['plays'] as num?)?.toInt() ?? 0,
      likes: (map['likes'] as num?)?.toInt() ?? 0,
      comments: (map['comments'] as num?)?.toInt() ?? 0,
      downloads: (map['downloads'] as num?)?.toInt() ?? 0,
      bookmarks: (map['bookmarks'] as num?)?.toInt() ?? 0,
      duration: Duration(seconds: (map['duration_seconds'] as num?)?.toInt() ?? 0),
      // jsonb serializes timestamps as ISO-8601 strings.
      publishedAt: DateTime.tryParse(map['published_at'] as String? ?? ''),
      status: map['status'] as String?,
    );
  }

  // ── Waveform metadata ─────────────────────────────────────────────────

  @override
  Future<List<double>?> getWaveform(int episodeId) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return null;
    final row = await _client
        .from('episodes')
        .select('"WaveformData"')
        .eq('"Id"', uuid)
        .maybeSingle();
    final raw = row?['WaveformData'];
    if (raw == null) return null;
    return (raw as List).map((e) => (e as num).toDouble()).toList();
  }

  @override
  Future<void> saveWaveform(int episodeId, List<double> waveform) async {
    final uuid = await _episodeUuidByPublicId(episodeId);
    if (uuid == null) return;
    await _client
        .from('episodes')
        .update({'"WaveformData"': waveform})
        .eq('"Id"', uuid);
  }
}

// ── Formatting helpers ───────────────────────────────────────────────────

/// Parses a PostgREST interval (e.g. `"00:42:00"`, `"42:00"` or `"PT42M"`)
/// into whole minutes.
int _intervalMinutes(Object? value) => _intervalSeconds(value) ~/ 60;

/// Parses a PostgREST interval (e.g. `"00:42:00"`, `"42:00"` or `"PT42M"`)
/// into whole seconds.
int _intervalSeconds(Object? value) {
  if (value == null) return 0;
  final s = value.toString().trim();
  if (s.isEmpty) return 0;
  final iso = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?').firstMatch(s);
  if (iso != null && s.startsWith('PT')) {
    final h = int.tryParse(iso.group(1) ?? '') ?? 0;
    final m = int.tryParse(iso.group(2) ?? '') ?? 0;
    final sec = int.tryParse(iso.group(3) ?? '') ?? 0;
    return h * 3600 + m * 60 + sec;
  }
  final parts = s.split(':');
  if (parts.length >= 3) {
    final h = int.tryParse(parts[parts.length - 3]) ?? 0;
    final m = int.tryParse(parts[parts.length - 2]) ?? 0;
    final sec = int.tryParse(parts[parts.length - 1]) ?? 0;
    return h * 3600 + m * 60 + sec;
  }
  if (parts.length == 2) {
    return int.tryParse(parts[0])! * 60 + (int.tryParse(parts[1]) ?? 0);
  }
  return int.tryParse(s) ?? 0;
}

/// Formats whole minutes as `"42 min"` / `"1h 5m"` / `"—"`.
String _formatMinutes(int minutes) {
  if (minutes <= 0) return '—';
  if (minutes >= 60) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
  return '$minutes min';
}

/// Formats a count like the mock data: `2.4M`, `980K`, `124K`, `42`.
String _formatCount(int value) {
  if (value >= 1000000) {
    final m = value / 1000000;
    return '${m >= 10 ? m.round() : (m * 10).round() / 10}M';
  }
  if (value >= 1000) {
    final k = value / 1000;
    return '${k >= 100 ? k.round() : (k * 10).round() / 10}K';
  }
  return '$value';
}

/// Formats a timestamp like the mock data: `Aug 1, 2026`.
String _formatDate(DateTime? date) {
  if (date == null) return '';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

// ── Riverpod providers ────────────────────────────────────────────────

final podcastRepositoryProvider = Provider<PodcastRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePodcastRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockPodcastRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
