import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import 'authentication_repository.dart';

// ═══════════════════════════════════════════════════════════════════
// Offline cache repository (Hive).
//
// UI code talks ONLY to the `OfflineCacheRepository` interface. It caches
// the app's most-requested data locally so screens keep working offline:
//
//   • Home          • Discover        • Podcast Metadata
//   • Episodes      • Downloads       • Bookmarks
//   • History       • Profile         • Settings
//
// Storage is one Hive box per area; values are plain JSON (Map / List),
// which Hive persists natively — no codegen adapters required.
//
// `OfflineSyncCoordinator` refreshes the cache when the network returns:
// it watches a `NetworkStatus` stream, and on the offline→online edge it
// pulls fresh data through a `CacheSyncSource` and clears dirty flags.
//
// Hive must be initialized before boxes open — `Hive.initFlutter()` in
// `main()` (or `Hive.init(dir)` in tests):
//
//   void main() async {
//     WidgetsFlutterBinding.ensureInitialized();
//     await Hive.initFlutter();
//     runApp(const EcocastApp());
//   }
// ═══════════════════════════════════════════════════════════════════

// ── Cache areas ─────────────────────────────────────────────────────

/// The nine cache areas the app keeps available offline. Each maps to one
/// Hive box; collection areas (podcast / episodes) hold many keys (one per
/// entity id), the rest hold a single document under [CacheArea.singleKey].
enum CacheArea {
  home('cache_home'),
  discover('cache_discover'),
  podcast('cache_podcast'),
  episodes('cache_episodes'),
  downloads('cache_downloads'),
  bookmarks('cache_bookmarks'),
  history('cache_history'),
  profile('cache_profile'),
  settings('cache_settings'),
  notifications('cache_notifications');

  const CacheArea(this.boxName);

  /// The Hive box backing this area.
  final String boxName;

  /// Key for single-document areas (everything except podcast/episodes).
  static const String singleKey = 'default';
}

extension CacheAreaMeta on CacheArea {
  /// Default freshness window. `Duration.zero` = never auto-expire
  /// (user-owned data: downloads, bookmarks, history, settings).
  Duration get defaultTtl => switch (this) {
    CacheArea.home || CacheArea.discover => const Duration(hours: 1),
    CacheArea.podcast || CacheArea.episodes => const Duration(hours: 24),
    CacheArea.profile => const Duration(hours: 6),
    _ => Duration.zero,
  };

  /// Whether this area stores many keys (podcast metadata / episodes) or a
  /// single document.
  bool get isCollection =>
      this == CacheArea.podcast || this == CacheArea.episodes;

  /// Writable-by-user areas — local changes are marked dirty and pushed
  /// back to the server during sync.
  bool get isUserOwned => switch (this) {
    CacheArea.downloads ||
    CacheArea.bookmarks ||
    CacheArea.history ||
    CacheArea.settings => true,
    _ => false,
  };
}

// ── Entry model ─────────────────────────────────────────────────────

/// A cached value with its metadata.
class CachedEntry<T> {
  const CachedEntry({
    required this.data,
    required this.cachedAt,
    this.expiresAt,
    this.dirty = false,
    this.etag,
    this.version = 1,
  });

  final T data;
  final DateTime cachedAt;
  final DateTime? expiresAt;

  /// Local change pending upload (user-owned areas only).
  final bool dirty;

  /// Optional server version token for conditional refreshes.
  final String? etag;

  /// Schema version for future migrations.
  final int version;

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  /// True when newer than [maxAge] (or, with no [maxAge], not expired).
  bool isFresh({Duration? maxAge}) {
    final age = DateTime.now().difference(cachedAt);
    if (maxAge != null && maxAge > Duration.zero) return age <= maxAge;
    return !isExpired;
  }

  Map<String, dynamic> toMap() => {
    'v': version,
    'data': data,
    'cachedAt': cachedAt.millisecondsSinceEpoch,
    'expiresAt': expiresAt?.millisecondsSinceEpoch,
    'dirty': dirty,
    'etag': etag,
  };
  CachedEntry.fromMap(Map<dynamic, dynamic> map)
    : this(
        version: (map['v'] as num?)?.toInt() ?? 1,
        data: _normalize(map['data']) as T,
        cachedAt: DateTime.fromMillisecondsSinceEpoch(
          (map['cachedAt'] as num).toInt(),
        ),
        expiresAt: map['expiresAt'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                (map['expiresAt'] as num).toInt(),
              ),
        dirty: (map['dirty'] as bool?) ?? false,
        etag: map['etag'] as String?,
      );

  /// Recursively rebuild nested maps with `String` keys. Hive returns
  /// `Map<dynamic, dynamic>` after a disk reload (while in-session reads
  /// return the original object), so this keeps `Map<String, dynamic>`
  /// payloads stable across restarts. Non-map leaves pass through.
  static dynamic _normalize(dynamic value) {
    if (value is Map) {
      return value.map((key, val) => MapEntry('$key', _normalize(val)));
    }
    if (value is List) return value.map(_normalize).toList();
    return value;
  }
}

/// A change to the cache, emitted on the repository's `changes` stream.
enum CacheChangeType { write, delete, clear }

class CacheChange {
  const CacheChange(this.area, this.key, this.type);

  final CacheArea area;
  final String key;
  final CacheChangeType type;
}

// ── Abstract interface ──────────────────────────────────────────────

/// Abstract interface for the offline cache.
abstract class OfflineCacheRepository {
  /// Opens (lazily) the boxes backing every area. Safe to call repeatedly.
  Future<void> init();

  /// Read an entry. Returns `null` when absent (even if stale — callers
  /// decide whether to refresh via [isFresh] / [CachedEntry.isFresh]).
  Future<CachedEntry<T>?> read<T>(CacheArea area, String key);

  /// Read just the data payload (missing key → null).
  Future<T?> readData<T>(CacheArea area, String key);

  /// Write an entry. [ttl] overrides the area default (`Duration.zero` =
  /// never expires). [dirty] marks a local change pending sync.
  Future<void> write<T>(
    CacheArea area,
    String key,
    T data, {
    Duration? ttl,
    bool dirty = false,
    String? etag,
  });

  /// Flip the dirty flag on an entry (or clear it after a successful push).
  Future<void> setDirty(CacheArea area, String key, {bool dirty = true});

  /// Remove a single entry.
  Future<void> remove(CacheArea area, String key);

  /// Remove every entry in an area.
  Future<void> clearArea(CacheArea area);

  /// Remove every entry in every area.
  Future<void> clearAll();

  /// Whether the entry exists and is newer than [maxAge] (or unexpired
  /// when [maxAge] is null). Missing entries are never fresh.
  Future<bool> isFresh(CacheArea area, String key, {Duration? maxAge});

  /// Keys currently cached in an area.
  Future<List<String>> keys(CacheArea area);

  /// Number of cached entries in an area.
  Future<int> count(CacheArea area);

  /// All entries in an area with the dirty flag set.
  Future<List<CachedEntry<dynamic>>> dirtyEntries(CacheArea area);

  /// Broadcast of cache changes (write / delete / clear).
  Stream<CacheChange> get changes;

  /// Close all boxes (test / teardown).
  Future<void> close();
}

// ── Hive implementation ─────────────────────────────────────────────

/// Hive-backed implementation. One box per [CacheArea]; values are plain
/// JSON stored natively by Hive (no codegen adapters).
class HiveOfflineCacheRepository implements OfflineCacheRepository {
  HiveOfflineCacheRepository({String? ownerId})
    : namespace = ownerId == null
          ? 'guest_v2'
          : 'account_v2_${ownerId.codeUnits.map((unit) => unit.toRadixString(16).padLeft(4, '0')).join()}';

  /// Immutable ownership: an old request can never write into a new account.
  /// Legacy unscoped boxes are deliberately not adopted by any account.
  final String namespace;
  bool _retired = false;

  void _ensureActive() {
    if (_retired) throw StateError('This account cache has been retired.');
  }

  /// Provider replacement retires access without closing Hive's shared box.
  /// A rapid A → B → A switch may already have another handle to that box.
  void retire() {
    if (_retired) return;
    _retired = true;
    unawaited(_changes.close());
  }

  final Map<CacheArea, Box> _boxes = {};
  final StreamController<CacheChange> _changes =
      StreamController<CacheChange>.broadcast();

  @override
  Future<void> init() async {
    // Open all Hive boxes in parallel instead of sequentially to reduce startup time.
    await Future.wait(CacheArea.values.map((area) => _boxFor(area)));
  }

  Future<Box> _boxFor(CacheArea area) async {
    _ensureActive();
    final existing = _boxes[area];
    if (existing != null && existing.isOpen) return existing;
    final box = await Hive.openBox<Map>('${area.boxName}_$namespace');
    _ensureActive();
    _boxes[area] = box;
    return box;
  }

  @override
  Future<CachedEntry<T>?> read<T>(CacheArea area, String key) async {
    final box = await _boxFor(area);
    _ensureActive();
    final raw = box.get(key);
    if (raw == null) return null;
    return CachedEntry<T>.fromMap(raw);
  }

  @override
  Future<T?> readData<T>(CacheArea area, String key) async {
    final entry = await read<dynamic>(area, key);
    return entry?.data as T?;
  }

  @override
  Future<void> write<T>(
    CacheArea area,
    String key,
    T data, {
    Duration? ttl,
    bool dirty = false,
    String? etag,
  }) async {
    final box = await _boxFor(area);
    _ensureActive();
    final effectiveTtl = ttl ?? area.defaultTtl;
    final expiresAt = effectiveTtl > Duration.zero
        ? DateTime.now().add(effectiveTtl)
        : null;
    final entry = CachedEntry<dynamic>(
      data: data,
      cachedAt: DateTime.now(),
      expiresAt: expiresAt,
      dirty: dirty,
      etag: etag,
    );
    await box.put(key, entry.toMap());
    if (!_retired) _changes.add(CacheChange(area, key, CacheChangeType.write));
  }

  @override
  Future<void> setDirty(CacheArea area, String key, {bool dirty = true}) async {
    final box = await _boxFor(area);
    _ensureActive();
    final raw = box.get(key);
    if (raw == null) return;
    final entry = CachedEntry<dynamic>.fromMap(raw);
    if (entry.dirty == dirty) return;
    await box.put(
      key,
      CachedEntry<dynamic>(
        data: entry.data,
        cachedAt: entry.cachedAt,
        expiresAt: entry.expiresAt,
        dirty: dirty,
        etag: entry.etag,
        version: entry.version,
      ).toMap(),
    );
  }

  @override
  Future<void> remove(CacheArea area, String key) async {
    final box = await _boxFor(area);
    _ensureActive();
    await box.delete(key);
    if (!_retired) _changes.add(CacheChange(area, key, CacheChangeType.delete));
  }

  @override
  Future<void> clearArea(CacheArea area) async {
    final box = await _boxFor(area);
    _ensureActive();
    await box.clear();
    if (!_retired)
      _changes.add(
        CacheChange(area, CacheArea.singleKey, CacheChangeType.clear),
      );
  }

  @override
  Future<void> clearAll() async {
    for (final area in CacheArea.values) {
      await clearArea(area);
    }
  }

  @override
  Future<bool> isFresh(CacheArea area, String key, {Duration? maxAge}) async {
    final entry = await read<dynamic>(area, key);
    return entry != null && entry.isFresh(maxAge: maxAge);
  }

  @override
  Future<List<String>> keys(CacheArea area) async {
    final box = await _boxFor(area);
    _ensureActive();
    return box.keys.cast<String>().toList();
  }

  @override
  Future<int> count(CacheArea area) async {
    final box = await _boxFor(area);
    _ensureActive();
    return box.length;
  }

  @override
  Future<List<CachedEntry<dynamic>>> dirtyEntries(CacheArea area) async {
    final box = await _boxFor(area);
    _ensureActive();
    final dirty = <CachedEntry<dynamic>>[];
    for (final key in box.keys) {
      final entry = CachedEntry<dynamic>.fromMap(box.get(key) as Map);
      if (entry.dirty) dirty.add(entry);
    }
    return dirty;
  }

  @override
  Stream<CacheChange> get changes => _changes.stream;

  @override
  Future<void> close() async {
    retire();
    for (final box in _boxes.values) {
      if (box.isOpen) await box.close();
    }
    _boxes.clear();
  }
}

// ── Sync status / network ───────────────────────────────────────────

enum SyncStatus { idle, syncing, synced, partial, skipped, failed, offline }

/// Connectivity abstraction — injectable so tests (and later a real
/// `connectivity_plus` wiring) can drive the coordinator deterministically.
abstract class NetworkStatus {
  bool get isOnline;
  Stream<bool> get onChanged;
}

/// Default: assumes online, emits nothing (mock phase / no plugin yet).
class DefaultNetworkStatus implements NetworkStatus {
  @override
  bool get isOnline => true;
  @override
  Stream<bool> get onChanged => const Stream.empty();
}

/// Real connectivity via the `connectivity_plus` plugin — emits true/false as
/// the device moves online/offline so the sync coordinator can auto-refresh
/// the cache on reconnect. Falls back to "online" when the plugin is
/// unavailable (widget tests, unsupported platforms), matching the previous
/// default behavior.
class ConnectivityPlusNetworkStatus implements NetworkStatus {
  ConnectivityPlusNetworkStatus() {
    try {
      _subscription = Connectivity().onConnectivityChanged.listen((results) {
        final online = results.any((r) => r != ConnectivityResult.none);
        if (online == _online) return;
        _online = online;
        if (!_controller.isClosed) _controller.add(online);
      });
    } catch (_) {
      // Plugin unavailable — stay online, emit nothing.
    }
  }

  bool _online = true;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  @override
  bool get isOnline => _online;

  @override
  Stream<bool> get onChanged => _controller.stream;

  /// Stops listening to the plugin and releases the controller.
  Future<void> dispose() async {
    await _subscription?.cancel();
    await _controller.close();
  }
}

/// Drives from an injected stream. Forwards every source event and replays
/// the current state to each new listener (via `onListen`), so subscribers
/// always see the latest value without relying on stream buffering.
class StreamNetworkStatus implements NetworkStatus {
  StreamNetworkStatus(this._isOnline, Stream<bool> source) {
    _controller = StreamController<bool>.broadcast(
      onListen: () => _controller.add(_isOnline),
    );
    _subscription = source.listen((online) {
      _isOnline = online;
      _controller.add(online);
    });
  }

  bool _isOnline;
  late final StreamController<bool> _controller;
  late final StreamSubscription<bool> _subscription;

  @override
  bool get isOnline => _isOnline;

  @override
  Stream<bool> get onChanged => _controller.stream;

  /// Stops listening to the source and releases the controller.
  Future<void> dispose() async {
    await _subscription.cancel();
    await _controller.close();
  }
}

// ── Sync source ─────────────────────────────────────────────────────

/// Fetchers the coordinator uses to refresh each cache area from the
/// network. Methods return `null` when the fetch can't complete (offline /
/// failure) — the cache then keeps its existing copy. Subclasses override
/// only what they can serve. A `null` response means that area was not
/// refreshed, and unsupported writes are never acknowledged.
class CacheSyncSource {
  Future<Map<String, dynamic>?> fetchHome() async => null;
  Future<Map<String, dynamic>?> fetchDiscover() async => null;
  Future<Map<String, dynamic>?> fetchPodcast(String podcastId) async => null;
  Future<Map<String, dynamic>?> fetchEpisodes(String podcastId) async => null;
  Future<Map<String, dynamic>?> fetchDownloads() async => null;
  Future<Map<String, dynamic>?> fetchBookmarks() async => null;
  Future<Map<String, dynamic>?> fetchHistory() async => null;
  Future<Map<String, dynamic>?> fetchProfile() async => null;
  Future<Map<String, dynamic>?> fetchSettings() async => null;

  /// Upload a locally-changed entry (user-owned areas).
  ///
  /// Returns true only when the backend confirms the write. Sources without
  /// a write implementation must leave the entry dirty.
  Future<bool> pushDirty(CacheArea area, CachedEntry<dynamic> entry) async =>
      false;
}

/// Supabase-backed sync source: serves fresh JSON payloads for the areas
/// that have real backends (podcast metadata, episodes, profile, settings)
/// so the cache stays warm for offline use. Areas without a backing
/// repository (home / discover collections) return `null`, which makes the
/// coordinator keep the existing cached copy.
class SupabaseCacheSyncSource extends CacheSyncSource {
  SupabaseCacheSyncSource({SupabaseClient? client, String? ownerId})
    : _client = client ?? Supabase.instance.client,
      _ownerId =
          ownerId ?? (client ?? Supabase.instance.client).auth.currentUser?.id;

  final String? _ownerId;

  final SupabaseClient _client;

  static const List<String> _podcastColumns = [
    '"Id"',
    '"PublicId"',
    '"Title"',
    '"Subtitle"',
    '"Description"',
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
    '"IsExplicit"',
    '"Tags"',
    '"CreatedAt"',
    '"UpdatedAt"',
  ];

  static const List<String> _episodeColumns = [
    '"Id"',
    '"PublicId"',
    '"PodcastId"',
    '"Title"',
    '"EpisodeNumber"',
    '"Description"',
    '"AudioUrl"',
    '"Duration"',
    '"PlayCount"',
    '"PublishedAt"',
    '"IsPublished"',
    '"CreatedAt"',
    '"UpdatedAt"',
  ];

  @override
  Future<Map<String, dynamic>?> fetchPodcast(String podcastId) async {
    final publicId = int.tryParse(podcastId);
    return publicId != null
        ? await _client
              .from('podcasts')
              .select(_podcastColumns.join(','))
              .eq('PublicId', publicId)
              .maybeSingle()
        : await _client
              .from('podcasts')
              .select(_podcastColumns.join(','))
              .eq('Id', podcastId)
              .maybeSingle();
  }

  @override
  Future<Map<String, dynamic>?> fetchEpisodes(String podcastId) async {
    final publicId = int.tryParse(podcastId);
    final podcast = await _client
        .from('podcasts')
        .select('"Id"')
        .eq(publicId != null ? 'PublicId' : 'Id', publicId ?? podcastId)
        .maybeSingle();
    if (podcast == null) return null;
    final rows = await _client
        .from('episodes')
        .select(_episodeColumns.join(','))
        .eq('PodcastId', podcast['Id'])
        .order('EpisodeNumber', ascending: false);
    return {'items': rows};
  }

  @override
  Future<Map<String, dynamic>?> fetchProfile() async {
    final ownerId = _ownerId;
    if (ownerId == null || _client.auth.currentUser?.id != ownerId) return null;
    return _client
        .from('profiles')
        .select(
          'id,display_name,username,bio,avatar_url,cover_url,website,country,created_at',
        )
        .eq('id', ownerId)
        .maybeSingle();
  }

  @override
  Future<Map<String, dynamic>?> fetchSettings() async {
    final ownerId = _ownerId;
    if (ownerId == null || _client.auth.currentUser?.id != ownerId) return null;
    return _client
        .from('settings')
        .select('*')
        .eq('user_id', ownerId)
        .maybeSingle();
  }
}

// ── Sync coordinator ────────────────────────────────────────────────

/// Refreshes the offline cache when the network returns.
///
/// On the offline→online edge it re-fetches every stale area through the
/// [CacheSyncSource], pushes user-owned dirty entries back to the server,
/// and overwrites the cache with the fresh payload. `syncAll` / `syncArea`
/// can also be invoked manually.
class OfflineSyncCoordinator {
  OfflineSyncCoordinator({
    required this.cache,
    required this.source,
    NetworkStatus? network,
    bool Function()? isCurrentAccount,
  }) : _network = network ?? DefaultNetworkStatus(),
       _isCurrentAccount = isCurrentAccount ?? (() => true);

  final OfflineCacheRepository cache;
  final CacheSyncSource source;
  final NetworkStatus _network;
  final bool Function() _isCurrentAccount;
  bool get _isActive => !_disposed && _isCurrentAccount();

  /// Current sync status (listenable).
  final ValueNotifier<SyncStatus> status = ValueNotifier(SyncStatus.idle);

  StreamSubscription<bool>? _subscription;
  bool _lastOnline = true;
  bool _started = false;
  bool _disposed = false;

  /// Writes to [status] only while the coordinator is alive — an in-flight
  /// [syncAll] may still be awaiting when [dispose] runs, and writing to a
  /// disposed [ValueNotifier] throws.
  void _setStatus(SyncStatus value) {
    if (!_isActive) return;
    status.value = value;
  }

  /// Start watching connectivity and auto-syncing on reconnect.
  Future<void> start() async {
    if (_started || !_isActive) return;
    _started = true;
    await cache.init();
    if (!_isActive) return;
    _lastOnline = _network.isOnline;
    if (!_lastOnline) _setStatus(SyncStatus.offline);
    _subscription = _network.onChanged.listen(_onNetworkChanged);
  }

  void _onNetworkChanged(bool online) {
    if (!_isActive) return;
    if (online == _lastOnline) return;
    _lastOnline = online;
    if (online) {
      unawaited(syncAll());
    } else {
      _setStatus(SyncStatus.offline);
    }
  }

  /// Refresh every area, then report the overall outcome.
  Future<SyncStatus> syncAll() async {
    if (!_isActive) return SyncStatus.idle;
    if (status.value == SyncStatus.syncing) return status.value;
    _setStatus(SyncStatus.syncing);
    var failed = false;
    var skipped = false;
    for (final area in CacheArea.values) {
      if (!_isActive) return SyncStatus.idle;
      final result = await syncArea(area);
      if (result == SyncStatus.failed) failed = true;
      if (result == SyncStatus.skipped) skipped = true;
    }
    if (!_isActive) return SyncStatus.idle;
    _setStatus(
      failed
          ? SyncStatus.failed
          : skipped
          ? SyncStatus.partial
          : SyncStatus.synced,
    );
    return status.value;
  }

  /// Refresh one area: push its dirty entries (user-owned), then re-fetch
  /// and overwrite the cache when the source serves fresh data.
  Future<SyncStatus> syncArea(CacheArea area) async {
    if (!_isActive) return SyncStatus.idle;
    try {
      if (area.isUserOwned) {
        for (final entry in await cache.dirtyEntries(area)) {
          if (!_isActive) return SyncStatus.idle;
          final acknowledged = await source.pushDirty(area, entry);
          if (!_isActive) return SyncStatus.idle;
          if (!acknowledged) return SyncStatus.failed;
          await cache.setDirty(area, _entryKey(area, entry), dirty: false);
        }
      }

      var refreshed = false;
      if (area.isCollection) {
        for (final key in await cache.keys(area)) {
          refreshed = await _fetchAndStore(area, key) || refreshed;
        }
      } else {
        refreshed = await _fetchAndStore(area, CacheArea.singleKey);
      }
      return refreshed ? SyncStatus.synced : SyncStatus.skipped;
    } catch (_) {
      return SyncStatus.failed;
    }
  }

  Future<bool> _fetchAndStore(CacheArea area, String key) async {
    if (!_isActive) return false;
    final fresh = await _fetch(area, key);
    if (!_isActive || fresh == null)
      return false; // Keep the cached copy when not refreshed.
    await cache.write<Map<String, dynamic>>(area, key, fresh, dirty: false);
    return true;
  }

  Future<Map<String, dynamic>?> _fetch(CacheArea area, String key) =>
      switch (area) {
        CacheArea.home => source.fetchHome(),
        CacheArea.discover => source.fetchDiscover(),
        CacheArea.podcast => source.fetchPodcast(key),
        CacheArea.episodes => source.fetchEpisodes(key),
        CacheArea.downloads => source.fetchDownloads(),
        CacheArea.bookmarks => source.fetchBookmarks(),
        CacheArea.history => source.fetchHistory(),
        CacheArea.profile => source.fetchProfile(),
        CacheArea.settings => source.fetchSettings(),
        // The notification feed is cached by its own provider.
        CacheArea.notifications => Future.value(null),
      };

  /// Key of a dirty entry for [CacheArea.setDirty]. User-owned areas are
  /// always single-document, so every dirty entry lives under
  /// [CacheArea.singleKey] (collections are never user-owned).
  static String _entryKey(CacheArea area, CachedEntry<dynamic> entry) =>
      CacheArea.singleKey;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _subscription?.cancel();
    status.dispose();
  }
}

// ── Riverpod providers ──────────────────────────────────────────────

/// App-wide offline cache (Hive-backed).
final offlineCacheRepositoryProvider = Provider<OfflineCacheRepository>((ref) {
  final ownerId = ref.watch(currentUserProvider.select((user) => user?.id));
  final repo = HiveOfflineCacheRepository(ownerId: ownerId);
  ref.onDispose(repo.retire);
  return repo;
});

/// Auto-syncing coordinator. When Supabase is configured the cache is
/// refreshed from the live backend through [SupabaseCacheSyncSource];
/// otherwise a no-op source keeps the cache read-only. Connectivity comes
/// from the `connectivity_plus` plugin (falls back to "always online").
final offlineSyncCoordinatorProvider = Provider<OfflineSyncCoordinator>((ref) {
  final ownerId = ref.watch(currentUserProvider.select((user) => user?.id));
  final client = SupabaseConfig.tryResolveClient();
  final network = ConnectivityPlusNetworkStatus();
  ref.onDispose(() => network.dispose());
  final coordinator = OfflineSyncCoordinator(
    cache: ref.watch(offlineCacheRepositoryProvider),
    source: client != null
        ? SupabaseCacheSyncSource(client: client, ownerId: ownerId)
        : CacheSyncSource(),
    network: network,
    isCurrentAccount: () =>
        ref.mounted &&
        ref.read(currentUserProvider)?.id == ownerId &&
        (client == null || client.auth.currentUser?.id == ownerId),
  );
  unawaited(coordinator.start().catchError((Object _) {}));
  ref.onDispose(() => coordinator.dispose());
  return coordinator;
});
