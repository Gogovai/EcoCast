import 'dart:async';
import '../../repositories/live_refresh.dart';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart' show Color, Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgresChangeEvent, PostgresChangeFilter, PostgresChangeFilterType, RealtimeChannel, SupabaseClient;

import '../../core/config/supabase_config.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/content_filter.dart' as content_filter;
import '../../core/theme/app_colors.dart';
import '../../core/widgets/platform_icon.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_repository.dart';
import '../../repositories/notification_repository.dart';
import '../../repositories/offline_cache_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../discover/discover_data.dart' show discoverCategories;
import 'home_cache.dart';
import 'home_data.dart';
import 'home_models.dart';

/// Content filter provider for explicit content handling
final contentFilterProvider = Provider<content_filter.ContentFilter>(
  (ref) => content_filter.ContentFilter(),
);

/// Age verification status provider
final ageVerificationProvider = content_filter.ageVerificationProvider;

// ═══════════════════════════════════════════════════════════════════
// Home dashboard data layer.
//
// Every section reads real repository data (Supabase-backed when a client
// is configured), supports loading / empty / error / offline (cached) /
// retry, and refreshes in place. Nothing here is hard-coded.
// ═══════════════════════════════════════════════════════════════════

/// Cached Home payload, loaded once and shared by every section as the
/// offline / stale-while-revalidate fallback.
final homeCacheProvider = FutureProvider<HomeCachePayload?>((ref) {
  return loadHomeCache(ref.watch(offlineCacheRepositoryProvider));
});

// ── User information ────────────────────────────────────────────────

/// The signed-in user's Home identity — real display name, username, avatar
/// and creator role straight from the database (`users` / `profiles` /
/// `creator_profiles`). Falls back to the auth user in demo mode and to the
/// cached profile when offline.
final homeUserProvider = FutureProvider<HomeUserInfo?>((ref) async {
  final cached = ref.watch(homeCacheProvider).value?.user;
  final auth = ref.watch(currentUserProvider);
  final client = SupabaseConfig.tryResolveClient();

  HomeUserInfo fromAuth() => HomeUserInfo(
        displayName: auth?.displayName ?? 'Listener',
        username: auth?.username ?? '',
        avatarUrl: auth?.avatarUrl ?? '',
        isCreator: auth?.role.name == 'creator',
        isVerified: false,
      );

  if (client == null) return auth == null ? null : fromAuth();

  final uid = client.auth.currentUser?.id;
  if (uid == null) return cached ?? (auth == null ? null : fromAuth());

  try {
    final results = await Future.wait([
      client.from('users').select('role').eq('id', uid).maybeSingle(),
      client.from('profiles').select('display_name,username,avatar_url').eq('id', uid).maybeSingle(),
      client.from('creator_profiles').select('is_verified').eq('user_id', uid).maybeSingle(),
    ]);
    final userRow = results[0];
    final profileRow = results[1];
    final creatorRow = results[2];

    final info = HomeUserInfo(
      displayName: (profileRow?['display_name'] as String?)?.isNotEmpty == true
          ? profileRow!['display_name'] as String
          : (auth?.displayName ?? 'Listener'),
      username: (profileRow?['username'] as String?) ?? '',
      avatarUrl: (profileRow?['avatar_url'] as String?) ?? '',
      isCreator: (userRow?['role'] as String?) == 'creator' ||
          auth?.role.name == 'creator',
      isVerified: (creatorRow?['is_verified'] as bool?) ?? false,
    );
    unawaited(_updateCachedSection(ref, user: info));
    return info;
  } catch (_) {
    if (cached != null) return cached;
    if (auth != null) return fromAuth();
    return null;
  }
});

// ── Hero carousel ───────────────────────────────────────────────────

final homeHeroProvider = FutureProvider<List<HeroItem>>((ref) async {
  try {
    return await ref.watch(podcastRepositoryProvider).getHeroItems();
  } catch (_) {
    return const [];
  }
});

// ── Trending podcasts (paginated, cached) ───────────────────────────

class TrendingState {
  const TrendingState({
    this.items = const [],
    this.hasMore = false,
    this.loadingMore = false,
    this.fromCache = false,
    this.error,
  });

  final List<Podcast> items;
  final bool hasMore;
  final bool loadingMore;

  /// Whether the current items came from the offline cache (stale display).
  final bool fromCache;

  /// Non-null when a refresh failed but cached items are still shown.
  final Object? error;
}

class TrendingNotifier extends AsyncNotifier<TrendingState> {
  static const int _pageSize = 10;
  bool _reachedEnd = false;

  @override
  Future<TrendingState> build() async {
    final cached = ref.watch(homeCacheProvider).value?.trending ?? const [];
    if (cached.isNotEmpty) {
      // Serve the cache instantly, then refresh from the network below.
      state = AsyncData(TrendingState(
        items: cached,
        hasMore: cached.length >= _pageSize,
        fromCache: true,
      ));
    }
    try {
      final fetched = await _fetchPage(0);
      _reachedEnd = fetched.length < _pageSize;
      _persist(fetched);
      return TrendingState(items: fetched, hasMore: !_reachedEnd);
    } catch (e) {
      if (cached.isNotEmpty) {
        return TrendingState(items: cached, hasMore: false, fromCache: true, error: e);
      }
      rethrow;
    }
  }

  Future<void> loadMore() async {
    if (_reachedEnd) return;
    final current = state.value;
    if (current == null) return;
    final offset = current.items.length;
    state = AsyncData(TrendingState(
      items: current.items,
      hasMore: current.hasMore,
      loadingMore: true,
      fromCache: current.fromCache,
    ));
    try {
      final more = await _fetchPage(offset);
      // The provider may have been invalidated (pull-to-refresh) while the
      // fetch was in flight — never touch `state` on a disposed notifier.
      if (!ref.mounted) return;
      _reachedEnd = more.length < _pageSize;
      final seen = <int>{for (final p in current.items) p.id};
      final items = [...current.items];
      for (final p in more) {
        if (seen.add(p.id)) items.add(p);
      }
      _persist(items);
      state = AsyncData(TrendingState(items: items, hasMore: !_reachedEnd));
    } catch (_) {
      if (!ref.mounted) return;
      state = AsyncData(TrendingState(
        items: current.items,
        hasMore: current.hasMore,
        fromCache: current.fromCache,
      ));
    }
  }

  Future<List<Podcast>> _fetchPage(int offset) =>
      ref.read(podcastRepositoryProvider).getTrendingPodcasts(
            limit: _pageSize,
            offset: offset,
          );

  Future<void> _persist(List<Podcast> items) =>
      _updateCachedSection(ref, trending: items);
}

final trendingProvider =
    AsyncNotifierProvider<TrendingNotifier, TrendingState>(TrendingNotifier.new);

// ── Continue listening (realtime) ───────────────────────────────────

/// Keeps a Supabase realtime subscription on the signed-in user's
/// `listening_history` alive; every change invalidates
/// [continueListeningProvider] so the row updates in place.
final _historyChannelProvider = Provider<RealtimeChannelHandle?>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) return null;
  final uid = client.auth.currentUser?.id;
  if (uid == null) return null;
  final handle = RealtimeChannelHandle(client, uid, ref);
  handle.ensure();
  ref.onDispose(handle.dispose);
  return handle;
});

/// Bumped by the realtime channel whenever the user's history changes.
/// `continueListeningProvider` watches this instead of the channel itself,
/// so the channel can "invalidate" it without Riverpod's circular-dependency
/// guard firing (invalidating a provider you depend on is an error).
final _continueVersionProvider =
    NotifierProvider<_ContinueVersionNotifier, int>(
  _ContinueVersionNotifier.new,
);

class _ContinueVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final continueListeningProvider = FutureProvider<List<ContinueEntry>>((ref) {
  ref.watch(_historyChannelProvider); // keep the subscription alive
  ref.watch(_continueVersionProvider); // refresh on realtime bumps
  final repo = ref.watch(podcastRepositoryProvider);
  return _fetchContinue(repo, ref);
});

Future<List<ContinueEntry>> _fetchContinue(
  PodcastRepository repo,
  Ref ref,
) async {
  try {
    final entries = await repo.getContinueEntries();
    unawaited(_updateCachedSection(ref, entries: entries));
    return entries;
  } catch (_) {
    final cached = ref.watch(homeCacheProvider).value?.continueEntries;
    if (cached != null && cached.isNotEmpty) return cached;
    rethrow;
  }
}

// ── Popular creators (real ranking) ─────────────────────────────────

final popularCreatorsProvider = FutureProvider<List<Creator>>((ref) async {
  // The directory is scoped to the signed-in viewer and their block list.
  if (ref.watch(currentUserProvider)?.id == null) return const [];
  return ref.watch(podcastRepositoryProvider).getPopularCreators();
});

// ── Live Now (realtime, priority-ordered) ───────────────────────────

final liveNowProvider = StreamProvider<List<HomeLiveRoom>>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  final controller = StreamController<List<HomeLiveRoom>>();

  Timer? refreshTimer;
  var refreshing = false;
  var refreshPending = false;
  var stopped = false;

  late Future<void> Function() fetch;

  void scheduleRefresh() {
    if (stopped) return;
    refreshPending = true;
    if (!refreshing && refreshTimer?.isActive != true) {
      refreshTimer = Timer(const Duration(milliseconds: 750), fetch);
    }
  }

  fetch = () async {
    if (stopped) return;
    refreshing = true;
    refreshPending = false;
    try {
      final rooms = client != null
          ? await _fetchRooms(client, ref)
          : await _fetchMockRooms(ref);
      if (!stopped && !controller.isClosed) controller.add(rooms);
    } catch (_) {
      // Keep the previous snapshot on a transient failure.
    } finally {
      refreshing = false;
      if (refreshPending) scheduleRefresh();
    }
  };

  controller.onListen = () {
    fetch();
    if (client == null) return; // demo: single emission, no timers

    // Realtime: refetch on any live-room change so ended lives disappear
    // immediately and new ones appear without a manual refresh.
    final changes = RoomChanges.catalog();
    final channel = client
        .channel('home-live-now')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_audio_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'Status',
            value: 'live',
          ),
          callback: (_) => scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_audio_rooms',
          callback: (payload) {
            if (changes.changed(payload.newRecord)) scheduleRefresh();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'live_audio_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'Status',
            value: 'live',
          ),
          callback: (_) => scheduleRefresh(),
        )
        .subscribe();

    // Safety net when realtime RLS prevents delivery.
    final poll = Timer.periodic(const Duration(seconds: 45), (_) => scheduleRefresh());

    controller.onCancel = () {
      poll.cancel();
      client.removeChannel(channel);
    };
  };

  ref.onDispose(() {
    stopped = true;
    refreshTimer?.cancel();
    unawaited(controller.close());
  });
  return controller.stream;
});

/// Fetches live rooms and orders them: followed creators first, then by
/// listener count (trending), then the rest — all from the backend.
Future<List<HomeLiveRoom>> _fetchRooms(
  SupabaseClient client,
  Ref ref,
) async {
  final rows = await client
      .from('live_audio_rooms')
      .select('"PublicId","Title","Description","HostCreatorId","Category","ListenerCount","CoverImageUrl"')
      .eq('Status', 'live')
      .order('ListenerCount', ascending: false)
      .limit(30);
  if (rows.isEmpty) return const [];

  final hostIds = rows
      .map((r) => r['HostCreatorId'] as String?)
      .whereType<String>()
      .toSet()
      .toList();
  final uid = client.auth.currentUser?.id;

  // Profiles + follows are independent — run in parallel.
  final results = await Future.wait([
    hostIds.isEmpty
        ? Future.value(const <Map<String, dynamic>>[])
        : client
            .from('profiles')
            .select('id,display_name,avatar_url')
            .inFilter('id', hostIds)
            .timeout(const Duration(seconds: 4))
            .catchError((_) => const <Map<String, dynamic>>[]),
    if (uid != null)
      client
          .from('user_follows')
          .select('following_id')
          .eq('follower_id', uid)
          .timeout(const Duration(seconds: 4))
          .catchError((_) => const <Map<String, dynamic>>[])
    else
      Future.value(const <Map<String, dynamic>>[]),
  ]);

  final hosts = <String, Map<String, dynamic>>{};
  for (final p in results[0] as List<dynamic>) {
    hosts[p['id'] as String] = p;
  }

  // Creators the signed-in user follows (empty when signed out).
  final followed = <String>{};
  final followRows = results[1] as List<dynamic>;
  followed.addAll(followRows.map((r) => r['following_id'] as String));

  final rooms = [
    for (final r in rows)
      HomeLiveRoom(
        id: (r['PublicId'] as num).toInt(),
        title: r['Title'] as String? ?? '',
        description: r['Description'] as String? ?? '',
        hostId: r['HostCreatorId'] as String? ?? '',
        hostName:
            hosts[r['HostCreatorId'] as String? ?? '']?['display_name']
                as String? ??
            'Host',
        hostAvatar: hosts[r['HostCreatorId'] as String? ?? '']?['avatar_url']
                as String? ??
            '',
        category: r['Category'] as String? ?? '',
        listeners: (r['ListenerCount'] as num?)?.toInt() ?? 0,
        coverUrl: r['CoverImageUrl'] as String?,
      ),
  ];

  // Priority: followed creators first, then listener count (already
  // ordered), then everything else.
  rooms.sort((a, b) {
    final af = followed.contains(a.hostId) ? 0 : 1;
    final bf = followed.contains(b.hostId) ? 0 : 1;
    if (af != bf) return af.compareTo(bf);
    return b.listeners.compareTo(a.listeners);
  });
  return rooms;
}

Future<List<HomeLiveRoom>> _fetchMockRooms(Ref ref) async {
  final repo = ref.read(liveRepositoryProvider);
  final rooms = await repo.getLiveRooms();
  return [
    for (final r in rooms)
      HomeLiveRoom(
        id: r.id,
        title: r.title,
        description: r.description,
        hostId: r.host.userId,
        hostName: r.host.name,
        hostAvatar: r.host.avatar,
        category: r.category,
        listeners:
            int.tryParse(r.listeners.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0,
        coverUrl: r.coverUrl,
      ),
  ];
}

// ── Recommendations (history + follows based) ───────────────────────

final recommendationsProvider = FutureProvider<List<Podcast>>((ref) async {
  final repo = ref.watch(podcastRepositoryProvider);
  try {
    final podcasts = await repo.getRecommendedPodcasts();
    unawaited(_updateCachedSection(ref, recommendations: podcasts));
    return podcasts;
  } catch (_) {
    final cached = ref.watch(homeCacheProvider).value?.recommendations;
    if (cached != null && cached.isNotEmpty) return cached;
    rethrow;
  }
});

// ── New Episodes (latest from followed podcasts) ────────────────────

final newEpisodesProvider = FutureProvider<List<NewEpisodeEntry>>((ref) async {
  final repo = ref.watch(podcastRepositoryProvider);
  return repo.getNewEpisodes(limit: 10);
});

// ── Recently Played (distinct episodes from history) ────────────────

final recentlyPlayedProvider = FutureProvider<List<ContinueEntry>>((ref) async {
  final repo = ref.watch(podcastRepositoryProvider);
  try {
    final entries = await repo.getContinueEntries();
    return entries.take(6).toList();
  } catch (_) {
    return const [];
  }
});

// ── Browse categories (single source: the Discover catalog) ─────────

final homeCategoriesProvider = Provider<List<HomeCategory>>((ref) {
  return [
    for (final name in discoverCategories)
      if (name != 'All' && _categoryStyle(name) != null)
        HomeCategory(
          label: name,
          icon: _categoryStyle(name)!.$1,
          color: _categoryStyle(name)!.$2,
        ),
  ];
});

(AppIcon, Color)? _categoryStyle(String name) => switch (name) {
      'Technology' => (
          const AppIcon(
            Icons.memory_rounded,
            cupertino: CupertinoIcons.desktopcomputer,
          ),
          AppColors.indigo,
        ),
      'Business' => (
          const AppIcon(
            Icons.business_center_rounded,
            cupertino: CupertinoIcons.briefcase,
          ),
          AppColors.amber,
        ),
      'Health' => (
          const AppIcon(
            Icons.favorite_rounded,
            cupertino: CupertinoIcons.heart,
          ),
          AppColors.coral,
        ),
      'Comedy' => (
          const AppIcon(
            Icons.theater_comedy_rounded,
            cupertino: CupertinoIcons.smiley,
          ),
          AppColors.gold,
        ),
      'Science' => (
          const AppIcon(
            Icons.science_rounded,
            cupertino: CupertinoIcons.sparkles,
          ),
          AppColors.sky,
        ),
      'Finance' => (
          const AppIcon(
            Icons.attach_money_rounded,
            cupertino: CupertinoIcons.money_dollar,
          ),
          AppColors.emerald,
        ),
      'Music' => (
          const AppIcon(
            Icons.music_note_rounded,
            cupertino: CupertinoIcons.music_note,
          ),
          AppColors.purple,
        ),
      'Sports' => (
          const AppIcon(
            Icons.sports_soccer_rounded,
            cupertino: CupertinoIcons.sportscourt,
          ),
          AppColors.eco,
        ),
      'News' => (
          const AppIcon(
            Icons.newspaper_rounded,
            cupertino: CupertinoIcons.news,
          ),
          AppColors.violet,
        ),
      'Education' => (
          const AppIcon(
            Icons.school_rounded,
            cupertino: CupertinoIcons.book,
          ),
          AppColors.orange,
        ),
      'Gaming' => (
          const AppIcon(
            Icons.sports_esports_rounded,
            cupertino: CupertinoIcons.gamecontroller,
          ),
          AppColors.rose,
        ),
      _ => null,
    };

// ── Unread notifications badge (realtime) ───────────────────────────

final unreadNotificationsProvider = StreamProvider<int>((ref) {
  final repo = ref.watch(notificationRepositoryProvider);
  final router = ref.read(appRouterProvider);
  final controller = StreamController<int>();

  Future<void> emit() async {
    try {
      final count = await repo.getUnreadCount();
      if (!controller.isClosed) controller.add(count);
    } catch (_) {
      // Signed out / RLS hiccup — keep the previous badge.
    }
  }

  controller.onListen = () {
    emit();
    // Inserts, updates and deletes all move the unread count — re-emit on
    // any of them so the badge stays live (Sprint 11 realtime stream).
    final sub = repo.onNotificationsChanged().listen((_) => emit());

    // Re-emit when the user returns to the Home tab (e.g. after marking
    // notifications read on the notifications screen). `/home` is an alias
    // for the shell root `/` — both mean the Home tab (audit §15).
    void onRoute() {
      final path = router.routerDelegate.currentConfiguration.uri.path;
      if (path == AppRoutes.home || path == '/') emit();
    }

    router.routerDelegate.addListener(onRoute);
    controller.onCancel = () {
      sub.cancel();
      router.routerDelegate.removeListener(onRoute);
    };
  };

  ref.onDispose(controller.close);
  return controller.stream;
});

// ── Cache write helpers ─────────────────────────────────────────────

final _cacheWrites = Expando<Future<void>>();

Future<void> _updateCachedSection(
  Ref ref, {
  HomeUserInfo? user,
  List<Podcast>? trending,
  List<ContinueEntry>? entries,
  List<Creator>? creators,
  List<Podcast>? recommendations,
}) async {
  // The provider may be disposed (invalidated) while this fire-and-forget
  // cache write is in flight — bail out instead of touching a dead Ref.
  if (!ref.mounted) return;
  try {
    final cache = ref.read(offlineCacheRepositoryProvider);
    final previous = _cacheWrites[cache] ?? Future<void>.value();
    final write = previous.then((_) async {
      if (!ref.mounted) return;
      final current = await loadHomeCache(cache);
      final payload = HomeCachePayload(
        user: user ?? current?.user,
        trending: trending ?? current?.trending ?? const [],
        continueEntries: entries ?? current?.continueEntries ?? const [],
        creators: creators ?? current?.creators ?? const [],
        recommendations: recommendations ?? current?.recommendations ?? const [],
        cachedAt: DateTime.now(),
      );
      await saveHomeCache(cache, payload);
    });
    _cacheWrites[cache] = write.catchError((_) {});
    await write;
  } catch (_) {
    // Cache persistence is best-effort — never surface an unhandled async
    // error from a fire-and-forget write (e.g. Hive teardown mid-flight).
  }
}

/// Thin wrapper keeping a realtime channel + its invalidation callback alive
/// for as long as the provider is watched.
class RealtimeChannelHandle {
  RealtimeChannelHandle(this._client, this._uid, this._ref);

  final SupabaseClient _client;
  final String _uid;
  final Ref _ref;
  RealtimeChannel? _channel;

  void ensure() {
    if (_channel != null) return;
    _channel = _client
        .channel('home-history:$_uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'listening_history',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: _uid,
          ),
          // Bump the version provider on a fresh microtask: invalidating
          // `continueListeningProvider` directly is impossible here because
          // it watches this channel provider (Riverpod's circular-dependency
          // guard throws CircularDependencyError and wedges the UI).
          callback: (_) => scheduleMicrotask(
            () => _ref.read(_continueVersionProvider.notifier).bump(),
          ),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'listening_history',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: _uid,
          ),
          callback: (_) => scheduleMicrotask(
            () => _ref.read(_continueVersionProvider.notifier).bump(),
          ),
        )
        .subscribe();
  }

  void dispose() {
    final channel = _channel;
    if (channel != null) _client.removeChannel(channel);
  }
}
