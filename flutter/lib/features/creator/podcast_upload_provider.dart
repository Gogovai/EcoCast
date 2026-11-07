import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/podcast_upload_repository.dart';
import 'podcast_upload_data.dart';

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
      progress?.status == UploadStatus.uploadingCover ||
      progress?.status == UploadStatus.uploadingBanner;
  bool get isSavingDraft => progress?.status == UploadStatus.savingDraft;
  bool get isSuccess => progress?.status == UploadStatus.success;
  bool get hasError => progress?.status == UploadStatus.error;

  Map<String, String> get errors {
    final e = <String, String>{};
    if (draft.title.trim().isEmpty) e['title'] = 'Title is required';
    if (draft.title.trim().length > 100)
      e['title'] = 'Title must be 100 characters or less';
    if (draft.subtitle.trim().length > 150)
      e['subtitle'] = 'Subtitle must be 150 characters or less';
    if (draft.description.trim().isEmpty)
      e['description'] = 'Description is required';
    if (draft.description.trim().length > 4000)
      e['description'] = 'Description must be 4000 characters or less';
    if (draft.categoryId == null) e['category'] = 'Select a category';
    if (draft.visibility == PodcastVisibility.scheduled &&
        draft.scheduledDate == null)
      e['scheduled'] = 'Choose a publication date and time';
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

class PodcastUploadNotifier extends Notifier<PodcastUploadState> {
  PodcastUploadRepository get _repo =>
      ref.read(podcastUploadRepositoryProvider);
  StreamSubscription<UploadProgress>? _progressSub;

  @override
  PodcastUploadState build() {
    final repo = _repo;
    _progressSub = repo.uploadProgress.listen((progress) {
      if (ref.mounted) state = state.copyWith(progress: progress);
    });
    ref.onDispose(() => _progressSub?.cancel());
    return PodcastUploadState(
      draft: PodcastUploadDraft(createdAt: DateTime.now()),
      categories: repo.getCategories(),
      languages: repo.getLanguages(),
      countries: repo.getCountries(),
      trendingTags: repo.getTrendingTags(),
    );
  }

  void updateTitle(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(title: value));
  void updateSubtitle(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(subtitle: value));
  void updateDescription(String value) =>
      state = state.copyWith(draft: state.draft.copyWith(description: value));
  void updateCategory(String? value) =>
      state = state.copyWith(draft: state.draft.copyWith(categoryId: value));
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

  static const XTypeGroup _imageTypes = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp'],
  );

  Future<void> pickCoverImage() async {
    try {
      final file = await openFile(acceptedTypeGroups: const [_imageTypes]);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) throw StateError('The selected cover image is empty.');
      state = state.copyWith(
        draft: state.draft.copyWith(
          coverImagePath: file.name,
          coverImageBytes: bytes,
        ),
      );
    } catch (error) {
      _setError(_friendlyError(error, 'Could not read the cover image.'));
    }
  }

  Future<void> pickBannerImage() async {
    try {
      final file = await openFile(acceptedTypeGroups: const [_imageTypes]);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty)
        throw StateError('The selected banner image is empty.');
      state = state.copyWith(
        draft: state.draft.copyWith(
          bannerImagePath: file.name,
          bannerImageBytes: bytes,
        ),
      );
    } catch (error) {
      _setError(_friendlyError(error, 'Could not read the banner image.'));
    }
  }

  void removeCoverImage() => state = state.copyWith(
    draft: state.draft.copyWith(
      clearCoverImage: true,
      clearCoverImageBytes: true,
    ),
  );
  void removeBannerImage() => state = state.copyWith(
    draft: state.draft.copyWith(
      clearBannerImage: true,
      clearBannerImageBytes: true,
    ),
  );
  void updateTagInput(String value) => state = state.copyWith(tagInput: value);

  void addTag(String tag) {
    final trimmed = tag.trim().toLowerCase();
    if (trimmed.isEmpty ||
        state.draft.tags.contains(trimmed) ||
        state.draft.tags.length >= 20)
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
      progress: UploadProgress(status: UploadStatus.error, error: message),
    );
  }

  String _friendlyError(Object error, String fallback) {
    final raw = error.toString();
    if (raw.startsWith('Bad state: ')) return raw.substring(11);
    if (raw.contains('StorageException') || raw.contains('StorageApiException'))
      return 'Image upload failed. Check your connection and Storage permissions.';
    if (raw.contains('PostgrestException'))
      return 'The podcast could not be saved. Check your podcast details and try again.';
    return fallback;
  }

  Future<void> saveDraft() async {
    if (state.isSavingDraft) return;
    if (state.draft.title.trim().isEmpty) {
      _setError('Add a podcast title before saving the draft.');
      return;
    }
    try {
      final id = await _repo.saveDraft(state.draft);
      if (ref.mounted)
        state = state.copyWith(draft: state.draft.copyWith(id: id));
    } catch (error) {
      _setError(_friendlyError(error, 'Could not save the podcast draft.'));
    }
  }

  Future<void> publish() async {
    if (state.isPublishing) return;
    if (state.hasErrors) {
      _setError(state.errors.values.first);
      return;
    }
    try {
      final result = state.draft.id != null && state.draft.id!.isNotEmpty
          ? await _repo.updatePodcast(state.draft)
          : await _repo.publish(state.draft);
      if (ref.mounted) state = state.copyWith(publishResult: result);
    } catch (error) {
      _setError(_friendlyError(error, 'Could not publish the podcast.'));
    }
  }

  void reset() {
    _progressSub?.cancel();
    final repo = _repo;
    _progressSub = repo.uploadProgress.listen((progress) {
      if (ref.mounted) state = state.copyWith(progress: progress);
    });
    state = PodcastUploadState(
      draft: PodcastUploadDraft(createdAt: DateTime.now()),
      categories: repo.getCategories(),
      languages: repo.getLanguages(),
      countries: repo.getCountries(),
      trendingTags: repo.getTrendingTags(),
    );
  }
}

final podcastUploadProvider =
    NotifierProvider<PodcastUploadNotifier, PodcastUploadState>(
      PodcastUploadNotifier.new,
    );
