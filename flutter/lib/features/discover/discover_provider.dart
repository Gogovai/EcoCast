import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show
        PostgresChangeEvent,
        PostgresChangePayload,
        RealtimeChannel,
        SupabaseClient;

import '../../core/config/supabase_config.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/offline_cache_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart' show Creator, Podcast;
import 'discover_models.dart';

// ═══════════════════════════════════════════════════════════════════
// Discover data layer.
//
// Every section reads real repository data (Supabase-backed when a client
// is configured), supports loading / empty / error / offline (cached) /
// retry, and refreshes in place. Search history is persistent (capped at
// 20, backend-synced) with a local Hive mirror so it survives offline.
// ═══════════════════════════════════════════════════════════════════

// ── Offline cache helpers ───────────────────────────────────────────

class DiscoverCachePayload {
  const DiscoverCachePayload({
    this.categories,
    this.hashtags,
    this.collections,
    this.shelves,
    this.languages,
    this.trendingSearches,
    this.trendingRooms,
    this.lastResults,
    this.cachedAt,
  });

  final List<DiscoverCategory>? categories;
  final List<DiscoverHashtag>? hashtags;
  final List<FeaturedCollection>? collections;
  final DiscoverShelves? shelves;
  final List<String>? languages;

  /// Trending searches (rolling 24h) — cached for offline browse.
  final List<TrendingSearch>? trendingSearches;

  /// Trending live rooms — cached so "Live Now" renders offline.
  final List<DiscoverLiveRoom>? trendingRooms;

  /// Last committed search results — offline search fallback.
  final DiscoverSearchResults? lastResults;
  final DateTime? cachedAt;
}

Future<DiscoverCachePayload?> loadDiscoverCache(
  OfflineCacheRepository cache,
) async {
  try {
    final entry = await cache.read<Map<String, dynamic>>(
      CacheArea.discover,
      'discover',
    );
    if (entry == null) return null;
    final data = entry.data;
    List<T>? list<T>(String key, T Function(Map<String, dynamic>) fromJson) {
      final raw = data[key];
      if (raw is! List) return null;
      return raw
          .map((e) => fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }

    // Podcast shelves are not serialized (fresh network fetch on launch);
    // the browse metadata (categories / hashtags / collections / languages /
    // trending searches / trending rooms / last results) is what keeps the
    // screen usable offline.
    return DiscoverCachePayload(
      categories: list('categories', DiscoverCategory.fromJson),
      hashtags: list('hashtags', DiscoverHashtag.fromJson),
      collections: list('collections', FeaturedCollection.fromJson),
      languages: (data['languages'] as List?)?.cast<String>(),
      trendingSearches: list('trending_searches', TrendingSearch.fromJson),
      trendingRooms: list('trending_rooms', DiscoverLiveRoom.fromJson),
      lastResults: data['last_results'] is Map
          ? DiscoverSearchResults.fromJson(
              Map<String, dynamic>.from(data['last_results'] as Map),
            )
          : null,
      cachedAt: entry.cachedAt,
    );
  } catch (_) {
    return null;
  }
}

Future<void> saveDiscoverCache(
  OfflineCacheRepository cache,
  DiscoverCachePayload payload,
) async {
  try {
    await cache.write<Map<String, dynamic>>(CacheArea.discover, 'discover', {
      'categories': [
        for (final c in payload.categories ?? const <DiscoverCategory>[])
          c.toJson(),
      ],
      'hashtags': [
        for (final h in payload.hashtags ?? const <DiscoverHashtag>[])
          h.toJson(),
      ],
      'collections': [
        for (final c in payload.collections ?? const <FeaturedCollection>[])
          c.toJson(),
      ],
      'languages': payload.languages ?? const [],
      'trending_searches': [
        for (final t in payload.trendingSearches ?? const <TrendingSearch>[])
          t.toJson(),
      ],
      'trending_rooms': [
        for (final r in payload.trendingRooms ?? const <DiscoverLiveRoom>[])
          r.toJson(),
      ],
      'last_results': payload.lastResults?.toJson(),
    });
  } catch (_) {
    // Best-effort cache — never surface a persistence failure.
  }
}

/// Key under which search history is mirrored locally (user-owned, TTL zero).
const String _searchHistoryCacheKey = 'search_history';

// ── Categories (DB, cached) ─────────────────────────────────────────

final discoverCategoriesProvider = FutureProvider<List<DiscoverCategory>>((
  ref,
) async {
  final cached = ref.watch(discoverCacheProvider).value?.categories;
  try {
    final categories = await ref
        .watch(podcastRepositoryProvider)
        .getDiscoverCategories();
    unawaited(_updateDiscoverCache(ref, categories: categories));
    return categories;
  } catch (_) {
    if (cached != null && cached.isNotEmpty) return cached;
    rethrow;
  }
});

// ── Trending hashtags (DB, realtime) ────────────────────────────────

/// Bumped by the realtime channels whenever trending inputs change. The
/// trending providers watch this instead of the channel providers they
/// otherwise keep alive, so the channels can refresh them without Riverpod's
/// circular-dependency guard firing.
final _trendVersionProvider = NotifierProvider<_TrendVersionNotifier, int>(
  _TrendVersionNotifier.new,
);

class _TrendVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final trendingHashtagsProvider = FutureProvider<List<DiscoverHashtag>>((
  ref,
) async {
  // Keep the realtime channel alive: any hashtag change re-fetches.
  ref.watch(_hashtagChannelProvider);
  ref.watch(_trendVersionProvider);
  final cached = ref.watch(discoverCacheProvider).value?.hashtags;
  try {
    final hashtags = await ref
        .watch(podcastRepositoryProvider)
        .getTrendingHashtags();
    unawaited(_updateDiscoverCache(ref, hashtags: hashtags));
    return hashtags;
  } catch (_) {
    if (cached != null && cached.isNotEmpty) return cached;
    rethrow;
  }
});

final _hashtagChannelProvider = Provider<RealtimeChannelHandle?>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) return null;
  final handle = RealtimeChannelHandle(client, ref);
  handle.ensure();
  ref.onDispose(handle.dispose);
  return handle;
});

// ── Sprint 12: trending / trending searches (realtime) ────────────────

/// Backend-computed trending across every content type (rolling 7-day
/// windows). Realtime-invalidated by live-room + hashtag changes.
final FutureProvider<TrendingResults> trendingProvider =
    FutureProvider<TrendingResults>((ref) async {
      ref.watch(_discoverTrendChannelProvider);
      ref.watch(_trendVersionProvider);
      final cached = ref.watch(discoverCacheProvider).value;
      try {
        final trending = await ref
            .watch(podcastRepositoryProvider)
            .getTrending();
        unawaited(_updateDiscoverCache(ref, trendingRooms: trending.liveRooms));
        return trending;
      } catch (_) {
        // Offline: rebuild a minimal trending payload from the cached rooms /
        // hashtags / categories so the section still renders.
        final payload = cached;
        if (payload != null && (payload.trendingRooms?.isNotEmpty ?? false)) {
          return TrendingResults(
            liveRooms: payload.trendingRooms!,
            hashtags: payload.hashtags ?? const [],
            categories: payload.categories ?? const [],
          );
        }
        rethrow;
      }
    });

/// Trending searches within a rolling 24h window. Realtime-invalidated by
/// `search_trends` changes.
final FutureProvider<List<TrendingSearch>> trendingSearchesProvider =
    FutureProvider<List<TrendingSearch>>((ref) async {
      ref.watch(_discoverTrendChannelProvider);
      ref.watch(_trendVersionProvider);
      final cached = ref.watch(discoverCacheProvider).value?.trendingSearches;
      try {
        final searches = await ref
            .watch(podcastRepositoryProvider)
            .getTrendingSearches();
        unawaited(_updateDiscoverCache(ref, trendingSearches: searches));
        return searches;
      } catch (_) {
        if (cached != null && cached.isNotEmpty) return cached;
        rethrow;
      }
    });

/// Public room/hashtag changes refresh the aggregate trend RPC results.
/// Raw search events remain private and are never subscribed to by clients.
final Provider<RealtimeChannelHandle?> _discoverTrendChannelProvider =
    Provider<RealtimeChannelHandle?>((ref) {
      ref.watch(currentUserProvider.select((user) => user?.id));
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) return null;
      // Bump the version counter on a fresh microtask: invalidating
      // `trendingProvider` / `trendingSearchesProvider` directly is impossible
      // here because they watch this channel provider (Riverpod's
      // circular-dependency guard throws CircularDependencyError).
      var active = true;
      void refreshAggregates() => scheduleMicrotask(() {
        if (active && ref.mounted) {
          ref.read(_trendVersionProvider.notifier).bump();
        }
      });
      final network = ConnectivityPlusNetworkStatus();
      final subscription = network.onChanged.listen((online) {
        if (online) refreshAggregates();
      });
      final handle = RealtimeChannelHandle(
        client,
        ref,
        onLiveRoom: (_) => refreshAggregates(),
      );
      handle.ensure();
      ref.onDispose(() {
        active = false;
        handle.dispose();
        unawaited(subscription.cancel());
        unawaited(network.dispose());
      });
      return handle;
    });

// ── Type-ahead suggestions ────────────────────────────────────────────

/// Prefix + recent + trending suggestions for the current query. Empty-safe
/// and network-failure-safe (never blocks the search field).
final searchSuggestionsProvider =
    FutureProvider.family<SearchSuggestionSet, String>((ref, query) async {
      final q = query.trim();
      if (q.isEmpty) return const SearchSuggestionSet();
      try {
        return await ref
            .watch(podcastRepositoryProvider)
            .getSearchSuggestions(q);
      } catch (_) {
        return const SearchSuggestionSet();
      }
    });

// ── Saved searches (owner-only, local mirror) ─────────────────────────

class SavedSearchesNotifier extends AsyncNotifier<List<SavedSearch>> {
  static const String _cacheKey = 'saved_searches';

  @override
  Future<List<SavedSearch>> build() async {
    final cache = ref.watch(offlineCacheRepositoryProvider);
    final local = await _readLocal(cache);
    if (!ref.mounted ||
        !identical(ref.read(offlineCacheRepositoryProvider), cache))
      return const [];
    if (local.isNotEmpty) {
      // Seed instantly; refresh from the backend in the background.
      unawaited(_syncFromBackend(cache));
      return local;
    }
    try {
      final saved = await ref
          .watch(podcastRepositoryProvider)
          .getSavedSearches();
      if (!ref.mounted ||
          !identical(ref.read(offlineCacheRepositoryProvider), cache))
        return const [];
      unawaited(_writeLocal(cache, saved));
      final existing = state.value;
      if (existing != null && existing.isNotEmpty) {
        return _merge(existing, saved);
      }
      return saved;
    } catch (_) {
      return local;
    }
  }

  Future<void> _syncFromBackend(OfflineCacheRepository cache) async {
    try {
      final saved = await ref
          .read(podcastRepositoryProvider)
          .getSavedSearches();
      if (!ref.mounted ||
          !identical(ref.read(offlineCacheRepositoryProvider), cache))
        return;
      final merged = _merge(state.value ?? const [], saved);
      await _writeLocal(cache, merged);
      if (ref.mounted &&
          identical(ref.read(offlineCacheRepositoryProvider), cache) &&
          state.hasValue) {
        state = AsyncData(merged);
      }
    } catch (_) {
      // Offline — keep the local mirror.
    }
  }

  /// Saves a search (deduped, most recent first). Optimistic; backend
  /// upsert is best-effort.
  Future<void> save(String query, {String? title}) async {
    final q = query.trim();
    if (q.isEmpty) return;
    final cache = ref.read(offlineCacheRepositoryProvider);
    final current = [...(state.value ?? const <SavedSearch>[])];
    final merged = [
      SavedSearch(
        id: _localId(q),
        query: q,
        title: (title == null || title.trim().isEmpty) ? q : title.trim(),
      ),
      ...current.where((s) => s.query.toLowerCase() != q.toLowerCase()),
    ];
    state = AsyncData(merged);
    unawaited(_writeLocal(cache, merged));
    unawaited(
      ref
          .read(podcastRepositoryProvider)
          .saveSearch(q, title: title)
          .catchError((_) => const []),
    );
  }

  Future<void> remove(String query) async {
    final cache = ref.read(offlineCacheRepositoryProvider);
    final current = [...(state.value ?? const <SavedSearch>[])]
      ..removeWhere((s) => s.query.toLowerCase() == query.trim().toLowerCase());
    state = AsyncData(current);
    unawaited(_writeLocal(cache, current));
    unawaited(
      ref
          .read(podcastRepositoryProvider)
          .deleteSavedSearch(query)
          .catchError((_) => const []),
    );
  }

  Future<void> rename(int id, String title) async {
    final cache = ref.read(offlineCacheRepositoryProvider);
    final current = [...(state.value ?? const <SavedSearch>[])];
    final index = current.indexWhere((s) => s.id == id);
    if (index == -1) return;
    final s = current[index];
    current[index] = SavedSearch(
      id: s.id,
      query: s.query,
      title: title.trim().isEmpty ? s.query : title.trim(),
      createdAt: s.createdAt,
    );
    state = AsyncData(current);
    unawaited(_writeLocal(cache, current));
    unawaited(
      ref
          .read(podcastRepositoryProvider)
          .renameSavedSearch(id, title)
          .catchError((_) => const []),
    );
  }

  static int _localId(String query) => query.hashCode & 0x7fffffff;

  static List<SavedSearch> _merge(
    List<SavedSearch> local,
    List<SavedSearch> backend,
  ) {
    final seen = <String>{};
    final result = <SavedSearch>[];
    for (final s in [...local, ...backend]) {
      final key = s.query.toLowerCase();
      if (seen.add(key)) result.add(s);
    }
    return result;
  }

  static Future<List<SavedSearch>> _readLocal(
    OfflineCacheRepository cache,
  ) async {
    try {
      final raw = await cache.readData<List>(CacheArea.history, _cacheKey);
      if (raw == null) return const [];
      return raw
          .map((e) => SavedSearch.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _writeLocal(
    OfflineCacheRepository cache,
    List<SavedSearch> saved,
  ) async {
    try {
      await cache.write<List<Map<String, dynamic>>>(
        CacheArea.history,
        _cacheKey,
        [for (final s in saved) s.toJson()],
        ttl: Duration.zero,
      );
    } catch (_) {
      // Best-effort mirror.
    }
  }
}

final savedSearchesProvider =
    AsyncNotifierProvider<SavedSearchesNotifier, List<SavedSearch>>(
      SavedSearchesNotifier.new,
    );

// ── Personal feed (recommendation_cache-backed) ───────────────────────

/// Personalized "For You" feed served from the server-side recommendation
/// cache (computed once per 6h, owner-scoped). Falls back to the curated
/// recommended shelf when the RPC is unavailable.
final personalFeedProvider = FutureProvider<List<Podcast>>((ref) async {
  try {
    return await ref.watch(podcastRepositoryProvider).getPersonalFeed();
  } catch (_) {
    final shelves = await ref.read(discoverShelvesProvider.future);
    return shelves.recommended;
  }
});

// ── Featured collections (DB, cached) ───────────────────────────────

final featuredCollectionsProvider = FutureProvider<List<FeaturedCollection>>((
  ref,
) async {
  final cached = ref.watch(discoverCacheProvider).value?.collections;
  try {
    final collections = await ref
        .watch(podcastRepositoryProvider)
        .getFeaturedCollections();
    unawaited(_updateDiscoverCache(ref, collections: collections));
    return collections;
  } catch (_) {
    if (cached != null && cached.isNotEmpty) return cached;
    rethrow;
  }
});

// ── Discovery shelves ───────────────────────────────────────────────

final discoverShelvesProvider = FutureProvider<DiscoverShelves>((ref) async {
  try {
    return await ref.watch(podcastRepositoryProvider).getDiscoverShelves();
  } catch (_) {
    return const DiscoverShelves();
  }
});

// ── Languages (filter options) ──────────────────────────────────────

final discoverLanguagesProvider = FutureProvider<List<String>>((ref) async {
  final cached = ref.watch(discoverCacheProvider).value?.languages;
  try {
    final languages = await ref
        .watch(podcastRepositoryProvider)
        .getPodcastLanguages();
    unawaited(_updateDiscoverCache(ref, languages: languages));
    return languages;
  } catch (_) {
    if (cached != null && cached.isNotEmpty) return cached;
    rethrow;
  }
});

// ── Popular creators (real ranking, shared with Home) ───────────────

final discoverCreatorsProvider = FutureProvider<List<Creator>>((ref) async {
  try {
    return await ref.watch(podcastRepositoryProvider).getPopularCreators();
  } catch (_) {
    return const [];
  }
});

// ── Search history (persistent, backend-synced) ─────────────────────

class SearchHistoryNotifier extends AsyncNotifier<List<SearchHistoryEntry>> {
  @override
  Future<List<SearchHistoryEntry>> build() async {
    // Seed from the local mirror first so history is instant + offline.
    final cache = ref.watch(offlineCacheRepositoryProvider);
    final local = await _readLocal(cache);
    if (!ref.mounted ||
        !identical(ref.read(offlineCacheRepositoryProvider), cache))
      return const [];
    if (local.isNotEmpty) {
      // Refresh from the backend in the background; fall back to local.
      unawaited(_syncFromBackend(cache));
      return local;
    }
    try {
      final history = await ref
          .watch(podcastRepositoryProvider)
          .getSearchHistory();
      if (!ref.mounted ||
          !identical(ref.read(offlineCacheRepositoryProvider), cache))
        return const [];
      // Persist the mirror in the background — never block provider
      // resolution on Hive I/O (hangs under test FakeAsync zones).
      unawaited(_writeLocal(cache, history));
      // A commit (add) may have set state while the fetch was in flight —
      // merge so the fresh entry is never clobbered by a stale backend read.
      final existing = state.value;
      if (existing != null && existing.isNotEmpty) {
        return _merge(history, existing, preferBackend: false);
      }
      return history;
    } catch (_) {
      return local;
    }
  }

  Future<void> _syncFromBackend(OfflineCacheRepository cache) async {
    try {
      final history = await ref
          .read(podcastRepositoryProvider)
          .getSearchHistory();
      if (!ref.mounted ||
          !identical(ref.read(offlineCacheRepositoryProvider), cache))
        return;
      final merged = _merge(
        history,
        state.value ?? [],
        // Prefer the newest timestamp order: backend first, then local.
        preferBackend: true,
      );
      await _writeLocal(cache, merged);
      if (ref.mounted &&
          identical(ref.read(offlineCacheRepositoryProvider), cache) &&
          state.hasValue) {
        state = AsyncData(merged);
      }
    } catch (_) {
      // Offline — keep the local mirror.
    }
  }

  /// Adds a query (deduped, most recent first, capped at 20).
  Future<void> add(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    final cache = ref.read(offlineCacheRepositoryProvider);
    final current = [...(state.value ?? const <SearchHistoryEntry>[])];
    final keptPin = <String>{
      for (final e in current)
        if (e.isPinned) e.query.toLowerCase(),
    };
    final merged = [
      SearchHistoryEntry(query: q, isPinned: keptPin.contains(q.toLowerCase())),
      ...current.where((e) => e.query.toLowerCase() != q.toLowerCase()),
    ];
    final capped = merged.take(20).toList();
    state = AsyncData(_sort(capped));
    // Local mirror + backend sync are best-effort background writes.
    unawaited(_writeLocal(cache, _sort(capped)));
    unawaited(
      ref
          .read(podcastRepositoryProvider)
          .addSearchHistory(q)
          .catchError((_) => const []),
    );
  }

  /// Pins / unpins an entry so it sorts first and survives the 20 cap.
  Future<void> setPinned(String query, {required bool pinned}) async {
    final cache = ref.read(offlineCacheRepositoryProvider);
    final current = [...(state.value ?? const <SearchHistoryEntry>[])];
    final key = query.trim().toLowerCase();
    final updated = current
        .map(
          (e) => e.query.toLowerCase() == key
              ? SearchHistoryEntry(query: e.query, isPinned: pinned)
              : e,
        )
        .toList();
    // Pinning a query that is not in the list yet still persists the intent
    // so a future search of it renders pinned.
    if (!updated.any((e) => e.query.toLowerCase() == key)) {
      updated.add(SearchHistoryEntry(query: query.trim(), isPinned: pinned));
    }
    final sorted = _sort(updated);
    state = AsyncData(sorted);
    unawaited(_writeLocal(cache, sorted));
    unawaited(
      ref
          .read(podcastRepositoryProvider)
          .setSearchPinned(query, pinned: pinned)
          .catchError((_) => const []),
    );
  }

  Future<void> remove(String query) async {
    final cache = ref.read(offlineCacheRepositoryProvider);
    final current = [...(state.value ?? const <SearchHistoryEntry>[])]
      ..removeWhere((e) => e.query.toLowerCase() == query.trim().toLowerCase());
    state = AsyncData(current);
    unawaited(_writeLocal(cache, current));
    unawaited(
      ref
          .read(podcastRepositoryProvider)
          .deleteSearchHistory(query)
          .catchError((_) => const []),
    );
  }

  Future<void> clear() async {
    final cache = ref.read(offlineCacheRepositoryProvider);
    state = const AsyncData([]);
    unawaited(_writeLocal(cache, const []));
    unawaited(
      ref
          .read(podcastRepositoryProvider)
          .clearSearchHistory()
          .catchError((_) => const []),
    );
  }

  /// Partition by pin state while preserving the list's existing
  /// most-recent-first order. Dart's [List.sort] is not stable, so a plain
  /// partition (not sort) keeps recency intact.
  static List<SearchHistoryEntry> _sort(List<SearchHistoryEntry> entries) {
    final pinned = <SearchHistoryEntry>[];
    final rest = <SearchHistoryEntry>[];
    for (final e in entries) {
      (e.isPinned ? pinned : rest).add(e);
    }
    return [...pinned, ...rest];
  }

  static List<SearchHistoryEntry> _merge(
    List<SearchHistoryEntry> backend,
    List<SearchHistoryEntry> local, {
    required bool preferBackend,
  }) {
    final first = preferBackend ? backend : local;
    final second = preferBackend ? local : backend;
    final seen = <String>{};
    final result = <SearchHistoryEntry>[];
    for (final e in [...first, ...second]) {
      final key = e.query.toLowerCase();
      if (seen.add(key)) result.add(e);
      if (result.length >= 20) break;
    }
    return _sort(result);
  }

  static Future<List<SearchHistoryEntry>> _readLocal(
    OfflineCacheRepository cache,
  ) async {
    try {
      final raw = await cache.readData<List>(
        CacheArea.history,
        _searchHistoryCacheKey,
      );
      if (raw == null || raw.isEmpty) return const [];
      // Backwards compatible: legacy mirror stored plain query strings.
      if (raw.every((e) => e is String)) {
        return (raw.cast<String>())
            .map((q) => SearchHistoryEntry(query: q))
            .toList();
      }
      return raw
          .map(
            (e) => SearchHistoryEntry.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .where((e) => e.query.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _writeLocal(
    OfflineCacheRepository cache,
    List<SearchHistoryEntry> history,
  ) async {
    try {
      await cache.write<List<dynamic>>(
        CacheArea.history,
        _searchHistoryCacheKey,
        history.map((e) => e.toJson()).toList(),
        ttl: Duration.zero,
      );
    } catch (_) {
      // Best-effort mirror.
    }
  }
}

final searchHistoryProvider =
    AsyncNotifierProvider<SearchHistoryNotifier, List<SearchHistoryEntry>>(
      SearchHistoryNotifier.new,
    );

// ── Shared cache wiring ─────────────────────────────────────────────

/// Single cached Discover payload, loaded once and shared by every section
/// as the offline / stale-while-revalidate fallback.
final discoverCacheProvider = FutureProvider<DiscoverCachePayload?>((ref) {
  return loadDiscoverCache(ref.watch(offlineCacheRepositoryProvider));
});

Future<void> _updateDiscoverCache(
  Ref ref, {
  List<DiscoverCategory>? categories,
  List<DiscoverHashtag>? hashtags,
  List<FeaturedCollection>? collections,
  List<String>? languages,
  List<TrendingSearch>? trendingSearches,
  List<DiscoverLiveRoom>? trendingRooms,
  DiscoverSearchResults? lastResults,
}) async {
  if (!ref.mounted) return;
  try {
    final cache = ref.read(offlineCacheRepositoryProvider);
    final current = await loadDiscoverCache(cache);
    await saveDiscoverCache(
      cache,
      DiscoverCachePayload(
        categories: categories ?? current?.categories,
        hashtags: hashtags ?? current?.hashtags,
        collections: collections ?? current?.collections,
        languages: languages ?? current?.languages,
        trendingSearches: trendingSearches ?? current?.trendingSearches,
        trendingRooms: trendingRooms ?? current?.trendingRooms,
        lastResults: lastResults ?? current?.lastResults,
        cachedAt: DateTime.now(),
      ),
    );
  } catch (_) {
    // Best-effort cache.
  }
}

/// Saves the last committed search results so an offline re-search can show
/// them with a stale banner.
Future<void> cacheSearchResults(
  OfflineCacheRepository cache,
  DiscoverSearchResults results,
) async {
  try {
    final current = await loadDiscoverCache(cache);
    await saveDiscoverCache(
      cache,
      DiscoverCachePayload(
        categories: current?.categories,
        hashtags: current?.hashtags,
        collections: current?.collections,
        languages: current?.languages,
        trendingSearches: current?.trendingSearches,
        trendingRooms: current?.trendingRooms,
        lastResults: results,
        cachedAt: DateTime.now(),
      ),
    );
  } catch (_) {
    // Best-effort cache.
  }
}

/// Thin wrapper keeping realtime channels alive for Discover. The default
/// handle subscribes to `hashtags` (invalidating [trendingHashtagsProvider]);
/// the shared trend handle additionally listens to public live rooms.
class RealtimeChannelHandle {
  RealtimeChannelHandle(this._client, this._ref, {this.onLiveRoom});

  final SupabaseClient _client;
  final Ref _ref;
  final void Function(PostgresChangePayload payload)? onLiveRoom;
  RealtimeChannel? _channel;
  bool _disposed = false;

  void ensure() {
    if (_disposed || _channel != null) return;
    var channel = _client.channel('discover-hashtags');
    for (final event in PostgresChangeEvent.values) {
      channel = channel.onPostgresChanges(
        event: event,
        schema: 'public',
        table: 'hashtags',
        // Deferred (see above): `trendingHashtagsProvider` watches this
        // channel provider, so a direct invalidate re-enters its build.
        callback: (_) => scheduleMicrotask(() {
          if (!_disposed && _ref.mounted) {
            _ref.read(_trendVersionProvider.notifier).bump();
          }
        }),
      );
    }
    if (onLiveRoom != null) {
      for (final event in PostgresChangeEvent.values) {
        channel = channel.onPostgresChanges(
          event: event,
          schema: 'public',
          table: 'live_audio_rooms',
          callback: onLiveRoom!,
        );
      }
    }
    _channel = channel.subscribe();
  }

  void dispose() {
    _disposed = true;
    final channel = _channel;
    _channel = null;
    if (channel != null) _client.removeChannel(channel);
  }
}
