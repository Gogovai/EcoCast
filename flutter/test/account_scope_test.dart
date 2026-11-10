import 'dart:async';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/features/library/downloads_provider.dart';
import 'package:ecocast/features/settings/settings_provider.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/repositories/podcast_repository.dart';
import 'package:ecocast/repositories/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _a = AppUser(id: 'A', email: 'a@example.test', fullName: 'A');
const _b = AppUser(id: 'B', email: 'b@example.test', fullName: 'B');
final _account = NotifierProvider<_Account, AppUser?>(_Account.new);

class _Account extends Notifier<AppUser?> {
  @override
  AppUser? build() => _a;
  void setUser(AppUser? user) => state = user;
}

class _Settings extends Fake implements SettingsRepository {
  final loadResult = Completer<AppSettings>();
  final patches = <Map<String, dynamic>>[];
  Completer<void>? saveResult;

  @override
  Future<AppSettings> load() => loadResult.future;
  @override
  Future<void> savePatch(Map<String, dynamic> patch) async {
    patches.add(Map.of(patch));
    await saveResult?.future;
  }
}

class _Downloads extends Fake implements PodcastRepository {
  final result = Completer<List<LibraryDownload>>();
  final toggle = Completer<void>();
  int loads = 0;
  @override
  Future<List<LibraryDownload>> getDownloadedEntries() {
    loads++;
    return result.future;
  }

  @override
  Future<void> toggleDownload(int episodeId) => toggle.future;
}

LibraryDownload _download(int id, String title) => LibraryDownload(
  podcast: Podcast(
    id: id,
    title: title,
    creator: '',
    creatorAvatar: '',
    cover: '',
    duration: '',
    category: '',
    plays: '',
    isLive: false,
    episodes: 1,
    description: '',
  ),
  episode: Episode(
    id: id,
    number: 1,
    title: title,
    duration: '',
    date: '',
    plays: '',
  ),
);

void main() {
  testWidgets('account switch cancels old debounced settings patches', (
    tester,
  ) async {
    final a = _Settings();
    final b = _Settings();
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) => ref.watch(_account)),
        settingsRepositoryProvider.overrideWith(
          (ref) => ref.watch(_account)?.id == 'A' ? a : b,
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(settingsProvider.notifier).applyPatch({
      'private_account': true,
    });
    expect(container.read(settingsProvider).settings.privateAccount, isTrue);
    container.read(_account.notifier).setUser(_b);
    expect(container.read(settingsProvider).settings.privateAccount, isFalse);
    await tester.pump(const Duration(milliseconds: 700));
    expect(a.patches, isEmpty);
    expect(b.patches, isEmpty);
    container.read(settingsProvider.notifier).applyPatch({
      'show_activity': false,
    });
    await tester.pump(const Duration(milliseconds: 700));
    expect(b.patches, [
      {'show_activity': false},
    ]);
  });

  test(
    'late settings load cannot overwrite a newer account snapshot',
    () async {
      final a = _Settings();
      final b = _Settings();
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) => ref.watch(_account)),
          settingsRepositoryProvider.overrideWith(
            (ref) => ref.watch(_account)?.id == 'A' ? a : b,
          ),
        ],
      );
      addTearDown(container.dispose);
      final pendingA = container.read(settingsProvider.notifier).load();
      container.read(_account.notifier).setUser(_b);
      final pendingB = container.read(settingsProvider.notifier).load();
      b.loadResult.complete(const AppSettings(accentColor: 'B'));
      await pendingB;
      a.loadResult.complete(const AppSettings(accentColor: 'A'));
      await pendingA;
      expect(container.read(settingsProvider).settings.accentColor, 'B');
    },
  );

  test(
    'switch during pending settings flush never sends the next patch',
    () async {
      final a = _Settings()..saveResult = Completer<void>();
      final b = _Settings();
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) => ref.watch(_account)),
          settingsRepositoryProvider.overrideWith(
            (ref) => ref.watch(_account)?.id == 'A' ? a : b,
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(settingsProvider.notifier);
      notifier.applyPatch({'private_account': true});
      final pending = notifier.saveNow({'show_activity': false});
      container.read(_account.notifier).setUser(_b);
      container.read(settingsProvider);
      a.saveResult!.complete();
      await pending;
      expect(a.patches, [
        {'private_account': true},
      ]);
      expect(b.patches, isEmpty);
      expect(container.read(settingsProvider).lastSavedAt, isNull);
    },
  );

  test(
    'downloads reset on switch and ignore an older in-flight load',
    () async {
      final a = _Downloads();
      final b = _Downloads();
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) => ref.watch(_account)),
          podcastRepositoryProvider.overrideWith(
            (ref) => ref.watch(_account)?.id == 'A' ? a : b,
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(downloadsProvider);
      container.read(_account.notifier).setUser(_b);
      expect(container.read(downloadsProvider).downloads, isEmpty);
      b.result.complete([_download(2, 'B episode')]);
      await Future<void>.delayed(Duration.zero);
      a.result.complete([_download(1, 'A private episode')]);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(downloadsProvider).downloads.single.episode.title,
        'B episode',
      );
      container.read(_account.notifier).setUser(null);
      expect(container.read(downloadsProvider).downloads, isEmpty);
      expect(container.read(downloadsProvider).loading, isFalse);
    },
  );

  test(
    'logout during download operation prevents late reload and state changes',
    () async {
      final repo = _Downloads();
      final container = ProviderContainer(
        overrides: [
          currentUserProvider.overrideWith((ref) => ref.watch(_account)),
          podcastRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(downloadsProvider.notifier);
      repo.result.complete([_download(1, 'A private episode')]);
      await Future<void>.delayed(Duration.zero);
      final pending = notifier.remove(_download(1, 'A private episode'));
      container.read(_account.notifier).setUser(null);
      expect(container.read(downloadsProvider).ops, isEmpty);
      repo.toggle.complete();
      expect(await pending, isFalse);
      expect(repo.loads, 1);
      expect(container.read(downloadsProvider).downloads, isEmpty);
    },
  );
}
