library;

/// Data models and mock data for the Upload Podcast flow.
///
/// No backend — repository interfaces only. Ready for Supabase integration.

import 'dart:math';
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
  /// Shown on the show page and in the RSS feed (`itunes:author`).
  final String author;
  /// RSS `<itunes:owner><itunes:name>` — who administers the feed.
  final String ownerName;
  /// RSS `<itunes:owner><itunes:email>` — directory contact + Apple Podcasts
  /// verification.
  final String ownerEmail;
  final String description;
  final String? categoryId;
  final String language;
  final String country;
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
  bool get canPublish =>
      isValid && coverImagePath != null;

  PodcastUploadDraft copyWith({
    String? id,
    String? coverImagePath,
    String? bannerImagePath,
    Uint8List? coverImageBytes,
    Uint8List? bannerImageBytes,
    String? title,
    String? subtitle,
    String? author,
    String? ownerName,
    String? ownerEmail,
    String? description,
    String? categoryId,
    String? language,
    String? country,
    bool? isExplicit,
    CopyrightOption? copyright,
    List<String>? tags,
    PodcastVisibility? visibility,
    DateTime? scheduledDate,
    DateTime? createdAt,
  }) {
    return PodcastUploadDraft(
      id: id ?? this.id,
      coverImagePath: coverImagePath ?? this.coverImagePath,
      bannerImagePath: bannerImagePath ?? this.bannerImagePath,
      coverImageBytes: coverImageBytes ?? this.coverImageBytes,
      bannerImageBytes: bannerImageBytes ?? this.bannerImageBytes,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      author: author ?? this.author,
      ownerName: ownerName ?? this.ownerName,
      ownerEmail: ownerEmail ?? this.ownerEmail,
      description: description ?? this.description,
      categoryId: categoryId ?? this.categoryId,
      language: language ?? this.language,
      country: country ?? this.country,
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

// ═══════════════════════════════════════════════════════════════════
// Mock data
// ═══════════════════════════════════════════════════════════════════

/// All available podcast categories.
const List<PodcastCategory> mockCategories = [
  PodcastCategory(id: 'art', name: 'Arts', icon: Icons.palette_rounded, color: 0xFF7C4DFF),
  PodcastCategory(id: 'business', name: 'Business', icon: Icons.business_center_rounded, color: 0xFFFFC400),
  PodcastCategory(id: 'comedy', name: 'Comedy', icon: Icons.theater_comedy_rounded, color: 0xFFFFD700),
  PodcastCategory(id: 'education', name: 'Education', icon: Icons.school_rounded, color: 0xFF4FC3F7),
  PodcastCategory(id: 'fiction', name: 'Fiction', icon: Icons.auto_stories_rounded, color: 0xFFFF6B8A),
  PodcastCategory(id: 'health', name: 'Health & Fitness', icon: Icons.favorite_rounded, color: 0xFFFF5E5E),
  PodcastCategory(id: 'history', name: 'History', icon: Icons.history_edu_rounded, color: 0xFFF59E0B),
  PodcastCategory(id: 'kids', name: 'Kids & Family', icon: Icons.child_care_rounded, color: 0xFFFF8C00),
  PodcastCategory(id: 'music', name: 'Music', icon: Icons.music_note_rounded, color: 0xFF8B5CF6),
  PodcastCategory(id: 'news', name: 'News & Politics', icon: Icons.newspaper_rounded, color: 0xFF10B981),
  PodcastCategory(id: 'religion', name: 'Religion & Spirituality', icon: Icons.auto_awesome_rounded, color: 0xFFFFD700),
  PodcastCategory(id: 'science', name: 'Science', icon: Icons.science_rounded, color: 0xFF4FC3F7),
  PodcastCategory(id: 'sports', name: 'Sports', icon: Icons.sports_soccer_rounded, color: 0xFFFFB300),
  PodcastCategory(id: 'tech', name: 'Technology', icon: Icons.memory_rounded, color: 0xFF6366F1),
  PodcastCategory(id: 'truecrime', name: 'True Crime', icon: Icons.psychology_rounded, color: 0xFFFF5E5E),
];

/// Popular languages for the picker.
const List<String> mockLanguages = [
  'English',
  'Spanish',
  'French',
  'German',
  'Portuguese',
  'Italian',
  'Japanese',
  'Korean',
  'Mandarin',
  'Hindi',
  'Arabic',
  'Dutch',
  'Russian',
  'Turkish',
  'Swedish',
  'Polish',
  'Indonesian',
  'Thai',
  'Vietnamese',
  'Tagalog',
];

/// Popular countries.
const List<String> mockCountries = [
  'United States',
  'United Kingdom',
  'Canada',
  'Australia',
  'Germany',
  'France',
  'Spain',
  'Brazil',
  'Japan',
  'South Korea',
  'India',
  'Mexico',
  'Italy',
  'Netherlands',
  'Sweden',
  'Nigeria',
  'South Africa',
  'Argentina',
  'Turkey',
  'Indonesia',
];

/// Trending tags for suggestions.
const List<String> mockTrendingTags = [
  'interview',
  'storytelling',
  'daily',
  'weekly',
  'tutorial',
  'news',
  'comedy',
  'true-crime',
  'self-help',
  'motivation',
  'business',
  'tech',
  'science',
  'history',
  'music',
  'sports',
  'parenting',
  'meditation',
  'finance',
  'health',
];

/// Generate mock upload progress events for simulation.
List<UploadProgress> simulateUploadProgress() {
  final rng = Random();
  return [
    const UploadProgress(status: UploadStatus.uploadingCover, progress: 0.0, message: 'Uploading cover image...'),
    UploadProgress(status: UploadStatus.uploadingCover, progress: 0.3 + rng.nextDouble() * 0.2, message: 'Uploading cover image...'),
    UploadProgress(status: UploadStatus.uploadingCover, progress: 0.7 + rng.nextDouble() * 0.2, message: 'Uploading cover image...'),
    const UploadProgress(status: UploadStatus.uploadingCover, progress: 1.0, message: 'Cover uploaded!'),
    const UploadProgress(status: UploadStatus.publishing, progress: 0.0, message: 'Publishing podcast...'),
    UploadProgress(status: UploadStatus.publishing, progress: 0.5, message: 'Publishing podcast...'),
    const UploadProgress(status: UploadStatus.success, progress: 1.0, message: 'Podcast published!'),
  ];
}
