import 'dart:async';
import 'dart:typed_data';

import 'package:ecocast/features/creator/episode_upload_data.dart';
import 'package:ecocast/features/creator/episode_upload_provider.dart';
import 'package:ecocast/repositories/episode_upload_repository.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('Studio can select a newly created show after a standalone upload', () async {
    final container = ProviderContainer(overrides: [
      episodeUploadRepositoryProvider.overrideWithValue(_PendingEpisodeRepository()),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(episodeUploadProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    notifier.selectStandaloneEpisode();
    notifier.selectPodcast('new', availableShows: const [
      PodcastChoice(id: 'new', publicId: 2, title: 'New show'),
    ]);
    final state = container.read(episodeUploadProvider);
    expect(state.selectedPodcast?.title, 'New show');
    expect(state.draft.podcastId, 'new');
    expect(state.isStandaloneEpisode, isFalse);
  });

  test('picked MP3 keeps original filename for web-safe Storage extension', () async {
    final repository = _PendingEpisodeRepository();
    final container = ProviderContainer(
      overrides: [episodeUploadRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    container.read(episodeUploadProvider);
    final notifier = container.read(episodeUploadProvider.notifier);
    final mp3 = XFile.fromData(
      Uint8List.fromList([0x49, 0x44, 0x33, 0, 0, 0]),
      name: 'Sunday Sermon.MP3',
      // cross_file's native VM XFile.fromData ignores 'name' and derives
      // it from 'path'; web XFile.fromData uses 'name'. Set both so this
      // fixture tests the same picked filename on every platform.
      path: 'Sunday Sermon.MP3',
      mimeType: 'audio/mpeg',
    );
    await notifier.usePickedAudioFile(mp3);

    final draft = container.read(episodeUploadProvider).draft;
    expect(draft.audioFilePath, 'Sunday Sermon.MP3');
    expect(draft.audioFileBytes, isNotEmpty);
  });

  test('picked audio rejects unsupported file extension before upload', () async {
    final repository = _PendingEpisodeRepository();
    final container = ProviderContainer(
      overrides: [episodeUploadRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    container.read(episodeUploadProvider);
    final notifier = container.read(episodeUploadProvider.notifier);
    final invalid = XFile.fromData(
      Uint8List.fromList([1, 2, 3]),
      name: 'script.exe',
      path: 'script.exe',
    );
    await expectLater(notifier.usePickedAudioFile(invalid), throwsStateError);
    expect(container.read(episodeUploadProvider).draft.hasAudio, isFalse);
  });

  test('unsigned-in episode saves stop before any media upload', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('Unexpected network request', 500);
      }),
    );
    addTearDown(client.dispose);
    final repository = SupabaseEpisodeUploadRepository(client: client);
    const draft = EpisodeDraft(
      title: 'Not yet signed in',
      description: 'Do not upload media.',
    );

    await expectLater(repository.publish(draft), throwsStateError);
    await expectLater(repository.saveDraft(draft), throwsStateError);
    expect(requests, isEmpty);
  });

  test('clearing upload progress removes a stale error', () {
    final errored = const EpisodeUploadState().copyWith(
      progress: const EpisodeUploadProgress(
        status: EpisodeUploadStatus.error,
        error: 'The previous file failed.',
      ),
    );
    expect(errored.hasError, isTrue);

    final recovered = errored.copyWith(clearProgress: true);
    expect(recovered.progress, isNull);
    expect(recovered.hasError, isFalse);
  });

  test('choosing another audio file clears the previous upload error', () async {
    final container = ProviderContainer(
      overrides: [
        episodeUploadRepositoryProvider.overrideWithValue(
          _PendingEpisodeRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(episodeUploadProvider);
    final notifier = container.read(episodeUploadProvider.notifier);

    await notifier.publish();
    expect(container.read(episodeUploadProvider).hasError, isTrue);

    notifier.setAudioFile(
      'retry.mp3',
      Uint8List.fromList([0x49, 0x44, 0x33]),
    );
    expect(container.read(episodeUploadProvider).hasError, isFalse);
    expect(container.read(episodeUploadProvider).draft.hasAudio, isTrue);
  });

  test('saving a draft dismisses the blocking progress state', () async {
    final container = ProviderContainer(
      overrides: [
        episodeUploadRepositoryProvider.overrideWithValue(
          _PendingEpisodeRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(episodeUploadProvider);
    final notifier = container.read(episodeUploadProvider.notifier);

    notifier.updateTitle('Unpublished draft');
    await notifier.saveDraft();

    final saved = container.read(episodeUploadProvider);
    expect(saved.draft.id, '1');
    expect(saved.isSavingDraft, isFalse);
    expect(saved.progress?.status, EpisodeUploadStatus.idle);
    expect(saved.hasError, isFalse);
  });

  for (final expectation in <({EpisodeVisibility visibility, String message})>[
    (
      visibility: EpisodeVisibility.private,
      message: 'Episode saved as a draft.',
    ),
    (
      visibility: EpisodeVisibility.scheduled,
      message: 'Episode scheduled.',
    ),
  ]) {
    test('publish reports the correct ${expectation.visibility.name} outcome', () async {
      final repository = _PendingEpisodeRepository();
      final container = ProviderContainer(
        overrides: [
          episodeUploadRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      container.read(episodeUploadProvider);
      final notifier = container.read(episodeUploadProvider.notifier);
      notifier
        ..selectStandaloneEpisode()
        ..updateTitle('Unpublished episode')
        ..updateDescription('A recording for later.')
        ..updateVisibility(expectation.visibility)
        ..setAudioFile('episode.mp3', Uint8List.fromList([1, 2, 3]));
      if (expectation.visibility == EpisodeVisibility.scheduled) {
        notifier.updateScheduledDate(DateTime.now().add(const Duration(days: 1)));
      }

      final publishing = notifier.publish();
      repository.publishResult.complete(
        EpisodePublishResult(
          episodeId: '43',
          title: 'Unpublished episode',
          publishedAt: DateTime.now(),
        ),
      );
      await publishing;

      final finished = container.read(episodeUploadProvider);
      expect(finished.isSuccess, isTrue);
      expect(finished.progress?.message, expectation.message);
    });
  }

  test('two rapid publish taps submit only one episode', () async {
    final repository = _PendingEpisodeRepository();
    final container = ProviderContainer(
      overrides: [
        episodeUploadRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.read(episodeUploadProvider);
    final notifier = container.read(episodeUploadProvider.notifier);
    notifier
      ..selectStandaloneEpisode()
      ..updateTitle('Only once')
      ..updateDescription('No duplicate uploads.')
      ..setAudioFile('one.mp3', Uint8List.fromList([1, 2, 3]));

    final first = notifier.publish();
    final second = notifier.publish();
    expect(repository.publishCalls, 1);

    repository.publishResult.complete(
      EpisodePublishResult(
        episodeId: '44',
        title: 'Only once',
        publishedAt: DateTime.now(),
      ),
    );
    await Future.wait([first, second]);
    expect(container.read(episodeUploadProvider).isSuccess, isTrue);
  });

  test('a late draft event cannot reopen a completed save overlay', () async {
    final repository = _ProgressEmittingEpisodeRepository();
    addTearDown(() async {
      await repository.events.close();
    });
    final container = ProviderContainer(
      overrides: [
        episodeUploadRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.read(episodeUploadProvider);
    for (var attempt = 0;
        attempt < 50 && !repository.events.hasListener;
        attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(repository.events.hasListener, isTrue);
    final notifier = container.read(episodeUploadProvider.notifier);
    notifier.updateTitle('Saved episode');
    await notifier.saveDraft();
    expect(container.read(episodeUploadProvider).isSavingDraft, isFalse);

    repository.events.add(
      const EpisodeUploadProgress(
        status: EpisodeUploadStatus.savingDraft,
        progress: 1,
        message: 'Late draft progress',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final state = container.read(episodeUploadProvider);
    expect(state.isSavingDraft, isFalse);
    expect(state.draft.id, '1');
  });

  test(
    'publish enters uploading state before the repository completes',
    () async {
      final repository = _PendingEpisodeRepository();
      final container = ProviderContainer(
        overrides: [
          episodeUploadRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      container.read(episodeUploadProvider);
      while (container.read(episodeUploadProvider).myPodcasts.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }

      final notifier = container.read(episodeUploadProvider.notifier);
      notifier
        ..updateTitle('Field Notes')
        ..updateDescription('A short field recording episode.')
        ..selectPodcast('podcast-id')
        ..setAudioFile(
          '/device/field-notes.mp3',
          Uint8List.fromList([1, 2, 3]),
        );
      expect(container.read(episodeUploadProvider).errors, isEmpty);

      final publish = notifier.publish();
      final uploading = container.read(episodeUploadProvider);
      expect(uploading.progress?.status, EpisodeUploadStatus.uploadingAudio);
      expect(uploading.progress?.message, 'Preparing your episode upload...');

      repository.publishResult.complete(
        EpisodePublishResult(
          episodeId: '42',
          title: 'Field Notes',
          publishedAt: DateTime.now(),
        ),
      );
      await publish;
      expect(container.read(episodeUploadProvider).isSuccess, isTrue);
    },
  );
}

class _PendingEpisodeRepository implements EpisodeUploadRepository {
  final publishResult = Completer<EpisodePublishResult>();
  int publishCalls = 0;

  @override
  Stream<EpisodeUploadProgress> get uploadProgress => const Stream.empty();

  @override
  Future<List<PodcastChoice>> getMyPodcasts() async => const [
    PodcastChoice(id: 'podcast-id', publicId: 1, title: 'Field Notes'),
  ];

  @override
  List<String> getTrendingTags() => const [];

  @override
  Future<Duration> parseAudioDuration(String filePath) async => Duration.zero;

  @override
  Future<EpisodePublishResult> publish(EpisodeDraft draft) {
    publishCalls++;
    return publishResult.future;
  }

  @override
  Future<String> saveDraft(EpisodeDraft draft) async => '1';

  @override
  Future<String> uploadAudioBytes(
    Uint8List bytes,
    String ext, {
    bool isPremium = false,
  }) async =>
      'audio-url';

  @override
  Future<String> uploadThumbnailBytes(Uint8List bytes, String ext) async =>
      'thumbnail-url';

  @override
  Future<void> deleteEpisode(String episodeId) async {}
}

class _ProgressEmittingEpisodeRepository extends _PendingEpisodeRepository {
  final events = StreamController<EpisodeUploadProgress>.broadcast();

  @override
  Stream<EpisodeUploadProgress> get uploadProgress => events.stream;
}
