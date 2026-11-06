import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Live sharing data models.
//
// Every share platform is a typed entry that the share sheet renders
// as a tappable icon with label. The repository interface is ready
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

/// Supported share platforms.
enum SharePlatform {
  copyLink,
  whatsapp,
  whatsappBusiness,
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
        SharePlatform.whatsappBusiness => 'WhatsApp Business',
        SharePlatform.facebook => 'Facebook',
        SharePlatform.x => 'X',
        SharePlatform.telegram => 'Telegram',
        SharePlatform.instagram => 'Instagram',
        SharePlatform.inviteFriends => 'Invite',
        SharePlatform.qrCode => 'QR Code',
        SharePlatform.nativeShare => 'More',
      };

  /// Local SVG artwork shared with the universal sheet.
  String get assetPath => switch (this) {
        SharePlatform.copyLink => 'assets/icons/share/share_copy_link.svg',
        SharePlatform.whatsapp => 'assets/icons/share/share_whatsapp.svg',
        SharePlatform.whatsappBusiness => 'assets/icons/share/share_whatsapp_business.svg',
        SharePlatform.facebook => 'assets/icons/share/share_facebook.svg',
        SharePlatform.x => 'assets/icons/share/share_x.svg',
        SharePlatform.telegram => 'assets/icons/share/share_telegram.svg',
        SharePlatform.instagram => 'assets/icons/share/share_instagram.svg',
        SharePlatform.inviteFriends => 'assets/icons/share/share_invite.svg',
        SharePlatform.qrCode => 'assets/icons/share/share_qr.svg',
        SharePlatform.nativeShare => 'assets/icons/share/share_more.svg',
      };

  IconData get icon => switch (this) {
        SharePlatform.copyLink => Icons.link_rounded,
        SharePlatform.whatsapp => Icons.chat_rounded,
        SharePlatform.whatsappBusiness => Icons.business_rounded,
        SharePlatform.facebook => Icons.facebook_rounded,
        SharePlatform.x => Icons.alternate_email_rounded,
        SharePlatform.telegram => Icons.send_rounded,
        SharePlatform.instagram => Icons.camera_alt_rounded,
        SharePlatform.inviteFriends => Icons.person_add_rounded,
        SharePlatform.qrCode => Icons.qr_code_rounded,
        SharePlatform.nativeShare => Icons.ios_share_rounded,
      };

  Color get color => switch (this) {
        SharePlatform.copyLink => AppColors.ecoLight,
        SharePlatform.whatsapp => const Color(0xFF25D366),
        SharePlatform.whatsappBusiness => const Color(0xFF25D366),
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

