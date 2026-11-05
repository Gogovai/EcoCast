library;

/// Repository interface for the Episode Upload flow.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../features/creator/episode_upload_data.dart';

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Abstract repository
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

abstract class EpisodeUploadRepository {
  /// Upload audio bytes and return a remote URL.
  Future<String> uploadAudioBytes(Uint8List bytes, String ext);

  /// Upload thumbnail bytes and return a remote URL.
  Future<String> uploadThumbnailBytes(Uint8List bytes, String ext);

  /// Save a draft and return its ID.
  Future<String> saveDraft(EpisodeDraft draft);

  /// Publish an episode. Returns a result.
  Future<EpisodePublishResult> publish(EpisodeDraft draft);

  /// Delete an episode owned by the signed-in creator, including its media.
  Future<void> deleteEpisode(String episodeId);

  /// Stream of upload progress events.
  Stream<EpisodeUploadProgress> get uploadProgress;

  /// Get trending tag suggestions.
  List<String> getTrendingTags();

  /// The creator's podcasts (where the episode will be published).
  Future<List<PodcastChoice>> getMyPodcasts();

  /// Parse audio file duration from the file's metadata.
  Future<Duration> parseAudioDuration(String filePath);
}

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Mock implementation
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Supabase implementation
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

/// Supabase-backed implementation.
///
/// Uploads audio to the **private** `audio` bucket (creator-owned folder,
/// returned as a signed URL) and thumbnails to the public `thumbnails`
/// bucket, then persists episodes in the `episodes` table with draft /
/// published / scheduled status. Episodes carry waveform / transcript /
/// chapter metadata written alongside.
class SupabaseEpisodeUploadRepository implements EpisodeUploadRepository {
  SupabaseEpisodeUploadRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final _progressController = StreamController<EpisodeUploadProgress>.broadcast();

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('EpisodeUploadRepository requires a signed-in user.');
    }
    return user.id;
  }

  @override
  Stream<EpisodeUploadProgress> get uploadProgress => _progressController.stream;

  /// Maps the draft visibility onto the DB status + scheduling columns.
  /// Lowercase statuses (`published` / `draft` / `scheduled`) match the
  /// `podcasts` table CHECK constraint and the Studio dashboard's draft /
  /// scheduled filters (which query lowercase).
  ({String status, DateTime? scheduledFor}) _statusFor(EpisodeDraft d) {
    switch (d.visibility) {
      case EpisodeVisibility.scheduled:
        return (status: 'scheduled', scheduledFor: d.scheduledDate);
      case EpisodeVisibility.private:
        return (status: 'draft', scheduledFor: null);
      case EpisodeVisibility.public:
        return (status: 'published', scheduledFor: null);
    }
  }

  /// Resolves a selected podcast to its DB uuid. A null reference denotes an
  /// independent episode and is deliberately not replaced with another show.
  Future<String?> _resolvePodcastUuid(String? podcastId) async {
    if (podcastId != null && podcastId.trim().isNotEmpty) {
      // PublicId is numeric, while Id is a UUID. Never send a numeric
      // PublicId to the UUID column: Postgres rejects it before fallback.
      final normalizedId = podcastId.trim();
      final isUuid = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}
      if (publicId != null) {
        final byPublic = await _client
            .from('podcasts')
            .select('"Id"')
            .eq('PublicId', publicId)
            .eq('CreatorId', _userId)
            .maybeSingle();
        if (byPublic != null) return byPublic['Id'] as String;
      }
      throw StateError('The selected podcast could not be found.');
    }
    return null;
  }

  /// Uploads bytes to a storage bucket under the creator's folder and
  /// returns a usable URL (signed for the private `audio` bucket, public for
  /// `thumbnails`).
  Future<String> _uploadBytes(
    Uint8List bytes,
    String ext,
    String bucket, {
    required String contentType,
    required EpisodeUploadStatus status,
    String message = 'Uploading...',
  }) async {
    if (bytes.isEmpty) {
      throw StateError('The selected file is empty.');
    }
    final uid = _userId;
    final normalizedExt = ext.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    final allowedExtensions = bucket == 'audio'
        ? const {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'webm'}
        : const {'jpg', 'jpeg', 'png', 'webp'};
    if (!allowedExtensions.contains(normalizedExt)) {
      throw StateError('Unsupported ${bucket == 'audio' ? 'audio' : 'image'} file type.');
    }
    // Microsecond precision avoids collisions when two uploads are started
    // within the same millisecond for the same creator.
    final path = '$uid/${DateTime.now().microsecondsSinceEpoch}.$normalizedExt';

    _progressController.add(EpisodeUploadProgress(
      status: status,
      progress: 0.0,
      message: message,
    ));

    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType),
        );

    _progressController.add(EpisodeUploadProgress(
      status: status,
      progress: 1.0,
      message: 'Uploaded!',
    ));

    // The audio bucket is public (podcast media is publicly streamable and
    // RSS directories must fetch enclosures without auth), so
    // published episodes store a permanent public URL.
    return _client.storage.from(bucket).getPublicUrl(path);
  }

  Future<bool> _removeReplacedMedia(String? oldUrl, String? newUrl, String bucket) async {
    if (oldUrl == null || oldUrl.isEmpty || oldUrl == newUrl) return true;
    final uri = Uri.tryParse(oldUrl);
    if (uri == null) return false;
    final marker = '/storage/v1/object/public/$bucket/';
    final signedMarker = '/storage/v1/object/sign/$bucket/';
    final path = uri.path.contains(marker)
        ? uri.path.split(marker).last
        : uri.path.contains(signedMarker)
            ? uri.path.split(signedMarker).last
            : null;
    if (path == null || path.isEmpty) return false;
    try {
      await _client.storage.from(bucket).remove([Uri.decodeComponent(path)]);
      return true;
    } catch (_) {
      // Callers decide whether cleanup failure is fatal or best-effort.
      return false;
    }
  }

  Map<String, dynamic> _toRow(
    EpisodeDraft d, {
    required String? podcastUuid,
    String? audioUrl,
    String? thumbnailUrl,
    required String status,
    DateTime? scheduledFor,
  }) {
    final now = DateTime.now().toUtc();
    return {
      'PodcastId': podcastUuid,
      'CreatorId': _userId,
      'Title': d.title.trim(),
      'Description': d.description.trim(),
      // Sane defaults so drafts publish without NOT NULL failures; real
      // values come from the form when provided.
      'EpisodeNumber': d.episodeNumber ?? 1,
      'SeasonNumber': d.season ?? 1,
      'Duration': d.duration == null
          ? null
          : 'PT${d.duration!.inHours}H${d.duration!.inMinutes.remainder(60)}M${d.duration!.inSeconds.remainder(60)}S',
      'AudioUrl': audioUrl,
      // Stable RSS guid (enclosure URL when present).
      'Guid': audioUrl,
      'IsExplicit': false,
      'ThumbnailUrl': thumbnailUrl,
      'Transcript': d.transcript.trim().isEmpty ? null : d.transcript.trim(),
      'Chapters': d.chapters.isEmpty
          ? null
          : d.chapters
              .map(
                (c) => {
                  'title': c.title,
                  'start_seconds': c.startTime.inSeconds,
                  'end_seconds': c.endTime?.inSeconds,
                },
              )
              .toList(),
      'Tags': d.tags,
      'Status': status,
      'ScheduledFor': scheduledFor?.toIso8601String(),
      'PublishedAt': status == 'published' ? now.toIso8601String() : null,
      'IsPublished': status == 'published',
      // Subscriber-only episode (RLS hides it from non-subscribers; the
      // public RSS feed excludes it too).
      'IsPremium': d.isPremium,
      'PlayCount': 0,
      'CreatedAt': now.toIso8601String(),
      'UpdatedAt': now.toIso8601String(),
    };
  }

  @override
  Future<String> uploadAudioBytes(Uint8List bytes, String ext) => _uploadBytes(
        bytes,
        ext,
        'audio',
      contentType: _audioContentType(ext),
        status: EpisodeUploadStatus.uploadingAudio,
        message: 'Uploading audio...',
      );

  @override
  Future<String> uploadThumbnailBytes(Uint8List bytes, String ext) => _uploadBytes(
        bytes,
        ext,
        'thumbnails',
      contentType: _imageContentType(ext),
        status: EpisodeUploadStatus.uploadingThumbnail,
        message: 'Uploading thumbnail...',
      );

  @override
  Future<String> saveDraft(EpisodeDraft draft) async {
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.savingDraft,
      progress: 0.5,
      message: 'Saving draft...',
    ));
    final podcastUuid = await _resolvePodcastUuid(draft.podcastId);
    final existing = draft.id == null
        ? null
        : await _client
            .from('episodes')
            .select('"AudioUrl","ThumbnailUrl"')
            .eq('PublicId', int.tryParse(draft.id!) ?? -1)
            .eq('CreatorId', _userId)
            .maybeSingle();
    String? audioUrl = existing?['AudioUrl'] as String?;
    if (draft.audioFileBytes != null && draft.audioFileBytes!.isNotEmpty) {
      final ext = draft.audioFilePath?.split('.').lastOrNull ?? 'mp3';
      audioUrl = await uploadAudioBytes(draft.audioFileBytes!, ext);
    }
    String? thumbnailUrl = existing?['ThumbnailUrl'] as String?;
    if (draft.thumbnailBytes != null && draft.thumbnailBytes!.isNotEmpty) {
      final ext = draft.thumbnailPath?.split('.').lastOrNull ?? 'jpg';
      thumbnailUrl = await uploadThumbnailBytes(draft.thumbnailBytes!, ext);
    }
    final row = _toRow(
      draft,
      podcastUuid: podcastUuid,
      audioUrl: audioUrl,
      thumbnailUrl: thumbnailUrl,
      status: 'draft',
    );
    final int publicId;
    if (draft.id != null && int.tryParse(draft.id!) != null) {
      row.remove('CreatedAt');
      row.remove('PlayCount');
      row['UpdatedAt'] = DateTime.now().toUtc().toIso8601String();
      final updated = await _client
          .from('episodes')
          .update(row)
          .eq('PublicId', int.parse(draft.id!))
          .eq('CreatorId', _userId)
          .select('"PublicId"')
          .single();
      publicId = (updated['PublicId'] as num).toInt();
      await _removeReplacedMedia(existing?['AudioUrl'] as String?, audioUrl, 'audio');
      await _removeReplacedMedia(existing?['ThumbnailUrl'] as String?, thumbnailUrl, 'thumbnails');
    } else {
      final inserted = await _client
          .from('episodes')
          .insert(row)
          .select('"PublicId"')
          .single();
      publicId = (inserted['PublicId'] as num).toInt();
    }
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.savingDraft,
      progress: 1.0,
      message: 'Draft saved!',
    ));
    return '$publicId';
  }

  @override
  Future<EpisodePublishResult> publish(EpisodeDraft draft) async {
    final (:status, :scheduledFor) = _statusFor(draft);
    final podcastUuid = await _resolvePodcastUuid(draft.podcastId);

    String? audioUrl;
    String? thumbnailUrl;
    Map<String, dynamic>? existingEpisode;
    if (draft.id != null && int.tryParse(draft.id!) != null) {
      existingEpisode = await _client
          .from('episodes')
          .select('AudioUrl,ThumbnailUrl')
          .eq('PublicId', int.parse(draft.id!))
          .eq('CreatorId', _userId)
          .maybeSingle();
      if (existingEpisode == null) {
        throw StateError('Episode not found or not owned by the signed-in creator.');
      }
      audioUrl = existingEpisode['AudioUrl'] as String?;
      thumbnailUrl = existingEpisode['ThumbnailUrl'] as String?;
    }
    if (draft.audioFileBytes != null && draft.audioFileBytes!.isNotEmpty) {
      final audioExt = draft.audioFilePath?.split('.').lastOrNull ?? 'mp3';
      audioUrl = await uploadAudioBytes(draft.audioFileBytes!, audioExt);
    }
    if (draft.thumbnailBytes != null && draft.thumbnailBytes!.isNotEmpty) {
      final thumbExt = draft.thumbnailPath?.split('.').lastOrNull ?? 'jpg';
      thumbnailUrl = await uploadThumbnailBytes(draft.thumbnailBytes!, thumbExt);
    }
    if ((status == 'published' || status == 'scheduled') &&
        (audioUrl == null || audioUrl.isEmpty)) {
      throw StateError('An audio file is required before publishing.');
    }

    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.publishing,
      progress: 0.6,
      message: 'Publishing episode...',
    ));

    final row = _toRow(
      draft,
      podcastUuid: podcastUuid,
      audioUrl: audioUrl,
      thumbnailUrl: thumbnailUrl,
      status: status,
      scheduledFor: scheduledFor,
    );

    final int publicId;
    if (draft.id != null && int.tryParse(draft.id!) != null) {
      final existing = existingEpisode;
      // Preserve counters and creation date when updating an existing row.
      row.remove('CreatedAt');
      row.remove('PlayCount');
      row['UpdatedAt'] = DateTime.now().toUtc().toIso8601String();
      final updated = await _client
          .from('episodes')
          .update(row)
          .eq('PublicId', int.parse(draft.id!))
          .eq('CreatorId', _userId)
          .select('"PublicId"')
          .single();
      publicId = (updated['PublicId'] as num).toInt();
      await _removeReplacedMedia(existing?['AudioUrl'] as String?, audioUrl, 'audio');
      await _removeReplacedMedia(existing?['ThumbnailUrl'] as String?, thumbnailUrl, 'thumbnails');
    } else {
      final inserted = await _client
          .from('episodes')
          .insert(row)
          .select('"PublicId"')
          .single();
      publicId = (inserted['PublicId'] as num).toInt();
    }

    _progressController.add(EpisodeUploadProgress(
      status: EpisodeUploadStatus.success,
      progress: 1.0,
      message: status == 'scheduled'
          ? 'Episode scheduled!'
          : 'Episode published successfully!',
    ));
    return EpisodePublishResult(
      episodeId: '$publicId',
      title: draft.title,
      publishedAt: DateTime.now(),
    );
  }

  @override
  Future<void> deleteEpisode(String episodeId) async {
    final publicId = int.tryParse(episodeId);
    if (publicId == null) throw ArgumentError.value(episodeId, 'episodeId');
    final existing = await _client
        .from('episodes')
        .select('Id,AudioUrl,ThumbnailUrl')
        .eq('PublicId', publicId)
        .eq('CreatorId', _userId)
        .maybeSingle();
    if (existing == null) {
      throw StateError('Episode not found or not owned by the signed-in creator.');
    }

    await _client
        .from('episodes')
        .delete()
        .eq('PublicId', publicId)
        .eq('CreatorId', _userId)
        .select('PublicId')
        .single();

    final cleanupErrors = <String>[];
    for (final item in [
      (existing['AudioUrl'] as String?, 'audio'),
      (existing['ThumbnailUrl'] as String?, 'thumbnails'),
    ]) {
      final removed = await _removeReplacedMedia(item.$1, null, item.$2);
      if (!removed) cleanupErrors.add(item.$2);
    }
    if (cleanupErrors.isNotEmpty) {
      throw StateError('Episode deleted, but media cleanup failed: ${cleanupErrors.join('; ')}');
    }
  }

  String _audioContentType(String extension) {
    switch (extension.toLowerCase().replaceFirst('.', '')) {
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'wav':
        return 'audio/wav';
      case 'ogg':
        return 'audio/ogg';
      case 'webm':
        return 'audio/webm';
      case 'flac':
        return 'audio/flac';
      default:
        return 'audio/mpeg';
    }
  }

  String _imageContentType(String extension) {
    switch (extension.toLowerCase().replaceFirst('.', '')) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  @override
  List<String> getTrendingTags() => const [
    'interview', 'storytelling', 'deep-dive', 'tutorial',
    'behind-the-scenes', 'qa', 'solo', 'guest', 'recap',
    'bonus', 'highlight', 'discussion', 'debate', 'review', 'news',
  ];

  @override
  Future<List<PodcastChoice>> getMyPodcasts() async {
    final rows = await _client
        .from('podcasts')
        .select('"Id","PublicId","Title"')
        .eq('CreatorId', _userId)
        .order('"CreatedAt"', ascending: false)
        .limit(20);
    return rows.map((r) {
      return PodcastChoice(
        id: r['Id'] as String,
        publicId: (r['PublicId'] as num).toInt(),
        title: r['Title'] as String? ?? 'Untitled podcast',
      );
    }).toList();
  }

  @override
  Future<Duration> parseAudioDuration(String filePath) async {
    // Web has no local-file path; desktop/mobile reads the real metadata.
    if (kIsWeb) return Duration.zero;
    final file = File(filePath);
    if (!await file.exists()) return Duration.zero;
    final player = ja.AudioPlayer();
    try {
      // Read the real duration from the file's metadata (just_audio).
      await player.setFilePath(filePath);
      return player.duration ?? Duration.zero;
    } catch (_) {
      return Duration.zero;
    } finally {
      await player.dispose();
    }
  }
}

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Riverpod providers
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

final episodeUploadRepositoryProvider = Provider<EpisodeUploadRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseEpisodeUploadRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
,
      ).hasMatch(normalizedId);
      if (isUuid) {
        final byUuid = await _client
            .from('podcasts')
            .select('"Id"')
            .eq('Id', normalizedId)
            .eq('CreatorId', _userId)
            .maybeSingle();
        if (byUuid != null) return byUuid['Id'] as String;
      }
      final publicId = int.tryParse(normalizedId);
      if (publicId != null) {
        final byPublic = await _client
            .from('podcasts')
            .select('"Id"')
            .eq('PublicId', publicId)
            .eq('CreatorId', _userId)
            .maybeSingle();
        if (byPublic != null) return byPublic['Id'] as String;
      }
      throw StateError('The selected podcast could not be found.');
    }
    return null;
  }

  /// Uploads bytes to a storage bucket under the creator's folder and
  /// returns a usable URL (signed for the private `audio` bucket, public for
  /// `thumbnails`).
  Future<String> _uploadBytes(
    Uint8List bytes,
    String ext,
    String bucket, {
    required String contentType,
    required EpisodeUploadStatus status,
    String message = 'Uploading...',
  }) async {
    if (bytes.isEmpty) {
      throw StateError('The selected file is empty.');
    }
    final uid = _userId;
    final normalizedExt = ext.trim().toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    final allowedExtensions = bucket == 'audio'
        ? const {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'webm'}
        : const {'jpg', 'jpeg', 'png', 'webp'};
    if (!allowedExtensions.contains(normalizedExt)) {
      throw StateError('Unsupported ${bucket == 'audio' ? 'audio' : 'image'} file type.');
    }
    // Microsecond precision avoids collisions when two uploads are started
    // within the same millisecond for the same creator.
    final path = '$uid/${DateTime.now().microsecondsSinceEpoch}.$normalizedExt';

    _progressController.add(EpisodeUploadProgress(
      status: status,
      progress: 0.0,
      message: message,
    ));

    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType),
        );

    _progressController.add(EpisodeUploadProgress(
      status: status,
      progress: 1.0,
      message: 'Uploaded!',
    ));

    // The audio bucket is public (podcast media is publicly streamable and
    // RSS directories must fetch enclosures without auth), so
    // published episodes store a permanent public URL.
    return _client.storage.from(bucket).getPublicUrl(path);
  }

  Future<bool> _removeReplacedMedia(String? oldUrl, String? newUrl, String bucket) async {
    if (oldUrl == null || oldUrl.isEmpty || oldUrl == newUrl) return true;
    final uri = Uri.tryParse(oldUrl);
    if (uri == null) return false;
    final marker = '/storage/v1/object/public/$bucket/';
    final signedMarker = '/storage/v1/object/sign/$bucket/';
    final path = uri.path.contains(marker)
        ? uri.path.split(marker).last
        : uri.path.contains(signedMarker)
            ? uri.path.split(signedMarker).last
            : null;
    if (path == null || path.isEmpty) return false;
    try {
      await _client.storage.from(bucket).remove([Uri.decodeComponent(path)]);
      return true;
    } catch (_) {
      // Callers decide whether cleanup failure is fatal or best-effort.
      return false;
    }
  }

  Map<String, dynamic> _toRow(
    EpisodeDraft d, {
    required String? podcastUuid,
    String? audioUrl,
    String? thumbnailUrl,
    required String status,
    DateTime? scheduledFor,
  }) {
    final now = DateTime.now().toUtc();
    return {
      'PodcastId': podcastUuid,
      'CreatorId': _userId,
      'Title': d.title.trim(),
      'Description': d.description.trim(),
      // Sane defaults so drafts publish without NOT NULL failures; real
      // values come from the form when provided.
      'EpisodeNumber': d.episodeNumber ?? 1,
      'SeasonNumber': d.season ?? 1,
      'Duration': d.duration == null
          ? null
          : 'PT${d.duration!.inHours}H${d.duration!.inMinutes.remainder(60)}M${d.duration!.inSeconds.remainder(60)}S',
      'AudioUrl': audioUrl,
      // Stable RSS guid (enclosure URL when present).
      'Guid': audioUrl,
      'IsExplicit': false,
      'ThumbnailUrl': thumbnailUrl,
      'Transcript': d.transcript.trim().isEmpty ? null : d.transcript.trim(),
      'Chapters': d.chapters.isEmpty
          ? null
          : d.chapters
              .map(
                (c) => {
                  'title': c.title,
                  'start_seconds': c.startTime.inSeconds,
                  'end_seconds': c.endTime?.inSeconds,
                },
              )
              .toList(),
      'Tags': d.tags,
      'Status': status,
      'ScheduledFor': scheduledFor?.toIso8601String(),
      'PublishedAt': status == 'published' ? now.toIso8601String() : null,
      'IsPublished': status == 'published',
      // Subscriber-only episode (RLS hides it from non-subscribers; the
      // public RSS feed excludes it too).
      'IsPremium': d.isPremium,
      'PlayCount': 0,
      'CreatedAt': now.toIso8601String(),
      'UpdatedAt': now.toIso8601String(),
    };
  }

  @override
  Future<String> uploadAudioBytes(Uint8List bytes, String ext) => _uploadBytes(
        bytes,
        ext,
        'audio',
      contentType: _audioContentType(ext),
        status: EpisodeUploadStatus.uploadingAudio,
        message: 'Uploading audio...',
      );

  @override
  Future<String> uploadThumbnailBytes(Uint8List bytes, String ext) => _uploadBytes(
        bytes,
        ext,
        'thumbnails',
      contentType: _imageContentType(ext),
        status: EpisodeUploadStatus.uploadingThumbnail,
        message: 'Uploading thumbnail...',
      );

  @override
  Future<String> saveDraft(EpisodeDraft draft) async {
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.savingDraft,
      progress: 0.5,
      message: 'Saving draft...',
    ));
    final podcastUuid = await _resolvePodcastUuid(draft.podcastId);
    final existing = draft.id == null
        ? null
        : await _client
            .from('episodes')
            .select('"AudioUrl","ThumbnailUrl"')
            .eq('PublicId', int.tryParse(draft.id!) ?? -1)
            .eq('CreatorId', _userId)
            .maybeSingle();
    String? audioUrl = existing?['AudioUrl'] as String?;
    if (draft.audioFileBytes != null && draft.audioFileBytes!.isNotEmpty) {
      final ext = draft.audioFilePath?.split('.').lastOrNull ?? 'mp3';
      audioUrl = await uploadAudioBytes(draft.audioFileBytes!, ext);
    }
    String? thumbnailUrl = existing?['ThumbnailUrl'] as String?;
    if (draft.thumbnailBytes != null && draft.thumbnailBytes!.isNotEmpty) {
      final ext = draft.thumbnailPath?.split('.').lastOrNull ?? 'jpg';
      thumbnailUrl = await uploadThumbnailBytes(draft.thumbnailBytes!, ext);
    }
    final row = _toRow(
      draft,
      podcastUuid: podcastUuid,
      audioUrl: audioUrl,
      thumbnailUrl: thumbnailUrl,
      status: 'draft',
    );
    final int publicId;
    if (draft.id != null && int.tryParse(draft.id!) != null) {
      row.remove('CreatedAt');
      row.remove('PlayCount');
      row['UpdatedAt'] = DateTime.now().toUtc().toIso8601String();
      final updated = await _client
          .from('episodes')
          .update(row)
          .eq('PublicId', int.parse(draft.id!))
          .eq('CreatorId', _userId)
          .select('"PublicId"')
          .single();
      publicId = (updated['PublicId'] as num).toInt();
      await _removeReplacedMedia(existing?['AudioUrl'] as String?, audioUrl, 'audio');
      await _removeReplacedMedia(existing?['ThumbnailUrl'] as String?, thumbnailUrl, 'thumbnails');
    } else {
      final inserted = await _client
          .from('episodes')
          .insert(row)
          .select('"PublicId"')
          .single();
      publicId = (inserted['PublicId'] as num).toInt();
    }
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.savingDraft,
      progress: 1.0,
      message: 'Draft saved!',
    ));
    return '$publicId';
  }

  @override
  Future<EpisodePublishResult> publish(EpisodeDraft draft) async {
    final (:status, :scheduledFor) = _statusFor(draft);
    final podcastUuid = await _resolvePodcastUuid(draft.podcastId);

    String? audioUrl;
    String? thumbnailUrl;
    Map<String, dynamic>? existingEpisode;
    if (draft.id != null && int.tryParse(draft.id!) != null) {
      existingEpisode = await _client
          .from('episodes')
          .select('AudioUrl,ThumbnailUrl')
          .eq('PublicId', int.parse(draft.id!))
          .eq('CreatorId', _userId)
          .maybeSingle();
      if (existingEpisode == null) {
        throw StateError('Episode not found or not owned by the signed-in creator.');
      }
      audioUrl = existingEpisode['AudioUrl'] as String?;
      thumbnailUrl = existingEpisode['ThumbnailUrl'] as String?;
    }
    if (draft.audioFileBytes != null && draft.audioFileBytes!.isNotEmpty) {
      final audioExt = draft.audioFilePath?.split('.').lastOrNull ?? 'mp3';
      audioUrl = await uploadAudioBytes(draft.audioFileBytes!, audioExt);
    }
    if (draft.thumbnailBytes != null && draft.thumbnailBytes!.isNotEmpty) {
      final thumbExt = draft.thumbnailPath?.split('.').lastOrNull ?? 'jpg';
      thumbnailUrl = await uploadThumbnailBytes(draft.thumbnailBytes!, thumbExt);
    }
    if ((status == 'published' || status == 'scheduled') &&
        (audioUrl == null || audioUrl.isEmpty)) {
      throw StateError('An audio file is required before publishing.');
    }

    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.publishing,
      progress: 0.6,
      message: 'Publishing episode...',
    ));

    final row = _toRow(
      draft,
      podcastUuid: podcastUuid,
      audioUrl: audioUrl,
      thumbnailUrl: thumbnailUrl,
      status: status,
      scheduledFor: scheduledFor,
    );

    final int publicId;
    if (draft.id != null && int.tryParse(draft.id!) != null) {
      final existing = existingEpisode;
      // Preserve counters and creation date when updating an existing row.
      row.remove('CreatedAt');
      row.remove('PlayCount');
      row['UpdatedAt'] = DateTime.now().toUtc().toIso8601String();
      final updated = await _client
          .from('episodes')
          .update(row)
          .eq('PublicId', int.parse(draft.id!))
          .eq('CreatorId', _userId)
          .select('"PublicId"')
          .single();
      publicId = (updated['PublicId'] as num).toInt();
      await _removeReplacedMedia(existing?['AudioUrl'] as String?, audioUrl, 'audio');
      await _removeReplacedMedia(existing?['ThumbnailUrl'] as String?, thumbnailUrl, 'thumbnails');
    } else {
      final inserted = await _client
          .from('episodes')
          .insert(row)
          .select('"PublicId"')
          .single();
      publicId = (inserted['PublicId'] as num).toInt();
    }

    _progressController.add(EpisodeUploadProgress(
      status: EpisodeUploadStatus.success,
      progress: 1.0,
      message: status == 'scheduled'
          ? 'Episode scheduled!'
          : 'Episode published successfully!',
    ));
    return EpisodePublishResult(
      episodeId: '$publicId',
      title: draft.title,
      publishedAt: DateTime.now(),
    );
  }

  @override
  Future<void> deleteEpisode(String episodeId) async {
    final publicId = int.tryParse(episodeId);
    if (publicId == null) throw ArgumentError.value(episodeId, 'episodeId');
    final existing = await _client
        .from('episodes')
        .select('Id,AudioUrl,ThumbnailUrl')
        .eq('PublicId', publicId)
        .eq('CreatorId', _userId)
        .maybeSingle();
    if (existing == null) {
      throw StateError('Episode not found or not owned by the signed-in creator.');
    }

    await _client
        .from('episodes')
        .delete()
        .eq('PublicId', publicId)
        .eq('CreatorId', _userId)
        .select('PublicId')
        .single();

    final cleanupErrors = <String>[];
    for (final item in [
      (existing['AudioUrl'] as String?, 'audio'),
      (existing['ThumbnailUrl'] as String?, 'thumbnails'),
    ]) {
      final removed = await _removeReplacedMedia(item.$1, null, item.$2);
      if (!removed) cleanupErrors.add(item.$2);
    }
    if (cleanupErrors.isNotEmpty) {
      throw StateError('Episode deleted, but media cleanup failed: ${cleanupErrors.join('; ')}');
    }
  }

  String _audioContentType(String extension) {
    switch (extension.toLowerCase().replaceFirst('.', '')) {
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'wav':
        return 'audio/wav';
      case 'ogg':
        return 'audio/ogg';
      case 'webm':
        return 'audio/webm';
      case 'flac':
        return 'audio/flac';
      default:
        return 'audio/mpeg';
    }
  }

  String _imageContentType(String extension) {
    switch (extension.toLowerCase().replaceFirst('.', '')) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  @override
  List<String> getTrendingTags() => const [
    'interview', 'storytelling', 'deep-dive', 'tutorial',
    'behind-the-scenes', 'qa', 'solo', 'guest', 'recap',
    'bonus', 'highlight', 'discussion', 'debate', 'review', 'news',
  ];

  @override
  Future<List<PodcastChoice>> getMyPodcasts() async {
    final rows = await _client
        .from('podcasts')
        .select('"Id","PublicId","Title"')
        .eq('CreatorId', _userId)
        .order('"CreatedAt"', ascending: false)
        .limit(20);
    return rows.map((r) {
      return PodcastChoice(
        id: r['Id'] as String,
        publicId: (r['PublicId'] as num).toInt(),
        title: r['Title'] as String? ?? 'Untitled podcast',
      );
    }).toList();
  }

  @override
  Future<Duration> parseAudioDuration(String filePath) async {
    // Web has no local-file path; desktop/mobile reads the real metadata.
    if (kIsWeb) return Duration.zero;
    final file = File(filePath);
    if (!await file.exists()) return Duration.zero;
    final player = ja.AudioPlayer();
    try {
      // Read the real duration from the file's metadata (just_audio).
      await player.setFilePath(filePath);
      return player.duration ?? Duration.zero;
    } catch (_) {
      return Duration.zero;
    } finally {
      await player.dispose();
    }
  }
}

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Riverpod providers
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

final episodeUploadRepositoryProvider = Provider<EpisodeUploadRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseEpisodeUploadRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
