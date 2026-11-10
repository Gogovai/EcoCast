/// Unified share content models for all EcoCast content types.
///
/// This provides a single source of truth for shareable content across
/// podcasts, episodes, creator profiles, live rooms, and other entities.
library;

import 'package:flutter/material.dart';

/// The type of content being shared.
enum ShareContentType {
  podcast,
  episode,
  creatorProfile,
  liveRoom,
  playlist,
  audiobook,
  communityPost;

  String get pathSegment => switch (this) {
    ShareContentType.podcast => 'podcast',
    ShareContentType.episode => 'episode',
    ShareContentType.creatorProfile => 'profile',
    ShareContentType.liveRoom => 'live-room',
    ShareContentType.playlist => 'playlist',
    ShareContentType.audiobook => 'audiobooks',
    ShareContentType.communityPost => 'post',
  };
}

/// Canonical share content descriptor.
///
/// Immutable data class representing any shareable EcoCast entity.
/// Contains all information needed to generate share URLs, previews,
/// and platform-specific payloads.
@immutable
class ShareContent {
  const ShareContent({
    required this.type,
    required this.id,
    required this.title,
    this.description,
    this.thumbnailUrl,
    this.creatorName,
    this.creatorHandle,
    this.creatorAvatarUrl,
    this.durationSeconds,
    this.positionSeconds,
    this.isLive = false,
    this.isPublic = true,
    this.metadata = const {},
  });

  final ShareContentType type;
  final String id;
  final String title;
  final String? description;
  final String? thumbnailUrl;
  final String? creatorName;
  final String? creatorHandle;
  final String? creatorAvatarUrl;
  final int? durationSeconds;
  final int? positionSeconds;
  final bool isLive;
  final bool isPublic;
  final Map<String, String> metadata;

  /// Creates a podcast share content.
  factory ShareContent.podcast({
    required String id,
    required String title,
    String? description,
    String? thumbnailUrl,
    String? creatorName,
    String? creatorHandle,
    String? creatorAvatarUrl,
  }) {
    return ShareContent(
      type: ShareContentType.podcast,
      id: id,
      title: title,
      description: description,
      thumbnailUrl: thumbnailUrl,
      creatorName: creatorName,
      creatorHandle: creatorHandle,
      creatorAvatarUrl: creatorAvatarUrl,
    );
  }

  /// Creates an episode share content.
  factory ShareContent.episode({
    required String id,
    required String title,
    String? description,
    String? thumbnailUrl,
    String? creatorName,
    String? creatorHandle,
    String? creatorAvatarUrl,
    int? durationSeconds,
    int? positionSeconds,
  }) {
    return ShareContent(
      type: ShareContentType.episode,
      id: id,
      title: title,
      description: description,
      thumbnailUrl: thumbnailUrl,
      creatorName: creatorName,
      creatorHandle: creatorHandle,
      creatorAvatarUrl: creatorAvatarUrl,
      durationSeconds: durationSeconds,
      positionSeconds: positionSeconds,
    );
  }

  /// Creates a creator profile share content.
  factory ShareContent.creatorProfile({
    required String id,
    required String title,
    String? description,
    String? thumbnailUrl,
    String? creatorName,
    String? creatorHandle,
    String? creatorAvatarUrl,
  }) {
    return ShareContent(
      type: ShareContentType.creatorProfile,
      id: id,
      title: title,
      description: description,
      thumbnailUrl: thumbnailUrl,
      creatorName: creatorName,
      creatorHandle: creatorHandle,
      creatorAvatarUrl: creatorAvatarUrl,
    );
  }

  /// Creates a live room share content.
  factory ShareContent.liveRoom({
    required String id,
    required String title,
    String? description,
    String? thumbnailUrl,
    String? creatorName,
    String? creatorHandle,
    String? creatorAvatarUrl,
    bool isLive = true,
  }) {
    return ShareContent(
      type: ShareContentType.liveRoom,
      id: id,
      title: title,
      description: description,
      thumbnailUrl: thumbnailUrl,
      creatorName: creatorName,
      creatorHandle: creatorHandle,
      creatorAvatarUrl: creatorAvatarUrl,
      isLive: isLive,
    );
  }

  /// Creates a playlist share content.
  factory ShareContent.playlist({
    required String id,
    required String title,
    String? description,
    String? thumbnailUrl,
    String? creatorName,
    String? creatorHandle,
    String? creatorAvatarUrl,
  }) {
    return ShareContent(
      type: ShareContentType.playlist,
      id: id,
      title: title,
      description: description,
      thumbnailUrl: thumbnailUrl,
      creatorName: creatorName,
      creatorHandle: creatorHandle,
      creatorAvatarUrl: creatorAvatarUrl,
    );
  }

  ShareContent copyWith({
    ShareContentType? type,
    String? id,
    String? title,
    String? description,
    String? thumbnailUrl,
    String? creatorName,
    String? creatorHandle,
    String? creatorAvatarUrl,
    int? durationSeconds,
    int? positionSeconds,
    bool? isLive,
    bool? isPublic,
    Map<String, String>? metadata,
  }) {
    return ShareContent(
      type: type ?? this.type,
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      creatorName: creatorName ?? this.creatorName,
      creatorHandle: creatorHandle ?? this.creatorHandle,
      creatorAvatarUrl: creatorAvatarUrl ?? this.creatorAvatarUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      positionSeconds: positionSeconds ?? this.positionSeconds,
      isLive: isLive ?? this.isLive,
      isPublic: isPublic ?? this.isPublic,
      metadata: metadata ?? this.metadata,
    );
  }
}

/// Share destination platforms with their brand identity.
enum SharePlatform {
  copyLink(
    label: 'Copy Link',
    brandColor: Color(0xFF00C896),
    assetPath: 'assets/icons/share/share_copy_link.svg',
  ),
  whatsApp(
    label: 'WhatsApp',
    brandColor: Color(0xFF25D366),
    assetPath: 'assets/icons/share/share_whatsapp.svg',
  ),
  whatsAppBusiness(
    label: 'WhatsApp Business',
    brandColor: Color(0xFF25D366),
    assetPath: 'assets/icons/share/share_whatsapp_business.svg',
  ),
  facebook(
    label: 'Facebook',
    brandColor: Color(0xFF1877F2),
    assetPath: 'assets/icons/share/share_facebook.svg',
  ),
  x(
    label: 'X',
    brandColor: Color(0xFF000000),
    assetPath: 'assets/icons/share/share_x.svg',
  ),
  telegram(
    label: 'Telegram',
    brandColor: Color(0xFF0088CC),
    assetPath: 'assets/icons/share/share_telegram.svg',
  ),
  instagram(
    label: 'Instagram',
    brandColor: Color(0xFFE4405F),
    assetPath: 'assets/icons/share/share_instagram.svg',
  ),
  linkedIn(
    label: 'LinkedIn',
    brandColor: Color(0xFF0A66C2),
    assetPath: 'assets/icons/share/share_linkedin.svg',
  ),
  sms(
    label: 'SMS',
    brandColor: Color(0xFF4CAF50),
    assetPath: 'assets/icons/share/share_sms.svg',
  ),
  email(
    label: 'Email',
    brandColor: Color(0xFFEA4335),
    assetPath: 'assets/icons/share/share_email.svg',
  ),
  nativeShare(
    label: 'More',
    brandColor: Color(0xFF6366F1),
    assetPath: 'assets/icons/share/share_more.svg',
  ),
  qrCode(
    label: 'QR Code',
    brandColor: Color(0xFF3B82F6),
    assetPath: 'assets/icons/share/share_qr.svg',
  );

  const SharePlatform({
    required this.label,
    required this.brandColor,
    required this.assetPath,
  });

  final String label;
  final Color brandColor;
  final String assetPath;

  /// Returns the platform-specific share URL for the given content.
  String buildUrl(ShareContent content, String canonicalUrl) {
    final encodedUrl = Uri.encodeComponent(canonicalUrl);
    final encodedTitle = Uri.encodeComponent(content.title);
    final encodedDescription = content.description != null
        ? Uri.encodeComponent(content.description!)
        : '';

    return switch (this) {
      SharePlatform.copyLink => canonicalUrl,
      SharePlatform.whatsApp =>
        'https://wa.me/?text=$encodedTitle%20$encodedUrl',
      // There is no documented cross-platform public WhatsApp Business
      // share URL; the native sheet lets the user choose an installed app.
      SharePlatform.whatsAppBusiness => canonicalUrl,
      SharePlatform.facebook =>
        'https://www.facebook.com/sharer/sharer.php?u=${Uri.encodeComponent(canonicalUrl)}',
      SharePlatform.x =>
        'https://x.com/intent/post?text=$encodedTitle&url=$encodedUrl',
      SharePlatform.telegram =>
        'https://t.me/share/url?url=$encodedUrl&text=$encodedTitle',
      SharePlatform.instagram => canonicalUrl,
      SharePlatform.linkedIn =>
        'https://www.linkedin.com/sharing/share-offsite/?url=$encodedUrl',
      SharePlatform.sms =>
        'sms:?body=$encodedTitle%20$encodedUrl',
      SharePlatform.email =>
        'mailto:?subject=$encodedTitle&body=$encodedDescription%0A%0A$encodedUrl',
      SharePlatform.nativeShare => canonicalUrl,
      SharePlatform.qrCode => canonicalUrl,
    };
  }

  /// Whether this platform supports direct sharing via URL.
  bool get supportsDirectUrl => this != SharePlatform.instagram;

  /// Whether this platform requires the native share sheet.
  bool get requiresNativeSheet =>
      this == SharePlatform.nativeShare ||
      this == SharePlatform.whatsAppBusiness;
}

/// Result of a share action.
@immutable
class ShareResult {
  const ShareResult({
    required this.success,
    this.platform,
    this.error,
    this.copiedToClipboard = false,
  });

  final bool success;
  final SharePlatform? platform;
  final String? error;
  final bool copiedToClipboard;

  factory ShareResult.success(SharePlatform platform) =>
      ShareResult(success: true, platform: platform);

  factory ShareResult.failure(String error) =>
      ShareResult(success: false, error: error);

  factory ShareResult.copied() =>
      ShareResult(success: true, copiedToClipboard: true);
}

/// Configuration for share sheet behavior.
@immutable
class ShareSheetConfig {
  const ShareSheetConfig({
    this.showCopyLink = true,
    this.showQRCode = true,
    this.showStats = false,
    this.showRecentShares = true,
    this.customPlatforms,
    this.enableNativeShare = true,
    this.onShareComplete,
    this.onError,
  });

  final bool showCopyLink;
  final bool showQRCode;
  final bool showStats;
  final bool showRecentShares;
  final List<SharePlatform>? customPlatforms;
  final bool enableNativeShare;
  final void Function(ShareResult)? onShareComplete;
  final void Function(String)? onError;

  List<SharePlatform> get effectivePlatforms =>
      customPlatforms ?? SharePlatform.values.toList();
}

/// Share statistics for content.
@immutable
class ShareStats {
  const ShareStats({
    this.totalShares = 0,
    this.totalClicks = 0,
    this.conversionRate = 0.0,
    this.topPlatform,
    this.breakdown = const {},
  });

  final int totalShares;
  final int totalClicks;
  final double conversionRate;
  final SharePlatform? topPlatform;
  final Map<SharePlatform, int> breakdown;
}

/// A recent share event.
@immutable
class ShareEvent {
  const ShareEvent({
    required this.platform,
    required this.sharedAt,
    required this.roomTitle,
  });

  final SharePlatform platform;
  final DateTime sharedAt;
  final String roomTitle;
}