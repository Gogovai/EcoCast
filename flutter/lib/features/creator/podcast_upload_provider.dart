library;

/// State management for the Upload Podcast flow.
///
/// Manages the multi-step form, validation, file picks, tags, and publish flow.
import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/podcast_upload_repository.dart';
import 'podcast_upload_data.dart';

// ═══════════════════════════════════════════════════════════════════
// State
// ═══════════════════════════════════════════════════════════════════

class PodcastUploadState {
  const PodcastUploadState({
    this.draft = const PodcastUploadDraft(),
    this.progress,
    this.categories = const [],
    this.languages = const [],
    this.countries = const [],
    this.trendingTags = const [],
    this.publishResult,
    this.tagInput = '',
  });

  final PodcastUploadDraft draft;
  final UploadProgress? progress;
  final List<PodcastCategory> categories;
  final List<String> languages;
  final List<String> countries;
  final List<String> trendingTags;
  final PublishResult? publishResult;
  final String tagInput;

  bool get isPublishing =>
      progress?.status == UploadStatus.publishing ||
      progress?.status == UploadStatus.uploadingCover;

  bool get isSavingDraft => progress?.status == UploadStatus.savingDraft;
  bool get isSuccess => progress?.status == UploadStatus.success;
  bool get hasError => progress?.status == UploadStatus.error;

  /// Validation errors for the form.
  Map<String, String> get errors {
    final e = <String, String>{};
    if (draft.title.trim().isEmpty) e['title'] = 'Title is required';
    if (draft.title.trim().length > 100) e['title'] = 'Title must be 100 characters or less';
    if (draft.subtitle.trim().length > 150) e['subtitle'] = 'Subtitle must be 150 characters or less';
    if (draft.description.trim().isEmpty) e['description'] = 'Description is required';
    if (draft.description.trim().length > 4000) e['description'] = 'Description must be 4000 characters or less';
    if (draft.categoryId == null) e['category'] = 'Select a category';
    if (draft.tags.length > 20) e['tags'] = 'Maximum 20 tags';
    return e;
  }

  bool get hasErrors => errors.isNotEmpty;

  PodcastUploadState copyWith({
    PodcastUploadDraft? draft,
    UploadProgress? progress,
    List<PodcastCategory>? categories,
    List<String>? languages,
    List<String>? countries,
    List<String>? trendingTags,
    PublishResult? publishResult,
    String? tagInput,
  }) {
    return PodcastUploadState(
      draft: draft ?? this.draft,
      progress: progress ?? this.progress,
      categories: categories ?? this.categories,
      languages: languages ?? this.languages,
      countries: countries ?? this.countries,
      trendingTags: trendingTags ?? this.trendingTags,
      publishResult: publishResult ?? this.publishResult,
      tagInput: tagInput ?? this.tagInput,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Notifier
// ═══════════════════════════════════════════════════════════════════

class PodcastUploadNotifier extends Notifier<PodcastUploadState> {
  PodcastUploadRepository get _repo => ref.read(podcastUploadRepositoryProvider);
  StreamSubscription<UploadProgress>? _progressSub;

  @override
  PodcastUploadState build() {
    // Riverpod 3: `state` is not initialized until build() returns, so the
    // full initial state (including metadata) must be constructed here — never
    // read via `state.copyWith` inside build(). The progress listener only
    // fires later, on user-triggered actions, when `state` is safe to mutate.
    _progressSub = _repo.uploadProgress.listen((progress) {
      state = state.copyWith(progress: progress);
    });
    return PodcastUploadState(
      draft: PodcastUploadDraft(createdAt: DateTime.now()),
      categories: _repo.getCategories(),
      languages: _repo.getLanguages(),
      countries: _repo.getCountries(),
      trendingTags: _repo.getTrendingTags(),
    );
  }

  /// (Re)loads metadata + (re)subscribes to upload progress.
  ///
  /// Only called after build() has completed (e.g. from [reset]), so `state`
  /// is guaranteed to be initialized here.
  void _loadMetaData() {
    state = state.copyWith(
      categories: _repo.getCategories(),
      languages: _repo.getLanguages(),
      countries: _repo.getCountries(),
      trendingTags: _repo.getTrendingTags(),
    );

    // Listen to upload progress
    _progressSub = _repo.uploadProgress.listen((progress) {
      state = state.copyWith(progress: progress);
    });
  }

  // ── Draft mutations ───────────────────────────────────────────────

  void updateTitle(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(title: value));

  void updateSubtitle(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(subtitle: value));

  void updateDescription(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(description: value));

  void updateCategory(String? categoryId) =>
      state = state.copyWith(draft: state.draft.copyWith(categoryId: categoryId));

  void updateLanguage(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(language: value));

  void updateCountry(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(country: value));

  void updateExplicit(bool value) =>
      state = state.copyWith(draft: state.draft.copyWith(isExplicit: value));

  void updateCopyright(CopyrightOption value) =>
      state = state.copyWith(draft: state.draft.copyWith(copyright: value));

  void updateAuthor(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(author: value));

  void updateOwnerName(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(ownerName: value));

  void updateOwnerEmail(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(ownerEmail: value));

  void updateVisibility(PodcastVisibility value) =>
      state = state.copyWith(draft: state.draft.copyWith(visibility: value));

  void updateScheduledDate(DateTime? value) =>
      state = state.copyWith(draft: state.draft.copyWith(scheduledDate: value));

  // ── Image picks (real file selection) ─────────────────────────────

  static const XTypeGroup _imageTypes = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp'],
  );

  Future<void> pickCoverImage() async {
    final file = await openFile(acceptedTypeGroups: const [_imageTypes]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    state = state.copyWith(
      draft: state.draft.copyWith(
        coverImagePath: file.path,
        coverImageBytes: bytes,
      ),
    );
  }

  Future<void> pickBannerImage() async {
    final file = await openFile(acceptedTypeGroups: const [_imageTypes]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    state = state.copyWith(
      draft: state.draft.copyWith(
        bannerImagePath: file.path,
        bannerImageBytes: bytes,
      ),
    );
  }

  void removeCoverImage() => state = state.copyWith(
      draft: state.draft.copyWith(coverImagePath: null, coverImageBytes: null));

  void removeBannerImage() => state = state.copyWith(
      draft: state.draft.copyWith(bannerImagePath: null, bannerImageBytes: null));

  // ── Tags ─────────────────────────────────────────────────────────

  void updateTagInput(String value) => state = state.copyWith(tagInput: value);

  void addTag(String tag) {
    final trimmed = tag.trim().toLowerCase();
    if (trimmed.isEmpty) return;
    if (state.draft.tags.contains(trimmed)) return;
    if (state.draft.tags.length >= 20) return;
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
        progress: const UploadProgress(
          status: UploadStatus.error,
          error: 'Failed to save draft',
        ),
      );
    }
  }

  Future<void> publish() async {
    if (state.isPublishing || state.hasErrors) return;
    try {
      final result = await _repo.publish(state.draft);
      state = state.copyWith(publishResult: result);
    } catch (e) {
      state = state.copyWith(
        progress: const UploadProgress(
          status: UploadStatus.error,
          error: 'Failed to publish podcast',
        ),
      );
    }
  }

  void reset() {
    _progressSub?.cancel();
    state = PodcastUploadState(
      draft: PodcastUploadDraft(createdAt: DateTime.now()),
      categories: state.categories,
      languages: state.languages,
      countries: state.countries,
      trendingTags: state.trendingTags,
    );
    _loadMetaData();
  }

  void dispose() {
    _progressSub?.cancel();
  }
}

final podcastUploadProvider =
    NotifierProvider<PodcastUploadNotifier, PodcastUploadState>(
  PodcastUploadNotifier.new,
);
