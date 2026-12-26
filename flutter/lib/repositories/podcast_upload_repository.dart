library;

/// Repository interface for the Upload Podcast flow.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../features/creator/podcast_upload_data.dart';
import '../features/creator/live_recording_storage.dart';

// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â
// Abstract repository
// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â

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

// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â
// Mock implementation
// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â

// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â
// Supabase implementation
// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â

/// Supabase-backed implementation.
///
/// Uploads cover / banner artwork to public Storage buckets (`covers`,
/// `banners`) and persists podcasts in the `podcasts` table with draft /
/// published / scheduled status. Returns app-facing `PublicId` values (as
/// strings) from `saveDraft` / `publish` / `updatePodcast`, and accepts
/// them in `deletePodcast` Ã¢â‚¬â€ matching the `Podcast` int ids used by the UI.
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
  /// `podcasts` table (e.g. `tech` Ã¢â€ â€™ `Technology`).
  String _categoryName(String? categoryId) {
    if (categoryId == null) return 'Other';
    for (final c in getCategories()) {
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
    final normalizedExt = ext.toLowerCase().replaceFirst('.', '');
    if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(normalizedExt)) {
      throw ArgumentError.value(ext, 'ext', 'Unsupported image format.');
    }
    if (bytes.isEmpty || bytes.lengthInBytes > 10 * 1024 * 1024) {
      throw ArgumentError.value(
        bytes.lengthInBytes,
        'bytes',
        'Image must be between 1 byte and 10 MB.',
      );
    }
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$normalizedExt';

    _progressController.add(
      UploadProgress(
        status: status,
        progress: 0.0,
        message: 'Uploading image...',
      ),
    );

    await _client.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: switch (normalizedExt) {
              'png' => 'image/png',
              'webp' => 'image/webp',
              _ => 'image/jpeg',
            },
          ),
        );

    _progressController.add(
      UploadProgress(status: status, progress: 1.0, message: 'Image uploaded!'),
    );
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
      'IsPublic': status == 'published' && d.visibility == PodcastVisibility.public,
      'IsVerified': false,
      'FollowersCount': 0,
      'EpisodeCount': 0,
      'TotalPlays': 0,
      'Status': status,
      'ScheduledFor': scheduledFor?.toIso8601String(),
      'PublishedAt': status == 'published' ? now.toIso8601String() : null,
      'allow_comments': d.allowComments,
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
    final existing = await _client
        .from('podcasts')
        .select('"PublicId","Status","PublishedAt"')
        .eq('PublicId', int.tryParse(draftId) ?? -1)
        .eq('CreatorId', _userId)
        .maybeSingle();
    if (existing == null) {
      throw StateError(
        'Podcast not found or not owned by the signed-in creator.',
      );
    }

    // Engagement counters and verification are server-owned state. Never
    // reset them when a creator edits descriptive podcast fields.
    for (final key in [
      'CreatedAt',
      'FollowersCount',
      'EpisodeCount',
      'TotalPlays',
      'IsVerified',
    ]) {
      row.remove(key);
    }
    // A missing replacement image means "keep the current image", not clear it.
    if (row['CoverImageUrl'] == null) row.remove('CoverImageUrl');
    if (row['BannerImageUrl'] == null) row.remove('BannerImageUrl');

    // Keep the original publication timestamp when editing an already
    // published podcast. Set it only on the first transition to published.
    if (existing['PublishedAt'] != null) {
      // Once published, retain the original timestamp across edits and
      // transitions back to draft or scheduled visibility.
      row['PublishedAt'] = existing['PublishedAt'];
    }

    row['UpdatedAt'] = DateTime.now().toUtc().toIso8601String();
    final updated = await _client
        .from('podcasts')
        .update(row)
        .eq('PublicId', int.tryParse(draftId) ?? -1)
        .eq('CreatorId', _userId)
        .select('"PublicId"')
        .single();
    return '${(updated['PublicId'] as num).toInt()}';
  }

  @override
  Future<String> uploadCoverBytes(Uint8List bytes, String ext) =>
      _uploadImageBytes(
        bytes,
        ext,
        'covers',
        status: UploadStatus.uploadingCover,
      );

  @override
  Future<String> uploadBannerBytes(Uint8List bytes, String ext) =>
      _uploadImageBytes(
        bytes,
        ext,
        'banners',
        status: UploadStatus.uploadingBanner,
      );

  Future<void> _assertOwnedPodcast(String draftId) async {
    final publicId = int.tryParse(draftId);
    if (publicId == null || publicId <= 0) {
      throw StateError('Invalid podcast ID.');
    }
    final owned = await _client
        .from('podcasts')
        .select('"PublicId"')
        .eq('PublicId', publicId)
        .eq('CreatorId', _userId)
        .maybeSingle();
    if (owned == null) {
      throw StateError(
        'Podcast not found or not owned by the signed-in creator.',
      );
    }
  }

  @override
  Future<String> saveDraft(PodcastUploadDraft draft) async {
    if (draft.id != null) await _assertOwnedPodcast(draft.id!);
    _progressController.add(
      const UploadProgress(
        status: UploadStatus.savingDraft,
        progress: 0.5,
        message: 'Saving draft...',
      ),
    );
    final existing = draft.id == null
        ? null
        : await _client
              .from('podcasts')
              .select('"CoverImageUrl","BannerImageUrl"')
              .eq('PublicId', int.tryParse(draft.id!) ?? -1)
              .eq('CreatorId', _userId)
              .maybeSingle();
    String? coverUrl = existing?['CoverImageUrl'] as String?;
    if (draft.coverImageBytes != null) {
      final ext = draft.coverImagePath?.split('.').lastOrNull ?? 'jpg';
      coverUrl = await uploadCoverBytes(draft.coverImageBytes!, ext);
    }
    String? bannerUrl = existing?['BannerImageUrl'] as String?;
    if (draft.bannerImageBytes != null) {
      final ext = draft.bannerImagePath?.split('.').lastOrNull ?? 'jpg';
      bannerUrl = await uploadBannerBytes(draft.bannerImageBytes!, ext);
    }
    final row = _toRow(
      draft,
      coverUrl: coverUrl,
      bannerUrl: bannerUrl,
      status: 'draft',
    );
    final id = draft.id == null
        ? await _insert(row)
        : await _update(draft.id!, row);
    _progressController.add(
      const UploadProgress(
        status: UploadStatus.idle,
        progress: 1.0,
        message: 'Draft saved!',
      ),
    );
    return id;
  }

  @override
  Future<PublishResult> publish(PodcastUploadDraft draft) async {
    if (draft.id != null) await _assertOwnedPodcast(draft.id!);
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

    _progressController.add(
      const UploadProgress(
        status: UploadStatus.publishing,
        progress: 0.6,
        message: 'Publishing podcast...',
      ),
    );

    final row = _toRow(
      draft,
      coverUrl: coverUrl,
      bannerUrl: bannerUrl,
      status: status,
      scheduledFor: scheduledFor,
    );
    // Publishing an existing draft must update that same podcast rather
    // than create a duplicate show and leave the draft behind.
    final id = draft.id == null
        ? await _insert(row)
        : await _update(draft.id!, row);

    _progressController.add(
      UploadProgress(
        status: UploadStatus.success,
        progress: 1.0,
        message: status == 'scheduled'
            ? 'Podcast scheduled!'
            : 'Podcast published successfully!',
      ),
    );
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
    await _assertOwnedPodcast(draft.id!);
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

    _progressController.add(
      const UploadProgress(
        status: UploadStatus.publishing,
        progress: 0.6,
        message: 'Updating podcast...',
      ),
    );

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

    _progressController.add(
      const UploadProgress(
        status: UploadStatus.success,
        progress: 1.0,
        message: 'Podcast updated successfully!',
      ),
    );
    return PublishResult(
      podcastId: id,
      title: draft.title,
      publishedAt: DateTime.now(),
    );
  }

  @override
  Future<void> deletePodcast(String podcastId) async {
    final podcast = await _client
        .from('podcasts')
        .select('"Id","CoverImageUrl","BannerImageUrl"')
        .eq('PublicId', int.tryParse(podcastId) ?? -1)
        .eq('CreatorId', _userId)
        .maybeSingle();
    if (podcast == null) {
      throw StateError(
        'Podcast not found or not owned by the signed-in creator.',
      );
    }

    final episodeRows = await _client
        .from('episodes')
        .select('"AudioUrl","ThumbnailUrl"')
        .eq('PodcastId', podcast['Id']);

    // Delete the database record first. If storage cleanup fails, the content
    // is no longer addressable through EcoCast and can be retried by an admin.
    await _client
        .from('podcasts')
        .delete()
        .eq('PublicId', int.tryParse(podcastId) ?? -1)
        .eq('CreatorId', _userId)
        .select('"PublicId"').single();

    final removals = <String, Set<String>>{
      'covers': <String>{},
      'banners': <String>{},
      'audio': <String>{},
      'recording-drafts': <String>{},
      'thumbnails': <String>{},
    };
    void collect(String bucket, dynamic rawUrl) {
      if (rawUrl is! String || rawUrl.isEmpty) return;
      final uri = Uri.tryParse(rawUrl);
      if (uri == null) return;
      final marker = '/storage/v1/object/public/$bucket/';
      final signedMarker = '/storage/v1/object/sign/$bucket/';
      final path = uri.path.contains(marker)
          ? uri.path.split(marker).last
          : uri.path.contains(signedMarker)
          ? uri.path.split(signedMarker).last
          : null;
      if (path != null && path.isNotEmpty) {
        final key = Uri.decodeComponent(path.split('?').first);
        if (key.startsWith('$_userId/') && !key.split('/').contains('..')) {
          removals[bucket]!.add(key);
        }
      }
    }

    collect('covers', podcast['CoverImageUrl']);
    collect('banners', podcast['BannerImageUrl']);
    for (final episode in episodeRows) {
      final audio = episode['AudioUrl'] as String? ?? '';
      if (audio.startsWith(privateRecordingPrefix)) {
        final path = privateRecordingPath(audio, _userId);
        if (path != null) removals['recording-drafts']!.add(path);
      } else {
        collect('audio', audio);
      }
      collect('thumbnails', episode['ThumbnailUrl']);
    }

    // Storage errors must not turn a successful database deletion into a
    // misleading failure. Report them so orphan cleanup can be retried.
    final cleanupErrors = <String>[];
    for (final entry in removals.entries) {
      if (entry.value.isEmpty) continue;
      try {
        await _client.storage.from(entry.key).remove(entry.value.toList());
      } catch (error) {
        cleanupErrors.add('${entry.key}: $error');
      }
    }
    if (cleanupErrors.isNotEmpty) {
      throw StateError(
        'Podcast deleted, but some media files could not be removed: ${cleanupErrors.join('; ')}',
      );
    }
  }

  @override
  List<PodcastCategory> getCategories() => const [
    PodcastCategory(
      id: 'tech',
      name: 'Technology',
      icon: Icons.laptop_mac_rounded,
      color: 0xFF6366F1,
    ),
    PodcastCategory(
      id: 'health',
      name: 'Health',
      icon: Icons.favorite_rounded,
      color: 0xFF10B981,
    ),
    PodcastCategory(
      id: 'business',
      name: 'Business',
      icon: Icons.trending_up_rounded,
      color: 0xFFF59E0B,
    ),
    PodcastCategory(
      id: 'comedy',
      name: 'Comedy',
      icon: Icons.sentiment_very_satisfied_rounded,
      color: 0xFFEF4444,
    ),
    PodcastCategory(
      id: 'science',
      name: 'Science',
      icon: Icons.science_rounded,
      color: 0xFF8B5CF6,
    ),
    PodcastCategory(
      id: 'finance',
      name: 'Finance',
      icon: Icons.attach_money_rounded,
      color: 0xFF10B981,
    ),
    PodcastCategory(
      id: 'education',
      name: 'Education',
      icon: Icons.school_rounded,
      color: 0xFF3B82F6,
    ),
    PodcastCategory(
      id: 'music',
      name: 'Music',
      icon: Icons.music_note_rounded,
      color: 0xFFEC4899,
    ),
    PodcastCategory(
      id: 'news',
      name: 'News',
      icon: Icons.article_rounded,
      color: 0xFF64748B,
    ),
    PodcastCategory(
      id: 'sports',
      name: 'Sports',
      icon: Icons.sports_rounded,
      color: 0xFFF97316,
    ),
  ];

  @override
  List<String> getLanguages() => const [
    'English',
    'Spanish',
    'French',
    'German',
    'Portuguese',
    'Italian',
    'Russian',
    'Hindi',
    'Mandarin',
    'Japanese',
    'Korean',
    'Arabic',
    'Dutch',
    'Swahili',
    'Yoruba',
  ];

  @override
  List<String> getCountries() => const [
    'United States',
    'United Kingdom',
    'Canada',
    'Nigeria',
    'Ghana',
    'Kenya',
    'South Africa',
    'India',
    'Germany',
    'France',
    'Spain',
    'Brazil',
    'Mexico',
    'Japan',
    'South Korea',
    'Australia',
  ];

  @override
  List<String> getTrendingTags() => const [
    'interview',
    'storytelling',
    'deep-dive',
    'tutorial',
    'behind-the-scenes',
    'qa',
    'solo',
    'guest',
    'recap',
    'bonus',
    'highlight',
    'discussion',
    'debate',
    'review',
    'news',
  ];
}

// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â
// Riverpod providers
// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â

final podcastUploadRepositoryProvider = Provider<PodcastUploadRepository>((
  ref,
) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePodcastUploadRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError(
      'Supabase is not configured. Build with production credentials.',
    );
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
