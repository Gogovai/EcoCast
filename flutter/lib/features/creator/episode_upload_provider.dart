library;

/// State management for the Episode Upload flow.
///
/// Manages the form, chapter markers, tags, audio upload, and publish flow.

import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/episode_upload_repository.dart';
import 'episode_upload_data.dart';

// ═══════════════════════════════════════════════════════════════════
// State
// ═══════════════════════════════════════════════════════════════════

class EpisodeUploadState {
  const EpisodeUploadState({
    this.draft = const EpisodeDraft(),
    this.progress,
    this.trendingTags = const [],
    this.myPodcasts = const [],
    this.selectedPodcastId,
    this.publishResult,
    this.tagInput = '',
    this.chapterTitleInput = '',
    this.chapterTimeInput = '',
  });

  final EpisodeDraft draft;
  final EpisodeUploadProgress? progress;
  final List<String> trendingTags;

  /// Podcasts owned by the creator — the publish target picker.
  final List<PodcastChoice> myPodcasts;
  final String? selectedPodcastId;
  final EpisodePublishResult? publishResult;
  final String tagInput;
  final String chapterTitleInput;
  final String chapterTimeInput;

  bool get isPublishing =>
      progress?.status == EpisodeUploadStatus.publishing ||
      progress?.status == EpisodeUploadStatus.uploadingAudio;

  bool get isSavingDraft => progress?.status == EpisodeUploadStatus.savingDraft;
  bool get isSuccess => progress?.status == EpisodeUploadStatus.success;
  bool get hasError => progress?.status == EpisodeUploadStatus.error;

  Map<String, String> get errors {
    final e = <String, String>{};
    if (draft.title.trim().isEmpty) e['title'] = 'Title is required';
    if (draft.title.trim().length > 200) e['title'] = 'Title must be 200 characters or less';
    if (draft.description.trim().isEmpty) e['description'] = 'Description is required';
    if (draft.description.trim().length > 5000) e['description'] = 'Description must be 5000 characters or less';
    if (!draft.hasAudio) e['audio'] = 'Select a non-empty audio file before publishing';
    if (draft.tags.length > 30) e['tags'] = 'Maximum 30 tags';
    return e;
  }

  bool get hasErrors => errors.isNotEmpty;

  EpisodeUploadState copyWith({
    EpisodeDraft? draft,
    EpisodeUploadProgress? progress,
    List<String>? trendingTags,
    List<PodcastChoice>? myPodcasts,
    String? selectedPodcastId,
    EpisodePublishResult? publishResult,
    String? tagInput,
    String? chapterTitleInput,
    String? chapterTimeInput,
  }) {
    return EpisodeUploadState(
      draft: draft ?? this.draft,
      progress: progress ?? this.progress,
      trendingTags: trendingTags ?? this.trendingTags,
      myPodcasts: myPodcasts ?? this.myPodcasts,
      selectedPodcastId: selectedPodcastId ?? this.selectedPodcastId,
      publishResult: publishResult ?? this.publishResult,
      tagInput: tagInput ?? this.tagInput,
      chapterTitleInput: chapterTitleInput ?? this.chapterTitleInput,
      chapterTimeInput: chapterTimeInput ?? this.chapterTimeInput,
    );
  }

  /// The selected [PodcastChoice], or the first podcast when none picked yet.
  PodcastChoice? get selectedPodcast {
    if (myPodcasts.isEmpty) return null;
    if (selectedPodcastId == null) return myPodcasts.first;
    for (final p in myPodcasts) {
      if (p.id == selectedPodcastId) return p;
    }
    return myPodcasts.first;
  }
}

// ═══════════════════════════════════════════════════════════════════
// Notifier
// ═══════════════════════════════════════════════════════════════════

class EpisodeUploadNotifier extends Notifier<EpisodeUploadState> {
  EpisodeUploadRepository get _repo => ref.read(episodeUploadRepositoryProvider);
  StreamSubscription<EpisodeUploadProgress>? _progressSub;

  @override
  EpisodeUploadState build() {
    _loadMetaData();
    return EpisodeUploadState(
      draft: EpisodeDraft(createdAt: DateTime.now()),
    );
  }

  /// Loads tags + podcasts and listens to upload progress. All state writes
  /// happen after the provider is initialized (deferred past the first
  /// build) — writing state synchronously inside [build] would throw.
  Future<void> _loadMetaData() async {
    await Future<void>.delayed(Duration.zero);
    if (!ref.mounted) return;
    state = state.copyWith(
      trendingTags: _repo.getTrendingTags(),
    );
    _progressSub = _repo.uploadProgress.listen((progress) {
      state = state.copyWith(progress: progress);
    });
    await _loadMyPodcasts();
  }

  Future<void> _loadMyPodcasts() async {
    try {
      final podcasts = await _repo.getMyPodcasts();
      if (!ref.mounted) return;
      state = state.copyWith(
        myPodcasts: podcasts,
        selectedPodcastId: podcasts.isEmpty
            ? null
            : (state.selectedPodcastId ?? podcasts.first.id),
      );
      if (podcasts.isNotEmpty && state.draft.podcastId == null) {
        state = state.copyWith(draft: state.draft.copyWith(podcastId: podcasts.first.id));
      }
    } catch (_) {
      // The publish flow surfaces a clear error if no podcast is available.
    }
  }

  /// Pick which podcast this episode belongs to.
  void selectPodcast(String id) {
    state = state.copyWith(
      selectedPodcastId: id,
      draft: state.draft.copyWith(podcastId: id),
    );
  }

  // ── Draft mutations ───────────────────────────────────────────────

  void updateTitle(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(title: value));

  void updateEpisodeNumber(String value) {
    final num = int.tryParse(value);
    state = state.copyWith(draft: state.draft.copyWith(episodeNumber: num));
  }

  void updateSeason(String value) {
    final num = int.tryParse(value);
    state = state.copyWith(draft: state.draft.copyWith(season: num));
  }

  void updateDescription(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(description: value));

  void updateTranscript(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(transcript: value));

  void updateVisibility(EpisodeVisibility value) =>
      state = state.copyWith(draft: state.draft.copyWith(visibility: value));

  void updatePremium(bool value) =>
      state = state.copyWith(draft: state.draft.copyWith(isPremium: value));

  void updateScheduledDate(DateTime? value) =>
      state = state.copyWith(draft: state.draft.copyWith(scheduledDate: value));

  // ── Audio pick (real file selection) ──────────────────────────────

  static const XTypeGroup _audioTypes = XTypeGroup(
    label: 'Audio',
    extensions: ['mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac'],
  );

  Future<void> pickAudio() async {
    final file = await openFile(acceptedTypeGroups: const [_audioTypes]);
    if (file == null) return;
    final bytes = await file.readAsBytes();

    // Validation failures are surfaced as real errors — a silent return
    // would leave the creator thinking the pick failed for no reason.
    const maxSize = 200 * 1024 * 1024; // 200 MB (bucket limit is 300 MB)
    if (bytes.isEmpty) {
      state = state.copyWith(progress: const EpisodeUploadProgress(
        status: EpisodeUploadStatus.error,
        error: 'The selected audio file is empty. Please choose a different file.',
      ));
      return;
    }
    if (bytes.length > maxSize) {
      state = state.copyWith(progress: const EpisodeUploadProgress(
        status: EpisodeUploadStatus.error,
        error: 'Audio file is too large. Maximum size is 200 MB.',
      ));
      return;
    }

    state = state.copyWith(draft: state.draft.copyWith(
      audioFilePath: file.path,
      audioFileBytes: bytes,
    ));

    // Real duration from the file's metadata (the repo parses it; mock
    // repos simulate it).
    final duration = await _repo.parseAudioDuration(file.path);
    if (duration > Duration.zero) {
      state = state.copyWith(draft: state.draft.copyWith(duration: duration));
    }
  }

  void removeAudio() {
    state = state.copyWith(
      draft: state.draft.copyWith(
        audioFilePath: null,
        audioFileBytes: null,
        duration: null,
      ),
    );
  }

  // ── Thumbnail pick (real file selection) ─────────────────────────

  static const XTypeGroup _imageTypes = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp'],
  );

  Future<void> pickThumbnail() async {
    final file = await openFile(acceptedTypeGroups: const [_imageTypes]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    state = state.copyWith(
      draft: state.draft.copyWith(
        thumbnailPath: file.path,
        thumbnailBytes: bytes,
      ),
    );
  }

  void removeThumbnail() {
    state = state.copyWith(
      draft: state.draft.copyWith(
        thumbnailPath: null,
        thumbnailBytes: null,
      ),
    );
  }

  // ── Chapters ──────────────────────────────────────────────────────

  void updateChapterTitleInput(String value) =>
      state = state.copyWith(chapterTitleInput: value);

  void updateChapterTimeInput(String value) =>
      state = state.copyWith(chapterTimeInput: value);

  void addChapter() {
    final title = state.chapterTitleInput.trim();
    if (title.isEmpty) return;

    final time = _parseDuration(state.chapterTimeInput);
    if (time == null) return;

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
    final chapters = [...state.draft.chapters]..removeAt(index);
    state = state.copyWith(draft: state.draft.copyWith(chapters: chapters));
  }

  Duration? _parseDuration(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final parts = trimmed.split(':').map(int.tryParse).toList();
    if (parts.any((p) => p == null)) return null;

    if (parts.length == 2) {
      return Duration(minutes: parts[0]!, seconds: parts[1]!);
    } else if (parts.length == 3) {
      return Duration(hours: parts[0]!, minutes: parts[1]!, seconds: parts[2]!);
    }
    return null;
  }

  // ── Tags ──────────────────────────────────────────────────────────

  void updateTagInput(String value) => state = state.copyWith(tagInput: value);

  void addTag(String tag) {
    final trimmed = tag.trim().toLowerCase();
    if (trimmed.isEmpty) return;
    if (state.draft.tags.contains(trimmed)) return;
    if (state.draft.tags.length >= 30) return;
    state = state.copyWith(
      draft: state.draft.copyWith(tags: [...state.draft.tags, trimmed]),
      tagInput: '',
    );
  }

  void removeTag(String tag) {
    state = state.copyWith(
      draft: state.draft.copyWith(
        tags: state.draft.tags.where((t) => t != tag).toList(),
      ),
    );
  }

  // ── Actions ──────────────────────────────────────────────────────

  Future<void> saveDraft() async {
    if (state.isSavingDraft) return;
    try {
      final id = await _repo.saveDraft(state.draft);
      state = state.copyWith(draft: state.draft.copyWith(id: id));
    } catch (e) {
      state = state.copyWith(
        progress: const EpisodeUploadProgress(
          status: EpisodeUploadStatus.error,
          error: 'Failed to save draft',
        ),
      );
    }
  }

  Future<void> publish() async {
    if (state.isPublishing) return;
    if (state.hasErrors) {
      // Surface the first validation error so the creator knows exactly
      // what is missing instead of a dead button.
      state = state.copyWith(progress: EpisodeUploadProgress(
        status: EpisodeUploadStatus.error,
        error: state.errors.values.first,
      ));
      return;
    }
    try {
      final result = await _repo.publish(state.draft);
      state = state.copyWith(publishResult: result);
    } catch (e) {
      state = state.copyWith(
        progress: EpisodeUploadProgress(
          status: EpisodeUploadStatus.error,
          // Real backend message when available (e.g. "Create a podcast
          // before publishing episodes."), generic fallback otherwise.
          error: _friendlyPublishError(e),
        ),
      );
    }
  }

  /// Maps repository failures onto clear, actionable messages. StateError
  /// messages come from real validation in the repository layer.
  String _friendlyPublishError(Object e) {
    final raw = e.toString();
    final stateError = raw.startsWith('Bad state: ')
        ? raw.substring('Bad state: '.length).replaceFirst(RegExp(r'$'), '')
        : null;
    if (stateError != null && stateError.isNotEmpty) return stateError;
    if (raw.contains('StorageApiException') || raw.contains('upload')) {
      return 'Audio upload failed. Please check your connection and try again.';
    }
    return 'Publishing failed. Please try again.';
  }

  void reset() {
    _progressSub?.cancel();
    state = EpisodeUploadState(
      draft: EpisodeDraft(createdAt: DateTime.now()),
      trendingTags: state.trendingTags,
    );
    _loadMetaData();
  }

  void dispose() {
    _progressSub?.cancel();
  }
}

final episodeUploadProvider =
    NotifierProvider<EpisodeUploadNotifier, EpisodeUploadState>(
  EpisodeUploadNotifier.new,
);
