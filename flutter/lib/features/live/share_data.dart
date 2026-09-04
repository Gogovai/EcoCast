import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// ═══════════════════════════════════════════════════════════════════
// Live sharing data models.
//
// Every share platform is a typed entry that the share sheet renders
// as a tappable icon with label. The repository interface is ready
// for real share APIs; mock data simulates the catalog.
// ═══════════════════════════════════════════════════════════════════

/// Supported share platforms.
enum SharePlatform {
  copyLink,
  whatsapp,
  facebook,
  x,
  telegram,
  instagram,
  inviteFriends,
  qrCode,
  nativeShare;

  String get label => switch (this) {
        SharePlatform.copyLink => 'Copy Link',
        SharePlatform.whatsapp => 'WhatsApp',
        SharePlatform.facebook => 'Facebook',
        SharePlatform.x => 'X',
        SharePlatform.telegram => 'Telegram',
        SharePlatform.instagram => 'Instagram',
        SharePlatform.inviteFriends => 'Invite',
        SharePlatform.qrCode => 'QR Code',
        SharePlatform.nativeShare => 'More',
      };

  IconData get icon => switch (this) {
        SharePlatform.copyLink => Icons.link_rounded,
        SharePlatform.whatsapp => Icons.chat_rounded,
        SharePlatform.facebook => Icons.facebook_rounded,
        SharePlatform.x => Icons.close_fullscreen_rounded,
        SharePlatform.telegram => Icons.send_rounded,
        SharePlatform.instagram => Icons.camera_alt_rounded,
        SharePlatform.inviteFriends => Icons.person_add_rounded,
        SharePlatform.qrCode => Icons.qr_code_rounded,
        SharePlatform.nativeShare => Icons.ios_share_rounded,
      };

  Color get color => switch (this) {
        SharePlatform.copyLink => AppColors.ecoLight,
        SharePlatform.whatsapp => const Color(0xFF25D366),
        SharePlatform.facebook => const Color(0xFF1877F2),
        SharePlatform.x => const Color(0xFF000000),
        SharePlatform.telegram => const Color(0xFF0088CC),
        SharePlatform.instagram => const Color(0xFFE4405F),
        SharePlatform.inviteFriends => AppColors.violet,
        SharePlatform.qrCode => AppColors.sky,
        SharePlatform.nativeShare => AppColors.onImageSecondary,
      };
}

/// Share statistics for the room.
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

/// Mock share stats for the room.
const ShareStats mockShareStats = ShareStats(
  totalShares: 342,
  totalClicks: 128,
  conversionRate: 37.4,
  topPlatform: SharePlatform.whatsapp,
  breakdown: {
    SharePlatform.whatsapp: 156,
    SharePlatform.x: 87,
    SharePlatform.telegram: 54,
    SharePlatform.facebook: 32,
    SharePlatform.instagram: 13,
  },
);

/// Mock recent shares (created at runtime since DateTime isn't const).
List<ShareEvent> get mockRecentShares => [
  ShareEvent(
    platform: SharePlatform.whatsapp,
    sharedAt: DateTime.now().subtract(const Duration(minutes: 5)),
    roomTitle: 'Chill Beats & Vibes',
  ),
  ShareEvent(
    platform: SharePlatform.x,
    sharedAt: DateTime.now().subtract(const Duration(hours: 1)),
    roomTitle: 'Chill Beats & Vibes',
  ),
  ShareEvent(
    platform: SharePlatform.telegram,
    sharedAt: DateTime.now().subtract(const Duration(hours: 3)),
    roomTitle: 'Chill Beats & Vibes',
  ),
];
