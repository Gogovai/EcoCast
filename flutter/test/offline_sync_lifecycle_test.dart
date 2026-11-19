import 'dart:async';
import 'dart:io';

import 'package:ecocast/repositories/offline_cache_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _SlowSource extends CacheSyncSource {
  final home = Completer<Map<String, dynamic>?>();
  final started = Completer<void>();
  final push = Completer<bool>();
  final pushStarted = Completer<void>();
  int discoverCalls = 0;
  @override
  Future<Map<String, dynamic>?> fetchHome() {
    started.complete();
    return home.future;
  }

  @override
  Future<Map<String, dynamic>?> fetchDiscover() async {
    discoverCalls++;
    return null;
  }

  @override
  Future<bool> pushDirty(CacheArea area, CachedEntry<dynamic> entry) {
    pushStarted.complete();
    return push.future;
  }
}

class _SlowCache extends HiveOfflineCacheRepository {
  final ready = Completer<void>();
  @override
  Future<void> init() => ready.future;
}

class _Network implements NetworkStatus {
  int subscriptions = 0;
  final controller = StreamController<bool>.broadcast();
  @override
  bool get isOnline => true;
  @override
  Stream<bool> get onChanged {
    subscriptions++;
    return controller.stream;
  }
}

void main() {
  late Directory directory;
  late HiveOfflineCacheRepository cache;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ecocast_sync_lifecycle');
    Hive.init(directory.path);
    cache = HiveOfflineCacheRepository();
  });
  tearDown(() async {
    await cache.close();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test(
    'disposing in-flight sync prevents stale writes and later fetches',
    () async {
      await cache.write(CacheArea.home, CacheArea.singleKey, {'value': 'old'});
      final source = _SlowSource();
      final sync = OfflineSyncCoordinator(cache: cache, source: source);
      final pending = sync.syncAll();
      await source.started.future;
      await sync.dispose();
      source.home.complete({'value': 'late'});
      expect(await pending, SyncStatus.idle);
      expect(source.discoverCalls, 0);
      expect(await cache.readData(CacheArea.home, CacheArea.singleKey), {
        'value': 'old',
      });
    },
  );

  test('disposed coordinator rejects direct area sync', () async {
    final source = _SlowSource();
    final sync = OfflineSyncCoordinator(cache: cache, source: source);
    await sync.dispose();
    expect(await sync.syncArea(CacheArea.discover), SyncStatus.idle);
    expect(source.discoverCalls, 0);
  });

  test('disposing while a push waits retains its dirty entry', () async {
    await cache.write(CacheArea.settings, CacheArea.singleKey, {
      'value': 'local',
    }, dirty: true);
    final source = _SlowSource();
    final sync = OfflineSyncCoordinator(cache: cache, source: source);
    final pending = sync.syncArea(CacheArea.settings);
    await source.pushStarted.future;
    await sync.dispose();
    source.push.complete(true);
    await pending;
    expect(await cache.dirtyEntries(CacheArea.settings), hasLength(1));
  });

  test('disposing during startup does not attach a network listener', () async {
    final slowCache = _SlowCache();
    final network = _Network();
    final sync = OfflineSyncCoordinator(
      cache: slowCache,
      source: CacheSyncSource(),
      network: network,
    );
    final pending = sync.start();
    await sync.dispose();
    slowCache.ready.complete();
    await pending;
    expect(network.subscriptions, 0);
    await slowCache.close();
    await network.controller.close();
  });
}
