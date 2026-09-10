library;

/// Repository interface for the Upload Podcast flow.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../features/creator/podcast_upload_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Abstract repository
// ═══════════════════════════════════════════════════════════════════

abstract class PodcastUploadRepository {
  /// Upload cover image bytes and return its public Storage URL.
  Future<String> uploadCoverBytes(Uint8List bytes, String ext);

  /// Upload banner image bytes and return its public Storage URL.
  Future<String> uploadBannerBytes(Uint8List bytes, String ext);

  /// Save a draft and return its ID.
  Future<String> saveDraft(PodcastUploadDraft draft);

  /// Publish a podcast. Returns a [PublishResult].
  Future<PublishResult> publish(PodcastUploadDraft draft);

  /// Update an existing podcast (identified by [draft.id]).
  Future<PublishResult> updatePodcast(PodcastUploadDraft draft);

  /// Delete a podcast by its id (draft id).
  Future<void> deletePodcast(String podcastId);

  /// Stream of upload progress events.
  Stream<UploadProgress> get uploadProgress;

  /// Get all available categories.
  List<PodcastCategory> getCategories();

  /// Get all available languages.
  List<String> getLanguages();

  /// Get all available countries.
  List<String> getCountries();

  /// Get trending tag suggestions.
  List<String> getTrendingTags();
}

// ═══════════════════════════════════════════════════════════════════
// Mock implementation
// ═══════════════════════════════════════════════════════════════════

class MockPodcastUploadRepository implements PodcastUploadRepository {
  final _progressController = StreamController<UploadProgress>.broadcast();
  int _draftCounter = 0;

  @override
  Future<String> uploadCoverBytes(Uint8List bytes, String ext) async {
    // Simulate upload steps
    final steps = simulateUploadProgress();
    for (final step in steps) {
      _progressController.add(step);
      await Future.delayed(const Duration(milliseconds: 400));
    }
    return 'https://storage.ecocast.app/covers/mock_cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
  }

  @override
  Future<String> uploadBannerBytes(Uint8List bytes, String ext) async {
    final steps = simulateUploadProgress();
    for (final step in steps) {
      _progressController.add(step);
      await Future.delayed(const Duration(milliseconds: 350));
    }
    return 'https://storage.ecocast.app/banners/mock_banner_${DateTime.now().millisecondsSinceEpoch}.jpg';
  }

  @override
  Future<String> saveDraft(PodcastUploadDraft draft) async {
    _progressController.add(const UploadProgress(
      status: UploadStatus.savingDraft,
      progress: 0.5,
      message: 'Saving draft...',
    ));
    await Future.delayed(const Duration(milliseconds: 600));
    _draftCounter++;
    _progressController.add(const UploadProgress(
      status: UploadStatus.savingDraft,
      progress: 1.0,
      message: 'Draft saved!',
    ));
    return 'draft_$_draftCounter';
  }

  @override
  Future<PublishResult> publish(PodcastUploadDraft draft) async {
    // Simulate cover upload first
    if (draft.coverImageBytes != null) {
      await uploadCoverBytes(draft.coverImageBytes!, 'jpg');
    }
    // Simulate publishing
    _progressController.add(const UploadProgress(
      status: UploadStatus.publishing,
      progress: 0.0,
      message: 'Publishing podcast...',
    ));
    await Future.delayed(const Duration(milliseconds: 800));
    _progressController.add(const UploadProgress(
      status: UploadStatus.publishing,
      progress: 0.6,
      message: 'Almost there...',
    ));
    await Future.delayed(const Duration(milliseconds: 500));
    _progressController.add(const UploadProgress(
      status: UploadStatus.success,
      progress: 1.0,
      message: 'Podcast published successfully!',
    ));
    return PublishResult(
      podcastId: 'pod_${DateTime.now().millisecondsSinceEpoch}',
      title: draft.title,
      publishedAt: DateTime.now(),
    );
  }

  @override
  Future<PublishResult> updatePodcast(PodcastUploadDraft draft) async {
    _progressController.add(const UploadProgress(
      status: UploadStatus.publishing,
      progress: 0.4,
      message: 'Updating podcast...',
    ));
    await Future.delayed(const Duration(milliseconds: 500));
    _progressController.add(const UploadProgress(
      status: UploadStatus.success,
      progress: 1.0,
      message: 'Podcast updated successfully!',
    ));
    return PublishResult(
      podcastId: draft.id ?? 'pod_${DateTime.now().millisecondsSinceEpoch}',
      title: draft.title,
      publishedAt: DateTime.now(),
    );
  }

  @override
  Future<void> deletePodcast(String podcastId) async {
    await Future.delayed(const Duration(milliseconds: 300));
  }

  @override
  Stream<UploadProgress> get uploadProgress => _progressController.stream;

  @override
  List<PodcastCategory> getCategories() => mockCategories;

  @override
  List<String> getLanguages() => mockLanguages;

  @override
  List<String> getCountries() => mockCountries;

  @override
  List<String> getTrendingTags() => mockTrendingTags;

  void dispose() {
    _progressController.close();
  }
}

// ═══════════════════════════════════════════════════════════════════
// Supabase implementation
// ═══════════════════════════════════════════════════════════════════

/// Supabase-backed implementation.
///
/// Uploads cover / banner artwork to public Storage buckets (`covers`,
/// `banners`) and persists podcasts in the `podcasts` table with draft /
/// published / scheduled status. Returns app-facing `PublicId` values (as
/// strings) from `saveDraft` / `publish` / `updatePodcast`, and accepts
/// them in `deletePodcast` — matching the `Podcast` int ids used by the UI.
class SupabasePodcastUploadRepository implements PodcastUploadRepository {
  SupabasePodcastUploadRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final _progressController = StreamController<UploadProgress>.broadcast();

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('PodcastUploadRepository requires a signed-in user.');
    }
    return user.id;
  }

  @override
  Stream<UploadProgress> get uploadProgress => _progressController.stream;

  /// Maps the draft visibility onto the DB status + scheduling columns.
  ({String status, DateTime? scheduledFor}) _statusFor(PodcastUploadDraft d) {
    switch (d.visibility) {
      case PodcastVisibility.scheduled:
        return (status: 'scheduled', scheduledFor: d.scheduledDate);
      case PodcastVisibility.private:
        return (status: 'draft', scheduledFor: null);
      case PodcastVisibility.public:
        return (status: 'published', scheduledFor: null);
    }
  }

  /// Resolves the draft category id to the display name used in the
  /// `podcasts` table (e.g. `tech` → `Technology`).
  String _categoryName(String? categoryId) {
    if (categoryId == null) return 'Other';
    for (final c in mockCategories) {
      if (c.id == categoryId) return c.name;
    }
    return categoryId;
  }

  /// Uploads image bytes to a public bucket and returns its public URL.
  Future<String> _uploadImageBytes(
    Uint8List bytes,
    String ext,
    String bucket, {
    required UploadStatus status,
  }) async {
    final uid = _userId;
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';

    _progressController.add(UploadProgress(
      status: status,
      progress: 0.0,
      message: 'Uploading image...',
    ));

    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
          ),
        );

    _progressController.add(UploadProgress(
      status: status,
      progress: 1.0,
      message: 'Image uploaded!',
    ));
    return _client.storage.from(bucket).getPublicUrl(path);
  }

  Map<String, dynamic> _toRow(
    PodcastUploadDraft d, {
    String? coverUrl,
    String? bannerUrl,
    required String status,
    DateTime? scheduledFor,
  }) {
    final now = DateTime.now().toUtc();
    return {
      'CreatorId': _userId,
      'Title': d.title.trim(),
      'Subtitle': d.subtitle.trim().isEmpty ? null : d.subtitle.trim(),
      'Author': d.author.trim().isEmpty ? null : d.author.trim(),
      'OwnerName': d.ownerName.trim().isEmpty ? null : d.ownerName.trim(),
      'OwnerEmail': d.ownerEmail.trim().isEmpty ? null : d.ownerEmail.trim(),
      'Copyright': d.copyright.label,
      'Description': d.description.trim(),
      'Category': _categoryName(d.categoryId),
      'Language': d.language,
      'Country': d.country.isEmpty ? null : d.country,
      'CoverImageUrl': coverUrl,
      'BannerImageUrl': bannerUrl,
      'IsPublic': d.visibility == PodcastVisibility.public,
      'IsVerified': false,
      'FollowersCount': 0,
      'EpisodeCount': 0,
      'TotalPlays': 0,
      'Status': status,
      'ScheduledFor': scheduledFor?.toIso8601String(),
      'PublishedAt': status == 'published' ? now.toIso8601String() : null,
      'IsExplicit': d.isExplicit,
      'Tags': d.tags,
      'Keywords': d.tags,
      'CreatedAt': now.toIso8601String(),
      'UpdatedAt': now.toIso8601String(),
    };
  }

  /// Inserts a podcast row and returns its app-facing PublicId.
  Future<String> _insert(Map<String, dynamic> row) async {
    final inserted = await _client
        .from('podcasts')
        .insert(row)
        .select('"PublicId"')
        .single();
    return '${(inserted['PublicId'] as num).toInt()}';
  }

  /// Updates an existing podcast row and returns its app-facing PublicId.
  Future<String> _update(String draftId, Map<String, dynamic> row) async {
    row.remove('CreatedAt');
    row['UpdatedAt'] = DateTime.now().toUtc().toIso8601String();
    final updated = await _client
        .from('podcasts')
        .update(row)
        .eq('PublicId', int.tryParse(draftId) ?? -1)
        .select('"PublicId"')
        .single();
    return '${(updated['PublicId'] as num).toInt()}';
  }

  @override
  Future<String> uploadCoverBytes(Uint8List bytes, String ext) =>
      _uploadImageBytes(bytes, ext, 'covers',
          status: UploadStatus.uploadingCover);

  @override
  Future<String> uploadBannerBytes(Uint8List bytes, String ext) =>
      _uploadImageBytes(bytes, ext, 'banners',
          status: UploadStatus.uploadingBanner);

  @override
  Future<String> saveDraft(PodcastUploadDraft draft) async {
    _progressController.add(const UploadProgress(
      status: UploadStatus.savingDraft,
      progress: 0.5,
      message: 'Saving draft...',
    ));
    final id = await _insert(_toRow(
      draft,
      status: 'draft',
    ));
    _progressController.add(const UploadProgress(
      status: UploadStatus.savingDraft,
      progress: 1.0,
      message: 'Draft saved!',
    ));
    return id;
  }

  @override
  Future<PublishResult> publish(PodcastUploadDraft draft) async {
    final (:status, :scheduledFor) = _statusFor(draft);

    String? coverUrl;
    if (draft.coverImageBytes != null) {
      final ext = draft.coverImagePath?.split('.').lastOrNull ?? 'jpg';
      coverUrl = await uploadCoverBytes(draft.coverImageBytes!, ext);
    }
    String? bannerUrl;
    if (draft.bannerImageBytes != null) {
      final ext = draft.bannerImagePath?.split('.').lastOrNull ?? 'jpg';
      bannerUrl = await uploadBannerBytes(draft.bannerImageBytes!, ext);
    }

    _progressController.add(const UploadProgress(
      status: UploadStatus.publishing,
      progress: 0.6,
      message: 'Publishing podcast...',
    ));

    final id = await _insert(_toRow(
      draft,
      coverUrl: coverUrl,
      bannerUrl: bannerUrl,
      status: status,
      scheduledFor: scheduledFor,
    ));

    _progressController.add(UploadProgress(
      status: UploadStatus.success,
      progress: 1.0,
      message: status == 'scheduled'
          ? 'Podcast scheduled!'
          : 'Podcast published successfully!',
    ));
    return PublishResult(
      podcastId: id,
      title: draft.title,
      publishedAt: DateTime.now(),
    );
  }

  @override
  Future<PublishResult> updatePodcast(PodcastUploadDraft draft) async {
    if (draft.id == null) {
      throw StateError('updatePodcast requires a draft id.');
    }
    final (:status, :scheduledFor) = _statusFor(draft);

    String? coverUrl;
    if (draft.coverImageBytes != null) {
      final ext = draft.coverImagePath?.split('.').lastOrNull ?? 'jpg';
      coverUrl = await uploadCoverBytes(draft.coverImageBytes!, ext);
    }
    String? bannerUrl;
    if (draft.bannerImageBytes != null) {
      final ext = draft.bannerImagePath?.split('.').lastOrNull ?? 'jpg';
      bannerUrl = await uploadBannerBytes(draft.bannerImageBytes!, ext);
    }

    _progressController.add(const UploadProgress(
      status: UploadStatus.publishing,
      progress: 0.6,
      message: 'Updating podcast...',
    ));

    final id = await _update(
      draft.id!,
      _toRow(
        draft,
        coverUrl: coverUrl,
        bannerUrl: bannerUrl,
        status: status,
        scheduledFor: scheduledFor,
      ),
    );

    _progressController.add(const UploadProgress(
      status: UploadStatus.success,
      progress: 1.0,
      message: 'Podcast updated successfully!',
    ));
    return PublishResult(
      podcastId: id,
      title: draft.title,
      publishedAt: DateTime.now(),
    );
  }

  @override
  Future<void> deletePodcast(String podcastId) async {
    // Cascade delete removes episodes + engagement rows.
    await _client
        .from('podcasts')
        .delete()
        .eq('PublicId', int.tryParse(podcastId) ?? -1);
  }

  @override
  List<PodcastCategory> getCategories() => mockCategories;

  @override
  List<String> getLanguages() => mockLanguages;

  @override
  List<String> getCountries() => mockCountries;

  @override
  List<String> getTrendingTags() => mockTrendingTags;
}

// ═══════════════════════════════════════════════════════════════════
// Riverpod providers
// ═══════════════════════════════════════════════════════════════════

final podcastUploadRepositoryProvider = Provider<PodcastUploadRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePodcastUploadRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockPodcastUploadRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
