library;

/// Data models and mock data for the Episode Upload flow.
///
/// No backend — repository interfaces only. Ready for Supabase integration.

import 'dart:typed_data';

import 'package:flutter/material.dart';

// ═══════════════════════════════════════════════════════════════════
// Enums
// ═══════════════════════════════════════════════════════════════════

/// Episode visibility options.
enum EpisodeVisibility {
  public('Public', Icons.public_rounded, 'Visible to everyone'),
  private('Private', Icons.lock_outline_rounded, 'Only you can see'),
  scheduled('Scheduled', Icons.schedule_rounded, 'Publishes at a future date');

  const EpisodeVisibility(this.label, this.icon, this.description);
  final String label;
  final IconData icon;
  final String description;
}

/// Upload status lifecycle for episodes.
enum EpisodeUploadStatus {
  idle,
  uploadingAudio,
  uploadingThumbnail,
  savingDraft,
  publishing,
  success,
  error,
}

// ═══════════════════════════════════════════════════════════════════
// Data models
// ═══════════════════════════════════════════════════════════════════

/// A podcast the signed-in creator owns — the target for publishing an
/// episode (loaded from the backend, never hardcoded in the page).
class PodcastChoice {
  const PodcastChoice({
    required this.id,
    required this.publicId,
    required this.title,
  });

  /// DB uuid.
  final String id;

  /// App-facing id used by the UI.
  final int publicId;

  final String title;
}

/// A chapter marker within an episode.
class ChapterMarker {
  const ChapterMarker({
    required this.title,
    required this.startTime,
    this.endTime,
  });

  final String title;
  final Duration startTime;
  final Duration? endTime;

  ChapterMarker copyWith({
    String? title,
    Duration? startTime,
    Duration? endTime,
  }) {
    return ChapterMarker(
      title: title ?? this.title,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
    );
  }

  /// Formatted start time "MM:SS" or "HH:MM:SS".
  String get formattedStart {
    final h = startTime.inHours;
    final m = startTime.inMinutes.remainder(60);
    final s = startTime.inSeconds.remainder(60);
    if (h > 0) return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}

/// Represents an episode upload draft in progress.
class EpisodeDraft {
  const EpisodeDraft({
    this.id,
    this.podcastId,
    this.title = '',
    this.episodeNumber,
    this.season,
    this.description = '',
    this.audioFilePath,
    this.audioFileBytes,
    this.thumbnailPath,
    this.thumbnailBytes,
    this.duration,
    this.transcript = '',
    this.chapters = const [],
    this.tags = const [],
    this.visibility = EpisodeVisibility.public,
    this.isPremium = false,
    this.scheduledDate,
    this.createdAt,
  });

  final String? id;
  final String? podcastId;
  final String title;
  final int? episodeNumber;
  final int? season;
  final String description;
  final String? audioFilePath;
  final Uint8List? audioFileBytes;
  final String? thumbnailPath;
  final Uint8List? thumbnailBytes;
  final Duration? duration;
  final String transcript;
  final List<ChapterMarker> chapters;
  final List<String> tags;
  final EpisodeVisibility visibility;

  /// Premium (subscriber-only) episode — mapped to `episodes.IsPremium`.
  /// Hidden behind the paywall for non-subscribers and excluded from the
  /// public RSS feed.
  final bool isPremium;
  final DateTime? scheduledDate;
  final DateTime? createdAt;

  bool get hasAudio => audioFileBytes != null && audioFileBytes!.isNotEmpty;

  bool get isValid => title.trim().isNotEmpty && description.trim().isNotEmpty;

  bool get canPublish => isValid && hasAudio;

  String get formattedDuration {
    if (duration == null) return '--:--';
    final h = duration!.inHours;
    final m = duration!.inMinutes.remainder(60);
    final s = duration!.inSeconds.remainder(60);
    if (h > 0) return '${h}h ${m}m ${s}s';
    return '${m}m ${s}s';
  }

  EpisodeDraft copyWith({
    String? id,
    String? podcastId,
    String? title,
    int? episodeNumber,
    int? season,
    String? description,
    String? audioFilePath,
    Uint8List? audioFileBytes,
    String? thumbnailPath,
    Uint8List? thumbnailBytes,
    Duration? duration,
    String? transcript,
    List<ChapterMarker>? chapters,
    List<String>? tags,
    EpisodeVisibility? visibility,
    bool? isPremium,
    DateTime? scheduledDate,
    DateTime? createdAt,
  }) {
    return EpisodeDraft(
      id: id ?? this.id,
      podcastId: podcastId ?? this.podcastId,
      title: title ?? this.title,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      season: season ?? this.season,
      description: description ?? this.description,
      audioFilePath: audioFilePath ?? this.audioFilePath,
      audioFileBytes: audioFileBytes ?? this.audioFileBytes,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      thumbnailBytes: thumbnailBytes ?? this.thumbnailBytes,
      duration: duration ?? this.duration,
      transcript: transcript ?? this.transcript,
      chapters: chapters ?? this.chapters,
      tags: tags ?? this.tags,
      visibility: visibility ?? this.visibility,
      isPremium: isPremium ?? this.isPremium,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// Upload progress event for episodes.
class EpisodeUploadProgress {
  const EpisodeUploadProgress({
    required this.status,
    this.progress = 0.0,
    this.message,
    this.error,
  });

  final EpisodeUploadStatus status;
  final double progress;
  final String? message;
  final String? error;

  bool get isUploading =>
      status == EpisodeUploadStatus.uploadingAudio ||
      status == EpisodeUploadStatus.uploadingThumbnail;

  bool get isComplete =>
      status == EpisodeUploadStatus.success || status == EpisodeUploadStatus.error;
}

/// Result after a successful episode publish.
class EpisodePublishResult {
  const EpisodePublishResult({
    required this.episodeId,
    required this.title,
    required this.publishedAt,
  });

  final String episodeId;
  final String title;
  final DateTime publishedAt;
}

// ═══════════════════════════════════════════════════════════════════
// Mock data
// ═══════════════════════════════════════════════════════════════════

/// Trending tags for episode suggestions.
const List<String> mockEpisodeTags = [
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

/// Mock chapters for a sample episode.
List<ChapterMarker> mockChapters() => [
  const ChapterMarker(
    title: 'Introduction',
    startTime: Duration.zero,
    endTime: Duration(minutes: 2, seconds: 30),
  ),
  const ChapterMarker(
    title: 'Main Topic',
    startTime: Duration(minutes: 2, seconds: 30),
    endTime: Duration(minutes: 15),
  ),
  const ChapterMarker(
    title: 'Guest Interview',
    startTime: Duration(minutes: 15),
    endTime: Duration(minutes: 28),
  ),
  const ChapterMarker(
    title: 'Closing Thoughts',
    startTime: Duration(minutes: 28),
    endTime: Duration(minutes: 32),
  ),
];

/// Simulate episode upload progress events.
List<EpisodeUploadProgress> simulateEpisodeUploadProgress() {
  return [
    const EpisodeUploadProgress(status: EpisodeUploadStatus.uploadingAudio, progress: 0.0, message: 'Uploading audio...'),
    const EpisodeUploadProgress(status: EpisodeUploadStatus.uploadingAudio, progress: 0.25, message: 'Uploading audio...'),
    const EpisodeUploadProgress(status: EpisodeUploadStatus.uploadingAudio, progress: 0.5, message: 'Uploading audio...'),
    const EpisodeUploadProgress(status: EpisodeUploadStatus.uploadingAudio, progress: 0.75, message: 'Uploading audio...'),
    const EpisodeUploadProgress(status: EpisodeUploadStatus.uploadingAudio, progress: 1.0, message: 'Audio uploaded!'),
    const EpisodeUploadProgress(status: EpisodeUploadStatus.publishing, progress: 0.0, message: 'Publishing episode...'),
    const EpisodeUploadProgress(status: EpisodeUploadStatus.publishing, progress: 0.5, message: 'Publishing episode...'),
    const EpisodeUploadProgress(status: EpisodeUploadStatus.success, progress: 1.0, message: 'Episode published!'),
  ];
}
