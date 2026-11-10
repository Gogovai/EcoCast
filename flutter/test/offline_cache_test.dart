import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:ecocast/features/discover/discover_models.dart';
import 'package:ecocast/features/discover/discover_provider.dart'
    show DiscoverCachePayload, loadDiscoverCache, saveDiscoverCache;
import 'package:ecocast/repositories/offline_cache_repository.dart';

/// Test double that serves fresh payloads per area and records which
/// fetches / dirty pushes happened.
class _FakeSource extends CacheSyncSource {
  _FakeSource({Map<CacheArea, Map<String, dynamic>>? data}) : data = data ?? {};

  final Map<CacheArea, Map<String, dynamic>> data;
  final List<String> fetched = [];
  final List<CacheArea> pushed = [];
  bool acknowledgePush = true;

  @override
  Future<Map<String, dynamic>?> fetchHome() async {
    fetched.add('home');
    return data[CacheArea.home];
  }

  @override
  Future<Map<String, dynamic>?> fetchDiscover() async {
    fetched.add('discover');
    return data[CacheArea.discover];
  }

  @override
  Future<Map<String, dynamic>?> fetchPodcast(String podcastId) async {
    fetched.add('podcast:$podcastId');
    return data[CacheArea.podcast];
  }

  @override
  Future<Map<String, dynamic>?> fetchEpisodes(String podcastId) async {
    fetched.add('episodes:$podcastId');
    return data[CacheArea.episodes];
  }

  @override
  Future<Map<String, dynamic>?> fetchSettings() async {
    fetched.add('settings');
    return data[CacheArea.settings];
  }

  @override
  Future<bool> pushDirty(CacheArea area, CachedEntry<dynamic> entry) async {
    pushed.add(area);
    return acknowledgePush;
  }
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('ecocast_hive_test');
    Hive.init(tempDir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  // Fresh Hive boxes per test (delete any leftovers from prior runs).
  setUp(() async {
    await Hive.close();
    await for (final entry in tempDir.list()) {
      await entry.delete(recursive: true);
    }
  });

  group('HiveOfflineCacheRepository', () {
    test(
      'account and guest caches never reuse private data or legacy boxes',
      () async {
        final legacy = await Hive.openBox<Map>(CacheArea.profile.boxName);
        await legacy.put(
          CacheArea.singleKey,
          CachedEntry(
            data: {'name': 'legacy owner'},
            cachedAt: DateTime.now(),
          ).toMap(),
        );
        final a = HiveOfflineCacheRepository(ownerId: 'account-a');
        final b = HiveOfflineCacheRepository(ownerId: 'account-b');
        final guest = HiveOfflineCacheRepository();
        addTearDown(a.close);
        addTearDown(b.close);
        addTearDown(guest.close);
        for (final area in [
          CacheArea.profile,
          CacheArea.settings,
          CacheArea.history,
        ]) {
          await a.write(area, CacheArea.singleKey, {'private': 'A'});
          expect(await b.readData(area, CacheArea.singleKey), isNull);
          expect(await guest.readData(area, CacheArea.singleKey), isNull);
        }
        expect(
          await b.readData(CacheArea.profile, CacheArea.singleKey),
          isNull,
        );
      },
    );

    test(
      'retiring an account blocks late writes without closing its next handle',
      () async {
        final old = HiveOfflineCacheRepository(ownerId: 'account-a');
        await old.write(CacheArea.history, 'history', {'owner': 'A'});
        old.retire();
        final returned = HiveOfflineCacheRepository(ownerId: 'account-a');
        addTearDown(returned.close);
        expect(await returned.readData(CacheArea.history, 'history'), {
          'owner': 'A',
        });
        await expectLater(
          old.write(CacheArea.history, 'late', {'owner': 'A'}),
          throwsStateError,
        );
        await returned.write(CacheArea.history, 'fresh', {'owner': 'A'});
        expect(await returned.count(CacheArea.history), 2);
      },
    );

    test('write/read round-trips JSON data', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      final podcast = {'id': 1, 'title': 'The Future of AI'};
      await repo.write(CacheArea.podcast, '1', podcast);

      final entry = await repo.read<Map<String, dynamic>>(
        CacheArea.podcast,
        '1',
      );
      expect(entry, isNotNull);
      expect(entry!.data['title'], 'The Future of AI');
      expect(entry.isFresh(), isTrue);
      expect(entry.expiresAt, isNotNull); // area default TTL (24h)
    });

    test('readData returns null for missing keys', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      expect(
        await repo.readData<Map<String, dynamic>>(CacheArea.home, 'x'),
        isNull,
      );
    });

    test('user-owned areas never expire; ttl override wins', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      await repo.write(CacheArea.bookmarks, CacheArea.singleKey, {
        'ids': [1, 2],
      });
      final bookmarks = await repo.read(
        CacheArea.bookmarks,
        CacheArea.singleKey,
      );
      expect(bookmarks!.expiresAt, isNull); // Duration.zero → no expiry

      await repo.write(CacheArea.home, CacheArea.singleKey, {
        'greeting': 'hi',
      }, ttl: const Duration(milliseconds: 50));
      expect(await repo.isFresh(CacheArea.home, CacheArea.singleKey), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(await repo.isFresh(CacheArea.home, CacheArea.singleKey), isFalse);
    });

    test('remove / clearArea / keys / count', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      await repo.write(CacheArea.podcast, '1', {'id': 1});
      await repo.write(CacheArea.podcast, '2', {'id': 2});
      expect(await repo.count(CacheArea.podcast), 2);
      expect(await repo.keys(CacheArea.podcast), ['1', '2']);

      await repo.remove(CacheArea.podcast, '1');
      expect(await repo.count(CacheArea.podcast), 1);

      await repo.clearArea(CacheArea.podcast);
      expect(await repo.count(CacheArea.podcast), 0);
    });

    test('dirty flag round-trips and dirtyEntries lists them', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      await repo.write(CacheArea.settings, CacheArea.singleKey, {
        'theme': 'dark',
      }, dirty: true);
      await repo.write(CacheArea.home, CacheArea.singleKey, {'x': 1});

      final dirty = await repo.dirtyEntries(CacheArea.settings);
      expect(dirty, hasLength(1));
      expect((dirty.single.data as Map)['theme'], 'dark');

      await repo.setDirty(
        CacheArea.settings,
        CacheArea.singleKey,
        dirty: false,
      );
      expect(await repo.dirtyEntries(CacheArea.settings), isEmpty);
    });

    test('changes stream emits write/delete/clear events', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      final events = <CacheChange>[];
      final sub = repo.changes.listen(events.add);
      addTearDown(sub.cancel);

      await repo.write(CacheArea.home, CacheArea.singleKey, {'a': 1});
      await repo.remove(CacheArea.home, CacheArea.singleKey);
      await Future<void>.delayed(Duration.zero);

      expect(events.map((e) => e.type).toList(), [
        CacheChangeType.write,
        CacheChangeType.delete,
      ]);
    });

    test('clearAll wipes every area', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      await repo.write(CacheArea.home, CacheArea.singleKey, {'a': 1});
      await repo.write(CacheArea.profile, CacheArea.singleKey, {'b': 2});
      await repo.clearAll();
      expect(await repo.count(CacheArea.home), 0);
      expect(await repo.count(CacheArea.profile), 0);
    });

    test('data survives a fresh instance (disk persistence)', () async {
      // Instance A writes and closes — simulates a previous app session.
      final repoA = HiveOfflineCacheRepository();
      await repoA.write(CacheArea.podcast, '42', {
        'id': 42,
        'title': 'Persisted',
      }, etag: 'etag-1');
      await repoA.write(CacheArea.settings, CacheArea.singleKey, {
        'theme': 'dark',
      }, dirty: true);
      await repoA.close();

      // Instance B reads from the same Hive dir — a fresh app launch.
      final repoB = HiveOfflineCacheRepository();
      addTearDown(repoB.close);
      final podcast = await repoB.read<Map<String, dynamic>>(
        CacheArea.podcast,
        '42',
      );
      expect(podcast, isNotNull);
      expect(podcast!.data['title'], 'Persisted');
      expect(podcast.etag, 'etag-1');
      expect(podcast.isFresh(), isTrue);

      final settings = await repoB.readData<Map<String, dynamic>>(
        CacheArea.settings,
        CacheArea.singleKey,
      );
      expect(settings?['theme'], 'dark');
      final dirty = await repoB.dirtyEntries(CacheArea.settings);
      expect(dirty, hasLength(1)); // dirty flag survived too
    });
  });

  group('OfflineSyncCoordinator', () {
    test(
      'a fetch completing after an account switch cannot populate any cache',
      () async {
        final repo = HiveOfflineCacheRepository(ownerId: 'account-a');
        addTearDown(repo.close);
        final pending = Completer<Map<String, dynamic>?>();
        final source = _DelayedProfileSource(pending.future);
        var current = true;
        final coordinator = OfflineSyncCoordinator(
          cache: repo,
          source: source,
          isCurrentAccount: () => current,
        );
        addTearDown(coordinator.dispose);
        final sync = coordinator.syncArea(CacheArea.profile);
        current = false;
        pending.complete({'name': 'A private profile'});
        await sync;
        expect(
          await repo.readData(CacheArea.profile, CacheArea.singleKey),
          isNull,
        );
        expect(await coordinator.syncArea(CacheArea.profile), SyncStatus.idle);
      },
    );

    test('syncArea fetches fresh data and clears dirty after push', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      final source = _FakeSource(
        data: {
          CacheArea.settings: {'theme': 'system'},
          CacheArea.home: {'hero': 'fresh'},
        },
      );

      // Locally-changed setting, marked dirty.
      await repo.write(CacheArea.settings, CacheArea.singleKey, {
        'theme': 'dark',
      }, dirty: true);

      final coordinator = OfflineSyncCoordinator(cache: repo, source: source);
      addTearDown(coordinator.dispose);

      await coordinator.syncArea(CacheArea.settings);
      expect(source.pushed, [CacheArea.settings]);
      expect(await repo.dirtyEntries(CacheArea.settings), isEmpty);
      final refreshed = await repo.readData<Map<String, dynamic>>(
        CacheArea.settings,
        CacheArea.singleKey,
      );
      expect(refreshed?['theme'], 'system'); // server truth wins

      await coordinator.syncArea(CacheArea.home);
      final home = await repo.readData<Map<String, dynamic>>(
        CacheArea.home,
        CacheArea.singleKey,
      );
      expect(home?['hero'], 'fresh');
      expect(source.fetched, contains('home'));
    });

    test('null fetch keeps the cached copy', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      await repo.write(CacheArea.home, CacheArea.singleKey, {'hero': 'old'});
      final coordinator = OfflineSyncCoordinator(
        cache: repo,
        source: _FakeSource(), // serves nothing
      );
      addTearDown(coordinator.dispose);

      await coordinator.syncArea(CacheArea.home);
      final home = await repo.readData<Map<String, dynamic>>(
        CacheArea.home,
        CacheArea.singleKey,
      );
      expect(home?['hero'], 'old'); // untouched
    });

    test('unavailable fetch reports skipped instead of synced', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);
      final coordinator = OfflineSyncCoordinator(
        cache: repo,
        source: CacheSyncSource(),
      );
      addTearDown(coordinator.dispose);

      expect(await coordinator.syncArea(CacheArea.home), SyncStatus.skipped);
      expect(await coordinator.syncAll(), SyncStatus.partial);
    });

    test('unacknowledged dirty push remains dirty and fails sync', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);
      await repo.write(CacheArea.settings, CacheArea.singleKey, {
        'theme': 'dark',
      }, dirty: true);
      final source = _FakeSource()..acknowledgePush = false;
      final coordinator = OfflineSyncCoordinator(cache: repo, source: source);
      addTearDown(coordinator.dispose);

      expect(await coordinator.syncArea(CacheArea.settings), SyncStatus.failed);
      expect(await repo.dirtyEntries(CacheArea.settings), hasLength(1));
    });

    test('collection areas re-fetch each cached key', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      final source = _FakeSource(
        data: {
          CacheArea.podcast: {'id': 99, 'title': 'Fresh'},
        },
      );

      await repo.write(CacheArea.podcast, '7', {'id': 7, 'title': 'Stale'});
      await repo.write(CacheArea.podcast, '8', {'id': 8, 'title': 'Stale'});

      final coordinator = OfflineSyncCoordinator(cache: repo, source: source);
      addTearDown(coordinator.dispose);

      await coordinator.syncArea(CacheArea.podcast);
      expect(source.fetched, containsAll(['podcast:7', 'podcast:8']));
      final refreshed = await repo.readData<Map<String, dynamic>>(
        CacheArea.podcast,
        '7',
      );
      expect(refreshed?['title'], 'Fresh'); // overwritten by source payload
    });

    test('auto-sync fires on the offline→online edge', () async {
      final repo = HiveOfflineCacheRepository();
      addTearDown(repo.close);

      final source = _FakeSource(
        data: {
          CacheArea.home: {'hero': 'auto-synced'},
        },
      );
      final controller = StreamController<bool>.broadcast();
      final network = StreamNetworkStatus(false, controller.stream);

      final coordinator = OfflineSyncCoordinator(
        cache: repo,
        source: source,
        network: network,
      );
      addTearDown(coordinator.dispose);
      addTearDown(network.dispose);

      expect(coordinator.status.value, SyncStatus.idle);
      await coordinator.start();
      // Still offline → status flips to offline, no fetch.
      expect(coordinator.status.value, SyncStatus.offline);
      expect(source.fetched, isEmpty);

      // Connectivity returns → auto sync. Poll until the async chain
      // (stream hops + Hive writes) settles, so the assertion is
      // deterministic regardless of event-loop scheduling.
      controller.add(true);
      for (var i = 0; i < 50 && !source.fetched.contains('home'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      expect(source.fetched, contains('home'));
      final home = await repo.readData<Map<String, dynamic>>(
        CacheArea.home,
        CacheArea.singleKey,
      );
      expect(home?['hero'], 'auto-synced');
      await controller.close();
    });

    test(
      'discover cache round-trips trending searches, rooms and last results',
      () async {
        final repo = HiveOfflineCacheRepository();
        addTearDown(repo.close);

        final payload = DiscoverCachePayload(
          trendingSearches: const [
            TrendingSearch(query: 'ai', searchCount: 42),
          ],
          trendingRooms: const [
            DiscoverLiveRoom(
              id: 1,
              title: 'Nightly Tech Live',
              hostName: 'Priya Nair',
              hostAvatar: '',
              category: 'Technology',
              listenerCount: 987,
            ),
          ],
          lastResults: const DiscoverSearchResults(
            hashtags: [
              DiscoverHashtag(tag: 'AI', usageCount: 3, trendingScore: 1),
            ],
          ),
        );

        await saveDiscoverCache(repo, payload);
        final loaded = await loadDiscoverCache(repo);

        expect(loaded, isNotNull);
        expect(loaded!.trendingSearches?.first.query, 'ai');
        expect(loaded.trendingRooms?.first.title, 'Nightly Tech Live');
        expect(loaded.trendingRooms?.first.listenerCount, 987);
        expect(loaded.lastResults?.hashtags.first.tag, 'AI');
      },
    );
  });
}

class _DelayedProfileSource extends CacheSyncSource {
  _DelayedProfileSource(this.profile);
  final Future<Map<String, dynamic>?> profile;
  @override
  Future<Map<String, dynamic>?> fetchProfile() => profile;
}
