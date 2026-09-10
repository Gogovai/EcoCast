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

// ═══════════════════════════════════════════════════════════════════
// Abstract repository
// ═══════════════════════════════════════════════════════════════════

abstract class EpisodeUploadRepository {
  /// Upload audio bytes and return a remote URL.
  Future<String> uploadAudioBytes(Uint8List bytes, String ext);

  /// Upload thumbnail bytes and return a remote URL.
  Future<String> uploadThumbnailBytes(Uint8List bytes, String ext);

  /// Save a draft and return its ID.
  Future<String> saveDraft(EpisodeDraft draft);

  /// Publish an episode. Returns a result.
  Future<EpisodePublishResult> publish(EpisodeDraft draft);

  /// Stream of upload progress events.
  Stream<EpisodeUploadProgress> get uploadProgress;

  /// Get trending tag suggestions.
  List<String> getTrendingTags();

  /// The creator's podcasts (where the episode will be published).
  Future<List<PodcastChoice>> getMyPodcasts();

  /// Parse audio file duration from the file's metadata.
  Future<Duration> parseAudioDuration(String filePath);
}

// ═══════════════════════════════════════════════════════════════════
// Mock implementation
// ═══════════════════════════════════════════════════════════════════

class MockEpisodeUploadRepository implements EpisodeUploadRepository {
  final _progressController = StreamController<EpisodeUploadProgress>.broadcast();
  int _draftCounter = 0;

  @override
  Future<String> uploadAudioBytes(Uint8List bytes, String ext) async {
    final steps = simulateEpisodeUploadProgress();
    for (final step in steps.where((s) => s.status == EpisodeUploadStatus.uploadingAudio)) {
      _progressController.add(step);
      await Future.delayed(const Duration(milliseconds: 500));
    }
    return 'https://storage.ecocast.app/audio/ep_${DateTime.now().millisecondsSinceEpoch}.mp3';
  }

  @override
  Future<String> uploadThumbnailBytes(Uint8List bytes, String ext) async {
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.uploadingThumbnail,
      progress: 0.0,
      message: 'Uploading thumbnail...',
    ));
    await Future.delayed(const Duration(milliseconds: 800));
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.uploadingThumbnail,
      progress: 1.0,
      message: 'Thumbnail uploaded!',
    ));
    return 'https://storage.ecocast.app/thumbnails/ep_${DateTime.now().millisecondsSinceEpoch}.jpg';
  }

  @override
  Future<String> saveDraft(EpisodeDraft draft) async {
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.savingDraft,
      progress: 0.5,
      message: 'Saving draft...',
    ));
    await Future.delayed(const Duration(milliseconds: 600));
    _draftCounter++;
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.savingDraft,
      progress: 1.0,
      message: 'Draft saved!',
    ));
    return 'ep_draft_$_draftCounter';
  }

  @override
  Future<EpisodePublishResult> publish(EpisodeDraft draft) async {
    if (draft.audioFileBytes != null) {
      final ext = draft.audioFilePath?.split('.').lastOrNull ?? 'mp3';
      await uploadAudioBytes(draft.audioFileBytes!, ext);
    }
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.publishing,
      progress: 0.0,
      message: 'Publishing episode...',
    ));
    await Future.delayed(const Duration(milliseconds: 700));
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.publishing,
      progress: 0.6,
      message: 'Almost there...',
    ));
    await Future.delayed(const Duration(milliseconds: 500));
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.success,
      progress: 1.0,
      message: 'Episode published successfully!',
    ));
    return EpisodePublishResult(
      episodeId: 'ep_${DateTime.now().millisecondsSinceEpoch}',
      title: draft.title,
      publishedAt: DateTime.now(),
    );
  }

  @override
  Stream<EpisodeUploadProgress> get uploadProgress => _progressController.stream;

  @override
  List<String> getTrendingTags() => mockEpisodeTags;

  @override
  Future<List<PodcastChoice>> getMyPodcasts() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return const [
      PodcastChoice(id: 'pod-1', publicId: 1, title: 'The Future of AI'),
      PodcastChoice(id: 'pod-2', publicId: 2, title: 'Deep Tech Weekly'),
    ];
  }

  @override
  Future<Duration> parseAudioDuration(String filePath) async {
    await Future.delayed(const Duration(milliseconds: 300));
    // Mock: random duration between 10 and 60 minutes
    final minutes = 10 + (DateTime.now().millisecond % 50);
    return Duration(minutes: minutes);
  }

  void dispose() {
    _progressController.close();
  }
}

// ═══════════════════════════════════════════════════════════════════
// Supabase implementation
// ═══════════════════════════════════════════════════════════════════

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

  /// Resolves the draft's podcast reference to a DB podcast uuid. The UI
  /// never sets `draft.podcastId` (no UI changes), so we fall back to the
  /// signed-in creator's most recent podcast when absent.
  Future<String> _resolvePodcastUuid(String? podcastId) async {
    if (podcastId != null && podcastId.trim().isNotEmpty) {
      // Try uuid first, then app-facing PublicId.
      final byUuid = await _client
          .from('podcasts')
          .select('"Id"')
          .eq('"Id"', podcastId)
          .maybeSingle();
      if (byUuid != null) return byUuid['Id'] as String;
      final publicId = int.tryParse(podcastId.trim());
      if (publicId != null) {
        final byPublic = await _client
            .from('podcasts')
            .select('"Id"')
            .eq('PublicId', publicId)
            .maybeSingle();
        if (byPublic != null) return byPublic['Id'] as String;
      }
    }
    final first = await _client
        .from('podcasts')
        .select('"Id"')
        .eq('CreatorId', _userId)
        .order('CreatedAt', ascending: false)
        .limit(1)
        .maybeSingle();
    if (first == null) {
      throw StateError('Create a podcast before publishing episodes.');
    }
    return first['Id'] as String;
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
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';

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

    // The audio bucket is public (Podbean model: podcast media is publicly
    // streamable and RSS directories must fetch enclosures without auth), so
    // published episodes store a permanent public URL.
    return _client.storage.from(bucket).getPublicUrl(path);
  }

  Map<String, dynamic> _toRow(
    EpisodeDraft d, {
    required String podcastUuid,
    String? audioUrl,
    String? thumbnailUrl,
    required String status,
    DateTime? scheduledFor,
  }) {
    final now = DateTime.now().toUtc();
    return {
      'PodcastId': podcastUuid,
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
        contentType: 'image/jpeg',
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
    final inserted = await _client
        .from('episodes')
        .insert(_toRow(
          draft,
          podcastUuid: podcastUuid,
          status: 'draft',
        ))
        .select('"PublicId"')
        .single();
    _progressController.add(const EpisodeUploadProgress(
      status: EpisodeUploadStatus.savingDraft,
      progress: 1.0,
      message: 'Draft saved!',
    ));
    return '${(inserted['PublicId'] as num).toInt()}';
  }

  @override
  Future<EpisodePublishResult> publish(EpisodeDraft draft) async {
    final (:status, :scheduledFor) = _statusFor(draft);
    if ((status == 'published' || status == 'scheduled') &&
        (draft.audioFileBytes == null || draft.audioFileBytes!.isEmpty)) {
      throw StateError('An audio file is required before publishing.');
    }
    final podcastUuid = await _resolvePodcastUuid(draft.podcastId);

    String? audioUrl;
    if (draft.audioFileBytes != null) {
      final audioExt = draft.audioFilePath?.split('.').lastOrNull ?? 'mp3';
      audioUrl = await uploadAudioBytes(draft.audioFileBytes!, audioExt);
    }
    String? thumbnailUrl;
    if (draft.thumbnailBytes != null) {
      final thumbExt = draft.thumbnailPath?.split('.').lastOrNull ?? 'jpg';
      thumbnailUrl = await uploadThumbnailBytes(draft.thumbnailBytes!, thumbExt);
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
      // Preserve counters and creation date when updating an existing row.
      row.remove('CreatedAt');
      row.remove('PlayCount');
      row['UpdatedAt'] = DateTime.now().toUtc().toIso8601String();
      final updated = await _client
          .from('episodes')
          .update(row)
          .eq('PublicId', int.parse(draft.id!))
          .select('"PublicId"')
          .single();
      publicId = (updated['PublicId'] as num).toInt();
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

  @override
  List<String> getTrendingTags() => mockEpisodeTags;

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
    try {
      // Read the real duration from the file's metadata (just_audio).
      final player = ja.AudioPlayer();
      await player.setFilePath(filePath);
      final duration = player.duration ?? Duration.zero;
      await player.dispose();
      return duration;
    } catch (_) {
      return Duration.zero;
    }
  }
}

// ═══════════════════════════════════════════════════════════════════
// Riverpod providers
// ═══════════════════════════════════════════════════════════════════

final episodeUploadRepositoryProvider = Provider<EpisodeUploadRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseEpisodeUploadRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockEpisodeUploadRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
