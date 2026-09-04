import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// ═══════════════════════════════════════════════════════════════════
// Gift system data models.
//
// Every gift is a typed, priced asset that viewers send during live
// streams. The repository interface is Supabase-ready; mock data
// simulates the catalog for the premium glass bottom sheet.
// ═══════════════════════════════════════════════════════════════════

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

/// A combo bundle — send multiple gifts at once for a bonus.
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

// ═══════════════════════════════════════════════════════════════════
// Mock catalog — 20+ gifts across all categories.
// ═══════════════════════════════════════════════════════════════════

const List<Gift> mockGiftCatalog = [
  // ── Hearts ──────────────────────────────────────────────────
  Gift(
    id: 'heart',
    name: 'Heart',
    price: 1,
    icon: Icons.favorite_rounded,
    color: AppColors.coral,
    category: GiftCategory.hearts,
  ),
  Gift(
    id: 'fire_heart',
    name: 'Fire Heart',
    price: 5,
    icon: Icons.local_fire_department_rounded,
    color: AppColors.orange,
    category: GiftCategory.hearts,
    isAnimated: true,
    animationType: GiftAnimationType.sparkle,
  ),
  Gift(
    id: 'sparkling_heart',
    name: 'Sparkling Heart',
    price: 10,
    icon: Icons.auto_awesome_rounded,
    color: AppColors.rose,
    category: GiftCategory.hearts,
    isAnimated: true,
    animationType: GiftAnimationType.heartBurst,
  ),
  Gift(
    id: 'rainbow_heart',
    name: 'Rainbow Heart',
    price: 25,
    icon: Icons.palette_rounded,
    color: AppColors.violet,
    category: GiftCategory.hearts,
    isAnimated: true,
    animationType: GiftAnimationType.rainbow,
  ),

  // ── Celebration ─────────────────────────────────────────────
  Gift(
    id: 'clap',
    name: 'Clap',
    price: 2,
    icon: Icons.front_hand_rounded,
    color: AppColors.amber,
    category: GiftCategory.celebration,
  ),
  Gift(
    id: 'party',
    name: 'Party',
    price: 15,
    icon: Icons.celebration_rounded,
    color: AppColors.gold,
    category: GiftCategory.celebration,
    isAnimated: true,
    animationType: GiftAnimationType.firework,
  ),
  Gift(
    id: 'confetti',
    name: 'Confetti',
    price: 20,
    icon: Icons.celebration_rounded,
    color: AppColors.ecoLight,
    category: GiftCategory.celebration,
    isAnimated: true,
    animationType: GiftAnimationType.firework,
  ),
  Gift(
    id: 'trophy',
    name: 'Trophy',
    price: 50,
    icon: Icons.emoji_events_rounded,
    color: AppColors.gold,
    category: GiftCategory.celebration,
  ),

  // ── Animals ─────────────────────────────────────────────────
  Gift(
    id: 'paw',
    name: 'Paw',
    price: 3,
    icon: Icons.pets_rounded,
    color: AppColors.amber,
    category: GiftCategory.animals,
  ),
  Gift(
    id: 'butterfly',
    name: 'Butterfly',
    price: 8,
    icon: Icons.flutter_dash_rounded,
    color: AppColors.violet,
    category: GiftCategory.animals,
  ),
  Gift(
    id: 'dolphin',
    name: 'Dolphin',
    price: 12,
    icon: Icons.water_rounded,
    color: AppColors.sky,
    category: GiftCategory.animals,
  ),

  // ── Food ────────────────────────────────────────────────────
  Gift(
    id: 'cake',
    name: 'Cake',
    price: 5,
    icon: Icons.cake_rounded,
    color: AppColors.rose,
    category: GiftCategory.food,
  ),
  Gift(
    id: 'coffee',
    name: 'Coffee',
    price: 4,
    icon: Icons.local_cafe_rounded,
    color: AppColors.amber,
    category: GiftCategory.food,
  ),
  Gift(
    id: 'lollipop',
    name: 'Lollipop',
    price: 6,
    icon: Icons.icecream_rounded,
    color: AppColors.coral,
    category: GiftCategory.food,
  ),

  // ── Popular ─────────────────────────────────────────────────
  Gift(
    id: 'star',
    name: 'Star',
    price: 3,
    icon: Icons.star_rounded,
    color: AppColors.gold,
    category: GiftCategory.popular,
  ),
  Gift(
    id: 'thumbs_up',
    name: 'Thumbs Up',
    price: 1,
    icon: Icons.thumb_up_alt_rounded,
    color: AppColors.ecoLight,
    category: GiftCategory.popular,
  ),
  Gift(
    id: 'fire',
    name: 'Fire',
    price: 7,
    icon: Icons.whatshot_rounded,
    color: AppColors.orange,
    category: GiftCategory.popular,
  ),

  // ── Premium ─────────────────────────────────────────────────
  Gift(
    id: 'diamond',
    name: 'Diamond',
    price: 100,
    icon: Icons.diamond_rounded,
    color: AppColors.sky,
    category: GiftCategory.premium,
    isAnimated: true,
    animationType: GiftAnimationType.sparkle,
  ),
  Gift(
    id: 'rocket',
    name: 'Rocket',
    price: 75,
    icon: Icons.rocket_launch_rounded,
    color: AppColors.ecoLight,
    category: GiftCategory.premium,
    isAnimated: true,
    animationType: GiftAnimationType.explode,
  ),
  Gift(
    id: 'crown',
    name: 'Crown',
    price: 200,
    icon: Icons.workspace_premium_rounded,
    color: AppColors.gold,
    category: GiftCategory.premium,
    isAnimated: true,
    animationType: GiftAnimationType.firework,
  ),
];

/// Mock top supporters for the room.
const List<TopSupporter> mockTopSupporters = [
  TopSupporter(
    userId: 'u1',
    userName: 'Marcus Reed',
    userAvatar: '1534528741775-53994a69daeb',
    totalCoins: 2450,
    giftCount: 87,
    rank: 1,
  ),
  TopSupporter(
    userId: 'u2',
    userName: 'Priya Nair',
    userAvatar: '1517841905240-472988babdf9',
    totalCoins: 1820,
    giftCount: 63,
    rank: 2,
  ),
  TopSupporter(
    userId: 'u3',
    userName: 'Alex Kim',
    userAvatar: '1524504388940-b1c1722653e1',
    totalCoins: 980,
    giftCount: 34,
    rank: 3,
  ),
  TopSupporter(
    userId: 'u4',
    userName: 'Jordan Lee',
    userAvatar: '1438761681033-6461ffad8d80',
    totalCoins: 750,
    giftCount: 28,
    rank: 4,
  ),
];

/// Mock combo bundles.
const List<GiftBundle> mockGiftBundles = [
  GiftBundle(
    id: 'combo_5x_heart',
    name: '5x Heart',
    giftId: 'heart',
    quantity: 5,
    totalPrice: 4,
    bonusText: 'Save 20%',
  ),
  GiftBundle(
    id: 'combo_10x_heart',
    name: '10x Heart',
    giftId: 'heart',
    quantity: 10,
    totalPrice: 7,
    bonusText: 'Save 30%',
  ),
  GiftBundle(
    id: 'combo_5x_fire',
    name: '5x Fire',
    giftId: 'fire',
    quantity: 5,
    totalPrice: 30,
    bonusText: 'Save 14%',
  ),
];
