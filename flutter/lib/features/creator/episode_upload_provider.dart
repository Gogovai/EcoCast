import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/episode_upload_repository.dart';
import '../home/home_provider.dart' show newEpisodesProvider;
import '../discover/discover_provider.dart' show discoverShelvesProvider;
import 'studio_provider.dart' show studioProvider;
import 'episode_upload_data.dart';
import 'picked_duration.dart'
    if (dart.library.js_interop) 'picked_duration_web.dart';

class EpisodeUploadState {
  const EpisodeUploadState({
    this.draft = const EpisodeDraft(),
    this.progress,
    this.trendingTags = const [],
    this.myPodcasts = const [],
    this.selectedPodcastId,
    this.isStandaloneEpisode = false,
    this.podcastsLoaded = false,
    this.publishResult,
    this.tagInput = '',
    this.chapterTitleInput = '',
    this.chapterTimeInput = '',
  });

  final EpisodeDraft draft;
  final EpisodeUploadProgress? progress;
  final List<String> trendingTags;
  final List<PodcastChoice> myPodcasts;
  final String? selectedPodcastId;
  final bool isStandaloneEpisode;
  final bool podcastsLoaded;
  final EpisodePublishResult? publishResult;
  final String tagInput;
  final String chapterTitleInput;
  final String chapterTimeInput;

  bool get isPublishing =>
      progress?.status == EpisodeUploadStatus.publishing ||
      progress?.status == EpisodeUploadStatus.uploadingAudio ||
      progress?.status == EpisodeUploadStatus.uploadingThumbnail;
  bool get isSavingDraft => progress?.status == EpisodeUploadStatus.savingDraft;
  bool get isSuccess => progress?.status == EpisodeUploadStatus.success;
  bool get hasError => progress?.status == EpisodeUploadStatus.error;

  Map<String, String> get errors {
    final e = <String, String>{};
    if (draft.title.trim().isEmpty) e['title'] = 'Title is required';
    if (draft.title.trim().length > 200)
      e['title'] = 'Title must be 200 characters or less';
    if (draft.description.trim().isEmpty)
      e['description'] = 'Description is required';
    if (draft.description.trim().length > 5000)
      e['description'] = 'Description must be 5000 characters or less';
    if (!isStandaloneEpisode && selectedPodcastId == null)
      e['podcast'] = 'Select a podcast or publish this as a standalone episode';
    if (!draft.hasAudio)
      e['audio'] = 'Select a non-empty audio file before publishing';
    if (draft.visibility == EpisodeVisibility.scheduled &&
        draft.scheduledDate == null) {
      e['scheduled'] = 'Choose a publication date and time';
    }
    if (draft.tags.length > 30) e['tags'] = 'Maximum 30 tags';
    return e;
  }

  bool get hasErrors => errors.isNotEmpty;

  EpisodeUploadState copyWith({
    EpisodeDraft? draft,
    EpisodeUploadProgress? progress,
    bool clearProgress = false,
    List<String>? trendingTags,
    List<PodcastChoice>? myPodcasts,
    String? selectedPodcastId,
    bool clearSelectedPodcast = false,
    bool? isStandaloneEpisode,
    bool? podcastsLoaded,
    EpisodePublishResult? publishResult,
    String? tagInput,
    String? chapterTitleInput,
    String? chapterTimeInput,
  }) {
    return EpisodeUploadState(
      draft: draft ?? this.draft,
      progress: clearProgress ? null : progress ?? this.progress,
      trendingTags: trendingTags ?? this.trendingTags,
      myPodcasts: myPodcasts ?? this.myPodcasts,
      selectedPodcastId: clearSelectedPodcast
          ? null
          : selectedPodcastId ?? this.selectedPodcastId,
      isStandaloneEpisode: isStandaloneEpisode ?? this.isStandaloneEpisode,
      podcastsLoaded: podcastsLoaded ?? this.podcastsLoaded,
      publishResult: publishResult ?? this.publishResult,
      tagInput: tagInput ?? this.tagInput,
      chapterTitleInput: chapterTitleInput ?? this.chapterTitleInput,
      chapterTimeInput: chapterTimeInput ?? this.chapterTimeInput,
    );
  }

  PodcastChoice? get selectedPodcast {
    if (isStandaloneEpisode || selectedPodcastId == null) return null;
    return myPodcasts.where((p) => p.id == selectedPodcastId).firstOrNull;
  }
}

class EpisodeUploadNotifier extends Notifier<EpisodeUploadState> {
  EpisodeUploadRepository get _repo =>
      ref.read(episodeUploadRepositoryProvider);
  StreamSubscription<EpisodeUploadProgress>? _progressSub;
  bool _savingDraftInFlight = false;
  bool _publishingInFlight = false;

  @override
  EpisodeUploadState build() {
    ref.onDispose(() => _progressSub?.cancel());
    Future<void>.microtask(_loadMetaData);
    return EpisodeUploadState(draft: EpisodeDraft(createdAt: DateTime.now()));
  }

  Future<void> _loadMetaData() async {
    try {
      final tags = _repo.getTrendingTags();
      if (ref.mounted) state = state.copyWith(trendingTags: tags);
      await _loadMyPodcasts();
      if (!ref.mounted) return;
      await _progressSub?.cancel();
      _progressSub = _repo.uploadProgress.listen((progress) {
        if (!ref.mounted) return;
        // The broadcast stream may deliver the last progress event after the
        // corresponding Future completed. Never reopen a finished overlay.
        if (progress.status == EpisodeUploadStatus.savingDraft &&
            !_savingDraftInFlight) {
          return;
        }
        if (const {
              EpisodeUploadStatus.uploadingAudio,
              EpisodeUploadStatus.uploadingThumbnail,
              EpisodeUploadStatus.publishing,
              EpisodeUploadStatus.success,
            }.contains(progress.status) &&
            !_savingDraftInFlight &&
            !_publishingInFlight) {
          return;
        }
        state = state.copyWith(progress: progress);
      });
    } catch (error) {
      if (ref.mounted)
        _setError(_friendlyError(error, 'Could not load episode upload data.'));
    }
  }

  int _showRevision = 0;

  Future<void> _loadMyPodcasts() async {
    final revision = ++_showRevision;
    try {
      final podcasts = await _repo.getMyPodcasts();
      if (!ref.mounted || revision != _showRevision) return;
      final hasPodcasts = podcasts.isNotEmpty;
      // Default to first podcast if user has podcasts and not explicitly standalone
      final wasStandalone = state.isStandaloneEpisode;
      final shouldBeStandalone = !hasPodcasts || wasStandalone;
      final selected = shouldBeStandalone
          ? null
          : state.selectedPodcastId ?? podcasts.first.id;
      state = state.copyWith(
        myPodcasts: podcasts,
        podcastsLoaded: true,
        isStandaloneEpisode: shouldBeStandalone,
        clearSelectedPodcast: shouldBeStandalone,
        selectedPodcastId: selected,
        draft: shouldBeStandalone
            ? state.draft.copyWith(clearPodcast: true)
            : state.draft.copyWith(podcastId: selected),
      );
    } catch (error) {
      if (ref.mounted && revision == _showRevision) {
        state = state.copyWith(podcastsLoaded: true);
        _setError(_friendlyError(error, 'Could not load your podcasts.'));
      }
    }
  }

  void selectPodcast(String id, {List<PodcastChoice>? availableShows}) {
    // Studio fetched these choices after a show was created or removed.
    if (availableShows != null) _showRevision++;
    state = state.copyWith(
      myPodcasts: availableShows,
      podcastsLoaded: availableShows != null ? true : state.podcastsLoaded,
      selectedPodcastId: id,
      isStandaloneEpisode: false,
      draft: state.draft.copyWith(podcastId: id),
      clearProgress: true,
    );
  }

  void selectStandaloneEpisode() {
    state = state.copyWith(
      clearSelectedPodcast: true,
      isStandaloneEpisode: true,
      draft: state.draft.copyWith(clearPodcast: true, isPremium: false),
      clearProgress: true,
    );
  }

  void updateTitle(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(title: value));
  void updateEpisodeNumber(String value) => state = state.copyWith(
    draft: state.draft.copyWith(episodeNumber: int.tryParse(value)),
  );
  void updateSeason(String value) => state = state.copyWith(
    draft: state.draft.copyWith(season: int.tryParse(value)),
  );
  void updateDescription(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(description: value));
  void updateTranscript(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(transcript: value));
  void updateVisibility(EpisodeVisibility value) =>
      state = state.copyWith(draft: state.draft.copyWith(visibility: value));
  void updateComments(bool value) =>
      state = state.copyWith(draft: state.draft.copyWith(allowComments: value));
  void updatePremium(bool value) =>
      state = state.copyWith(draft: state.draft.copyWith(isPremium: value));
  void updateScheduledDate(DateTime? value) =>
      state = state.copyWith(draft: state.draft.copyWith(scheduledDate: value));

  static const XTypeGroup _audioTypes = XTypeGroup(
    label: 'Audio',
    extensions: ['mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'webm'],
  );

  Future<void> pickAudio() async {
    try {
      final file = await openFile(acceptedTypeGroups: const [_audioTypes]);
      if (file == null) return;
      await usePickedAudioFile(file);
    } catch (error) {
      if (ref.mounted) {
        _setError(
          _friendlyError(error, 'Could not read the selected audio file.'),
        );
      }
    }
  }

  /// Keep the filename supplied by the picker. On Flutter Web [XFile.path]
  /// may be a browser blob URL without an MP3 extension. The original name is
  /// what downstream Storage validation and MIME detection require.
  ///
  /// Exposed separately so picker results can be regression-tested without a
  /// platform-native file chooser.
  Future<void> usePickedAudioFile(XFile file) async {
    final filename = file.name;
    final dot = filename.lastIndexOf('.');
    final extension = dot < 0 ? '' : filename.substring(dot + 1).toLowerCase();
    if (!const {
      'mp3',
      'm4a',
      'aac',
      'wav',
      'ogg',
      'flac',
      'webm',
    }.contains(extension)) {
      throw StateError(
        'Unsupported audio file type. Choose MP3, M4A, AAC, WAV, OGG, FLAC or WebM.',
      );
    }
    final bytes = await file.readAsBytes();
    const maxSize = 200 * 1024 * 1024;
    if (bytes.isEmpty) {
      throw StateError(
        'The selected audio file is empty. Please choose a different file.',
      );
    }
    if (bytes.length > maxSize) {
      throw StateError('Audio file is too large. Maximum size is 200 MB.');
    }

    if (!ref.mounted) return;
    setAudioFile(filename, bytes);

    try {
      // The native duration parser uses the actual local path; web duration
      // parsing is optional and must not block an otherwise valid MP3.
      final duration = await pickedDuration(file, bytes, _repo.parseAudioDuration);
      if (ref.mounted && identical(state.draft.audioFileBytes, bytes) &&
          duration > Duration.zero) {
        state = state.copyWith(draft: state.draft.copyWith(duration: duration));
      }
    } catch (_) {
      // Duration is optional metadata; it must not block a valid upload.
    }
  }

  void setAudioFile(String path, Uint8List bytes) {
    if (bytes.isEmpty)
      throw ArgumentError.value(bytes, 'bytes', 'Must not be empty');
    state = state.copyWith(
      draft: state.draft.copyWith(clearAudio: true).copyWith(audioFilePath: path, audioFileBytes: bytes),
      clearProgress: true,
    );
  }

  void removeAudio() => state = state.copyWith(
    draft: state.draft.copyWith(clearAudio: true),
    clearProgress: true,
  );

  static const XTypeGroup _imageTypes = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp'],
  );

  Future<void> pickThumbnail() async {
    try {
      final file = await openFile(acceptedTypeGroups: const [_imageTypes]);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) throw StateError('The selected thumbnail is empty.');
      if (ref.mounted) {
        state = state.copyWith(
          draft: state.draft.copyWith(
            thumbnailPath: file.name,
            thumbnailBytes: bytes,
          ),
          clearProgress: true,
        );
      }
    } catch (error) {
      if (ref.mounted)
        _setError(_friendlyError(error, 'Could not read the thumbnail.'));
    }
  }

  void removeThumbnail() => state = state.copyWith(
    draft: state.draft.copyWith(clearThumbnail: true),
    clearProgress: true,
  );

  void updateChapterTitleInput(String value) =>
      state = state.copyWith(chapterTitleInput: value);
  void updateChapterTimeInput(String value) =>
      state = state.copyWith(chapterTimeInput: value);

  void addChapter() {
    final title = state.chapterTitleInput.trim();
    final time = _parseDuration(state.chapterTimeInput);
    if (title.isEmpty || time == null) return;
    if (state.draft.duration != null && time >= state.draft.duration!) {
      _setError('Chapter time must be before the episode duration.');
      return;
    }
    final chapters = [
      ...state.draft.chapters,
      ChapterMarker(title: title, startTime: time),
    ]..sort((a, b) => a.startTime.compareTo(b.startTime));
    state = state.copyWith(
      draft: state.draft.copyWith(chapters: chapters),
      chapterTitleInput: '',
      chapterTimeInput: '',
    );
  }

  void removeChapter(int index) {
    if (index < 0 || index >= state.draft.chapters.length) return;
    final chapters = [...state.draft.chapters]..removeAt(index);
    state = state.copyWith(draft: state.draft.copyWith(chapters: chapters));
  }

  Duration? _parseDuration(String input) {
    final parts = input.trim().split(':').map(int.tryParse).toList();
    if (parts.any((p) => p == null)) return null;
    if (parts.length == 2)
      return Duration(minutes: parts[0]!, seconds: parts[1]!);
    if (parts.length == 3)
      return Duration(hours: parts[0]!, minutes: parts[1]!, seconds: parts[2]!);
    return null;
  }

  void updateTagInput(String value) => state = state.copyWith(tagInput: value);
  void addTag(String tag) {
    final trimmed = tag.trim().toLowerCase();
    if (trimmed.isEmpty ||
        state.draft.tags.contains(trimmed) ||
        state.draft.tags.length >= 30)
      return;
    state = state.copyWith(
      draft: state.draft.copyWith(tags: [...state.draft.tags, trimmed]),
      tagInput: '',
    );
  }

  void removeTag(String tag) => state = state.copyWith(
    draft: state.draft.copyWith(
      tags: state.draft.tags.where((t) => t != tag).toList(),
    ),
  );

  void _setError(String message) {
    if (!ref.mounted) return;
    state = state.copyWith(
      progress: EpisodeUploadProgress(
        status: EpisodeUploadStatus.error,
        error: message,
      ),
    );
  }

  String _friendlyError(Object error, String fallback) {
    debugPrint('[upload] request failed: $error');
    return fallback;
  }

  Future<void> saveDraft() async {
    if (_savingDraftInFlight ||
        _publishingInFlight ||
        state.isSavingDraft ||
        state.isPublishing) {
      return;
    }
    if (state.draft.title.trim().isEmpty) {
      _setError('Add an episode title before saving the draft.');
      return;
    }
    _savingDraftInFlight = true;
    try {
      final id = await _repo.saveDraft(state.draft);
      if (ref.mounted) {
        state = state.copyWith(
          draft: state.draft.copyWith(id: id),
          // The repository's final savingDraft progress event must not leave
          // the blocking overlay visible after persistence completes.
          progress: const EpisodeUploadProgress(
            status: EpisodeUploadStatus.idle,
            progress: 1,
            message: 'Draft saved.',
          ),
        );
      }
    } catch (error) {
      _setError(_friendlyError(error, 'Could not save the episode draft.'));
    } finally {
      _savingDraftInFlight = false;
    }
  }

  /// Creator Studio refresh is best effort: a successful persisted episode
  /// must not turn into an upload error if Studio is unavailable or unmounted.
  Future<void> _refreshStudioAfterPublish() async {
    try {
      if (!ref.mounted) return;
      await ref.read(studioProvider.notifier).loadAll(showLoader: false);
    } catch (_) {
      // The published episode remains saved; Studio may load on next visit.
    }
  }

  Future<void> publish() async {
    if (_publishingInFlight ||
        _savingDraftInFlight ||
        state.isPublishing ||
        state.isSavingDraft) {
      return;
    }
    if (state.hasErrors) {
      _setError(state.errors.values.join('; '));
      return;
    }
    state = state.copyWith(
      progress: const EpisodeUploadProgress(
        status: EpisodeUploadStatus.uploadingAudio,
        progress: 0,
        message: 'Preparing your episode upload...',
      ),
    );
    _publishingInFlight = true;
    try {
      final result = await _repo.publish(state.draft);
      if (ref.mounted) {
        // Freshly published episodes must be discoverable without restarting
        // the entire app. These providers otherwise retain the pre-upload
        // empty/shelved results while their screens stay mounted.
        ref.invalidate(newEpisodesProvider);
        ref.invalidate(discoverShelvesProvider);
        unawaited(_refreshStudioAfterPublish());
        state = state.copyWith(
          publishResult: result,
          progress: EpisodeUploadProgress(
            status: EpisodeUploadStatus.success,
            progress: 1,
            message: state.draft.visibility == EpisodeVisibility.private
                ? 'Episode saved as a draft.'
                : state.draft.visibility == EpisodeVisibility.scheduled
                ? 'Episode scheduled.'
                : 'Episode published successfully!',
          ),
        );
      }
    } catch (error) {
      _setError(_friendlyError(error, 'Could not publish the episode.'));
    } finally {
      _publishingInFlight = false;
    }
  }

  void reset() {
    _progressSub?.cancel();
    state = EpisodeUploadState(
      draft: EpisodeDraft(createdAt: DateTime.now()),
      trendingTags: state.trendingTags,
    );
    _loadMetaData();
  }
}

final episodeUploadProvider =
    NotifierProvider<EpisodeUploadNotifier, EpisodeUploadState>(
      EpisodeUploadNotifier.new,
    );
