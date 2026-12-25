library;

/// Data models for the Episode Upload flow.
///
/// No backend — repository interfaces only. Ready for Supabase integration.

import 'dart:typed_data';

import 'package:flutter/material.dart';

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Enums
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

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

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Data models
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

/// A podcast the signed-in creator owns â€” the target for publishing an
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
    if (h > 0)
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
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
    this.allowComments = true,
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

  /// Premium (subscriber-only) episode â€” mapped to `episodes.IsPremium`.
  /// Hidden behind the paywall for non-subscribers and excluded from the
  /// public RSS feed.
  final bool allowComments;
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
    bool clearPodcast = false,
    String? title,
    int? episodeNumber,
    int? season,
    String? description,
    String? audioFilePath,
    Uint8List? audioFileBytes,
    bool clearAudio = false,
    String? thumbnailPath,
    Uint8List? thumbnailBytes,
    bool clearThumbnail = false,
    Duration? duration,
    String? transcript,
    List<ChapterMarker>? chapters,
    List<String>? tags,
    EpisodeVisibility? visibility,
    bool? allowComments,
    bool? isPremium,
    DateTime? scheduledDate,
    DateTime? createdAt,
  }) {
    return EpisodeDraft(
      id: id ?? this.id,
      podcastId: clearPodcast ? null : podcastId ?? this.podcastId,
      title: title ?? this.title,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      season: season ?? this.season,
      description: description ?? this.description,
      audioFilePath: clearAudio ? null : audioFilePath ?? this.audioFilePath,
      audioFileBytes: clearAudio ? null : audioFileBytes ?? this.audioFileBytes,
      thumbnailPath: clearThumbnail
          ? null
          : thumbnailPath ?? this.thumbnailPath,
      thumbnailBytes: clearThumbnail
          ? null
          : thumbnailBytes ?? this.thumbnailBytes,
      duration: clearAudio ? null : duration ?? this.duration,
      transcript: transcript ?? this.transcript,
      chapters: chapters ?? this.chapters,
      tags: tags ?? this.tags,
      visibility: visibility ?? this.visibility,
      allowComments: allowComments ?? this.allowComments,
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
      status == EpisodeUploadStatus.success ||
      status == EpisodeUploadStatus.error;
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
