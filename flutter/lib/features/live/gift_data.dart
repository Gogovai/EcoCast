import 'package:flutter/material.dart';

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Gift system data models.
//
// Every gift is a typed, priced asset that viewers send during live
// streams. The repository interface is Supabase-ready; mock data
// simulates the catalog for the premium glass bottom sheet.
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

/// Gift categories for the horizontal filter bar.
enum GiftCategory {
  popular,
  hearts,
  celebration,
  animals,
  food,
  premium;

  String get label => switch (this) {
        GiftCategory.popular => 'Popular',
        GiftCategory.hearts => 'Hearts',
        GiftCategory.celebration => 'Celebration',
        GiftCategory.animals => 'Animals',
        GiftCategory.food => 'Food',
        GiftCategory.premium => 'Premium',
      };

  IconData get icon => switch (this) {
        GiftCategory.popular => Icons.trending_up_rounded,
        GiftCategory.hearts => Icons.favorite_rounded,
        GiftCategory.celebration => Icons.celebration_rounded,
        GiftCategory.animals => Icons.pets_rounded,
        GiftCategory.food => Icons.cake_rounded,
        GiftCategory.premium => Icons.diamond_rounded,
      };
}

/// A single gift in the catalog.
class Gift {
  const Gift({
    required this.id,
    required this.name,
    required this.price,
    required this.icon,
    required this.color,
    required this.category,
    this.description = '',
    this.isAnimated = false,
    this.animationType,
  });

  final String id;
  final String name;
  final int price; // in coins
  final IconData icon;
  final Color color;
  final GiftCategory category;
  final String description;
  final bool isAnimated;
  final GiftAnimationType? animationType;
}

/// Animation types for premium gifts.
enum GiftAnimationType {
  sparkle,
  explode,
  rainbow,
  heartBurst,
  firework;

  String get label => switch (this) {
        GiftAnimationType.sparkle => 'Sparkle',
        GiftAnimationType.explode => 'Explode',
        GiftAnimationType.rainbow => 'Rainbow',
        GiftAnimationType.heartBurst => 'Heart Burst',
        GiftAnimationType.firework => 'Firework',
      };
}

/// A combo bundle â€” send multiple gifts at once for a bonus.
class GiftBundle {
  const GiftBundle({
    required this.id,
    required this.name,
    required this.giftId,
    required this.quantity,
    required this.totalPrice,
    required this.bonusText,
  });

  final String id;
  final String name;
  final String giftId;
  final int quantity;
  final int totalPrice;
  final String bonusText;
}

/// A viewer's gift streak to a creator.
class GiftStreak {
  const GiftStreak({
    required this.viewerId,
    required this.viewerName,
    required this.viewerAvatar,
    required this.streakDays,
    required this.lastGiftType,
    required this.lastGiftAt,
  });

  final String viewerId;
  final String viewerName;
  final String viewerAvatar;
  final int streakDays;
  final String lastGiftType;
  final DateTime lastGiftAt;
}

/// A top supporter in the room.
class TopSupporter {
  const TopSupporter({
    required this.userId,
    required this.userName,
    required this.userAvatar,
    required this.totalCoins,
    required this.giftCount,
    required this.rank,
  });

  final String userId;
  final String userName;
  final String userAvatar;
  final int totalCoins;
  final int giftCount;
  final int rank;
}

/// A recently sent gift record.
class RecentGift {
  const RecentGift({
    required this.giftId,
    required this.giftName,
    required this.icon,
    required this.color,
    required this.sentAt,
    required this.sentTo,
  });

  final String giftId;
  final String giftName;
  final IconData icon;
  final Color color;
  final DateTime sentAt;
  final String sentTo;
}

/// A pinned gift (host's favorite / recommended).
class PinnedGift {
  const PinnedGift({
    required this.gift,
    required this.pinnedAt,
    this.note,
  });

  final Gift gift;
  final DateTime pinnedAt;
  final String? note;
}

/// Result of sending a gift.
class GiftSendResult {
  const GiftSendResult({
    required this.success,
    required this.remainingBalance,
    this.gift,
    this.streakBonus,
    this.comboMultiplier,
  });

  final bool success;
  final int remainingBalance;
  final Gift? gift;
  final int? streakBonus;
  final double? comboMultiplier;
}

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

/// Mock combo bundles.
