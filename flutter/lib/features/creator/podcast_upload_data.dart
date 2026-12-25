library;

/// Data models for the Upload Podcast flow.
///
/// No backend — repository interfaces only. Ready for Supabase integration.

import 'dart:typed_data';

import 'package:flutter/material.dart';

// ═══════════════════════════════════════════════════════════════════
// Enums
// ═══════════════════════════════════════════════════════════════════

/// Podcast visibility options.
enum PodcastVisibility {
  public('Public', Icons.public_rounded, 'Visible to everyone'),
  private('Private', Icons.lock_outline_rounded, 'Only you can see'),
  scheduled('Scheduled', Icons.schedule_rounded, 'Publishes at a future date');

  const PodcastVisibility(this.label, this.icon, this.description);
  final String label;
  final IconData icon;
  final String description;
}

/// Upload status lifecycle.
enum UploadStatus {
  idle,
  uploadingCover,
  uploadingBanner,
  uploadingPodcast,
  savingDraft,
  publishing,
  success,
  error,
}

/// Copyright declaration options.
enum CopyrightOption {
  original('Original Content', 'I created all content in this podcast'),
  licensed('Licensed Content', 'I have rights to use all content'),
  ccBy('CC BY 4.0', 'Creative Commons Attribution 4.0'),
  ccBySa('CC BY-SA 4.0', 'Creative Commons Attribution-ShareAlike 4.0'),
  ccByNc('CC BY-NC 4.0', 'Creative Commons Attribution-NonCommercial 4.0'),
  fairUse('Fair Use', 'Content used under fair use doctrine');

  const CopyrightOption(this.label, this.description);
  final String label;
  final String description;
}

// ═══════════════════════════════════════════════════════════════════
// Data models
// ═══════════════════════════════════════════════════════════════════

/// A podcast category with icon and color.
class PodcastCategory {
  const PodcastCategory({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
  });

  final String id;
  final String name;
  final IconData icon;
  final int color; // 0xAARRGGBB
}

/// Represents a podcast upload draft in progress.
class PodcastUploadDraft {
  const PodcastUploadDraft({
    this.id,
    this.coverImagePath,
    this.bannerImagePath,
    this.coverImageBytes,
    this.bannerImageBytes,
    this.title = '',
    this.subtitle = '',
    this.author = '',
    this.ownerName = '',
    this.ownerEmail = '',
    this.description = '',
    this.categoryId,
    this.language = 'English',
    this.country = 'United States',
    this.allowComments = true,
    this.isExplicit = false,
    this.copyright = CopyrightOption.original,
    this.tags = const [],
    this.visibility = PodcastVisibility.public,
    this.scheduledDate,
    this.createdAt,
  });

  final String? id;
  final String? coverImagePath;
  final String? bannerImagePath;
  final Uint8List? coverImageBytes;
  final Uint8List? bannerImageBytes;
  final String title;
  final String subtitle;
  final String author;
  final String ownerName;
  final String ownerEmail;
  final String description;
  final String? categoryId;
  final String language;
  final String country;
  final bool allowComments;
  final bool isExplicit;
  final CopyrightOption copyright;
  final List<String> tags;
  final PodcastVisibility visibility;
  final DateTime? scheduledDate;
  final DateTime? createdAt;

  /// Whether the minimum required fields are filled.
  bool get isValid =>
      title.trim().isNotEmpty &&
      description.trim().isNotEmpty &&
      categoryId != null;

  /// Whether the draft can be published (stricter than isValid).
  bool get canPublish => isValid && coverImagePath != null;

  PodcastUploadDraft copyWith({
    String? id,
    String? coverImagePath,
    bool clearCoverImage = false,
    String? bannerImagePath,
    bool clearBannerImage = false,
    Uint8List? coverImageBytes,
    Uint8List? bannerImageBytes,
    bool clearCoverImageBytes = false,
    bool clearBannerImageBytes = false,
    String? title,
    String? subtitle,
    String? author,
    String? ownerName,
    String? ownerEmail,
    String? description,
    String? categoryId,
    String? language,
    String? country,
    bool? allowComments,
    bool? isExplicit,
    CopyrightOption? copyright,
    List<String>? tags,
    PodcastVisibility? visibility,
    DateTime? scheduledDate,
    DateTime? createdAt,
  }) {
    return PodcastUploadDraft(
      id: id ?? this.id,
      coverImagePath: clearCoverImage
          ? null
          : coverImagePath ?? this.coverImagePath,
      bannerImagePath: clearBannerImage
          ? null
          : bannerImagePath ?? this.bannerImagePath,
      coverImageBytes: clearCoverImageBytes
          ? null
          : coverImageBytes ?? this.coverImageBytes,
      bannerImageBytes: clearBannerImageBytes
          ? null
          : bannerImageBytes ?? this.bannerImageBytes,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      author: author ?? this.author,
      ownerName: ownerName ?? this.ownerName,
      ownerEmail: ownerEmail ?? this.ownerEmail,
      description: description ?? this.description,
      categoryId: categoryId ?? this.categoryId,
      language: language ?? this.language,
      country: country ?? this.country,
      allowComments: allowComments ?? this.allowComments,
      isExplicit: isExplicit ?? this.isExplicit,
      copyright: copyright ?? this.copyright,
      tags: tags ?? this.tags,
      visibility: visibility ?? this.visibility,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// Upload progress event.
class UploadProgress {
  const UploadProgress({
    required this.status,
    this.progress = 0.0,
    this.message,
    this.error,
  });

  final UploadStatus status;
  final double progress; // 0.0 — 1.0
  final String? message;
  final String? error;

  bool get isUploading =>
      status == UploadStatus.uploadingCover ||
      status == UploadStatus.uploadingBanner ||
      status == UploadStatus.uploadingPodcast;

  bool get isComplete =>
      status == UploadStatus.success || status == UploadStatus.error;
}

/// Result after a successful publish.
class PublishResult {
  const PublishResult({
    required this.podcastId,
    required this.title,
    required this.publishedAt,
  });

  final String podcastId;
  final String title;
  final DateTime publishedAt;
}
