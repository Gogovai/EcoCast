import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â
// Fan Club Ã¢â‚¬â€ models & repository
//
// Podbean-style membership system where creators offer exclusive content
// and perks to paying fans. Creators define tiers; listeners subscribe
// and gain access to exclusive posts and a colored member badge.
// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â

// Ã¢â€â‚¬Ã¢â€â‚¬ Models Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class FanClubTier {
  const FanClubTier({
    required this.id,
    required this.creatorId,
    required this.name,
    this.description,
    required this.priceCoinsMonthly,
    this.priceCoinsYearly,
    this.perks = const [],
    this.badgeColor = '#F5A623',
    this.isActive = true,
    this.memberCount = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String creatorId;
  final String name;
  final String? description;
  final int priceCoinsMonthly;
  final int? priceCoinsYearly;
  final List<String> perks;
  final String badgeColor;
  final bool isActive;
  final int memberCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory FanClubTier.fromRow(Map<String, dynamic> row) {
    final rawPerks = row['perks'];
    final perks = rawPerks is List
        ? rawPerks.map((e) => e.toString()).toList()
        : <String>[];
    return FanClubTier(
      id: row['id'] as String,
      creatorId: row['creator_id'] as String,
      name: row['name'] as String,
      description: row['description'] as String?,
      priceCoinsMonthly: (row['price_coins_monthly'] as num).toInt(),
      priceCoinsYearly: (row['price_coins_yearly'] as num?)?.toInt(),
      perks: perks,
      badgeColor: (row['badge_color'] as String?) ?? '#F5A623',
      isActive: row['is_active'] as bool? ?? true,
      memberCount: (row['member_count'] as num?)?.toInt() ?? 0,
      createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
      updatedAt: _parseDate(row['updated_at']) ?? DateTime.now(),
    );
  }

  static DateTime? _parseDate(Object? v) {
    if (v is DateTime) return v.toLocal();
    if (v is String) return DateTime.tryParse(v)?.toLocal();
    return null;
  }

  String get yearlyLabel {
    if (priceCoinsYearly != null) return '$priceCoinsYearly coins/yr';
    final yearly = (priceCoinsMonthly * 10 * 0.83).round();
    return '$yearly coins/yr';
  }

  double get yearlyDiscount {
    if (priceCoinsYearly == null) return 0.17;
    return 1 - (priceCoinsYearly! / (priceCoinsMonthly * 12));
  }
}

class FanClubMember {
  const FanClubMember({
    required this.id,
    required this.userId,
    required this.tierId,
    required this.status,
    required this.joinedAt,
    this.expiresAt,
    this.cancelledAt,
    required this.createdAt,
    this.tier,
    this.memberName,
    this.memberAvatar,
  });

  final String id;
  final String userId;
  final String tierId;
  final String status;
  final DateTime joinedAt;
  final DateTime? expiresAt;
  final DateTime? cancelledAt;
  final DateTime createdAt;
  final FanClubTier? tier;
  final String? memberName;
  final String? memberAvatar;

  factory FanClubMember.fromRow(
    Map<String, dynamic> row, {
    FanClubTier? tier,
    String? memberName,
    String? memberAvatar,
  }) {
    return FanClubMember(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      tierId: row['tier_id'] as String,
      status: row['status'] as String? ?? 'active',
      joinedAt: _parseDate(row['joined_at']) ?? DateTime.now(),
      expiresAt: _parseDate(row['expires_at']),
      cancelledAt: _parseDate(row['cancelled_at']),
      createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
      tier: tier,
      memberName: memberName,
      memberAvatar: memberAvatar,
    );
  }

  static DateTime? _parseDate(Object? v) {
    if (v is DateTime) return v.toLocal();
    if (v is String) return DateTime.tryParse(v)?.toLocal();
    return null;
  }

  bool get isActive => status == 'active';
}

class FanClubPost {
  const FanClubPost({
    required this.id,
    required this.creatorId,
    this.requiredTierId,
    required this.title,
    this.body,
    this.attachmentUrl,
    this.isPinned = false,
    required this.createdAt,
    this.tier,
  });

  final String id;
  final String creatorId;
  final String? requiredTierId;
  final String title;
  final String? body;
  final String? attachmentUrl;
  final bool isPinned;
  final DateTime createdAt;
  final FanClubTier? tier;

  factory FanClubPost.fromRow(
    Map<String, dynamic> row, {
    FanClubTier? tier,
  }) {
    return FanClubPost(
      id: row['id'] as String,
      creatorId: row['creator_id'] as String,
      requiredTierId: row['required_tier_id'] as String?,
      title: row['title'] as String,
      body: row['body'] as String?,
      attachmentUrl: row['attachment_url'] as String?,
      isPinned: row['is_pinned'] as bool? ?? false,
      createdAt: FanClubTier._parseDate(row['created_at']) ?? DateTime.now(),
      tier: tier,
    );
  }

  bool get isExclusive => requiredTierId != null;
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Abstract interface Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Raised when a fan club join/cancel is rejected by the server.
class FanClubJoinException implements Exception {
  const FanClubJoinException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class FanClubRepository {
  /// Public read: active tiers for a creator (listener view).
  Future<List<FanClubTier>> getCreatorTiers(String creatorId);

  /// Creator managing their own tiers (includes inactive).
  Future<List<FanClubTier>> getMyTiers();

  /// Create a new tier.
  Future<FanClubTier> createTier({
    required String name,
    String? description,
    required int priceCoinsMonthly,
    int? priceCoinsYearly,
    List<String>? perks,
    String? badgeColor,
  });

  /// Update an existing tier.
  Future<void> updateTier(
    String tierId, {
    String? name,
    String? description,
    int? priceCoinsMonthly,
    int? priceCoinsYearly,
    List<String>? perks,
    String? badgeColor,
    bool? isActive,
  });

  /// Delete a tier (cascades to memberships).
  Future<void> deleteTier(String tierId);

  /// Listener joins a tier (creates membership).
  Future<void> joinTier(String tierId);

  /// Cancel a membership.
  Future<void> cancelMembership(String membershipId);

  /// Creator views members of a tier.
  Future<List<FanClubMember>> getMembers(String tierId);

  /// Listener's active memberships.
  Future<List<FanClubMember>> getMyMemberships();

  /// Check if a user is a member of any tier by this creator.
  Future<bool> isMember(String userId, String creatorId);

  /// Exclusive posts for a creator.
  Future<List<FanClubPost>> getPosts(String creatorId);

  /// Creator creates an exclusive post.
  Future<FanClubPost> createPost(
    String creatorId,
    String title,
    String body, {
    String? tierId,
    String? attachmentUrl,
  });
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class SupabaseFanClubRepository implements FanClubRepository {
  SupabaseFanClubRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('FanClubRepository requires a signed-in user.');
    }
    return user.id;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Tiers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<FanClubTier>> getCreatorTiers(String creatorId) async {
    final rows = await _client
        .from('fan_club_tiers')
        .select()
        .eq('creator_id', creatorId)
        .eq('is_active', true)
        .order('price_coins_monthly', ascending: true);
    return rows.map(FanClubTier.fromRow).toList();
  }

  @override
  Future<List<FanClubTier>> getMyTiers() async {
    final rows = await _client
        .from('fan_club_tiers')
        .select()
        .eq('creator_id', _userId)
        .order('created_at', ascending: false);
    return rows.map(FanClubTier.fromRow).toList();
  }

  @override
  Future<FanClubTier> createTier({
    required String name,
    String? description,
    required int priceCoinsMonthly,
    int? priceCoinsYearly,
    List<String>? perks,
    String? badgeColor,
  }) async {
    final row = await _client
        .from('fan_club_tiers')
        .insert({
          'creator_id': _userId,
          'name': name,
          'description': description,
          'price_coins_monthly': priceCoinsMonthly,
          'price_coins_yearly': priceCoinsYearly,
          'perks': perks ?? [],
          'badge_color': badgeColor ?? '#F5A623',
        })
        .select()
        .single();
    return FanClubTier.fromRow(row);
  }

  @override
  Future<void> updateTier(
    String tierId, {
    String? name,
    String? description,
    int? priceCoinsMonthly,
    int? priceCoinsYearly,
    List<String>? perks,
    String? badgeColor,
    bool? isActive,
  }) async {
    final updates = <String, dynamic>{};
    if (name != null) updates['name'] = name;
    if (description != null) updates['description'] = description;
    if (priceCoinsMonthly != null) {
      updates['price_coins_monthly'] = priceCoinsMonthly;
    }
    if (priceCoinsYearly != null) updates['price_coins_yearly'] = priceCoinsYearly;
    if (perks != null) updates['perks'] = perks;
    if (badgeColor != null) updates['badge_color'] = badgeColor;
    if (isActive != null) updates['is_active'] = isActive;
    updates['updated_at'] = DateTime.now().toUtc().toIso8601String();
    if (updates.isEmpty) return;
    await _client.from('fan_club_tiers').update(updates).eq('id', tierId);
  }

  @override
  Future<void> deleteTier(String tierId) async {
    await _client.from('fan_club_tiers').delete().eq('id', tierId);
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Memberships Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<void> joinTier(String tierId) async {
    // The debit is atomic and the 70/30 creator split happens server-side,
    // so membership and payment can never drift apart.
    final result = await _client.rpc(
      'join_fan_club',
      params: {'p_tier_id': tierId},
    );
    final map = result is Map<String, dynamic>
        ? result
        : (result as Map?)?.cast<String, dynamic>() ?? const {};
    if (map['ok'] != true) {
      throw FanClubJoinException(
        switch (map['reason']) {
          'insufficient_coins' => 'You do not have enough coins for this tier.',
          'tier_inactive' => 'This tier is no longer available.',
          'tier_missing' => 'This tier no longer exists.',
          'cannot_join_own' => 'You cannot join your own fan club.',
          _ => 'Could not join this fan club.',
        },
      );
    }
  }

  @override
  Future<void> cancelMembership(String membershipId) async {
    // Server-side so the tier's `member_count` can be decremented even
    // though the caller is the member, not the tier owner (RLS would block
    // a direct client update).
    final result = await _client.rpc(
      'cancel_fan_club_membership',
      params: {'p_membership_id': membershipId},
    );
    final map = result is Map<String, dynamic>
        ? result
        : (result as Map?)?.cast<String, dynamic>() ?? const {};
    if (map['ok'] != true) {
      throw const FanClubJoinException('Could not cancel this membership.');
    }
  }

  @override
  Future<List<FanClubMember>> getMembers(String tierId) async {
    final rows = await _client
        .from('fan_club_members')
        .select()
        .eq('tier_id', tierId)
        .eq('status', 'active')
        .order('joined_at', ascending: false);

    // Fetch tier info.
    final tierRow = await _client
        .from('fan_club_tiers')
        .select()
        .eq('id', tierId)
        .maybeSingle();
    final tier = tierRow != null ? FanClubTier.fromRow(tierRow) : null;

    // Batch-fetch member profiles.
    final memberIds = rows
        .map((r) => r['user_id'] as String)
        .toSet()
        .toList();
    final profiles = memberIds.isNotEmpty
        ? await _client
            .from('profiles')
            .select('id,display_name,avatar_url')
            .inFilter('id', memberIds)
        : <Map<String, dynamic>>[];
    final profileMap = <String, Map<String, dynamic>>{
      for (final p in profiles) p['id'] as String: p,
    };

    return rows.map((row) {
      final uid = row['user_id'] as String;
      final profile = profileMap[uid];
      return FanClubMember.fromRow(
        row,
        tier: tier,
        memberName: profile?['display_name'] as String?,
        memberAvatar: profile?['avatar_url'] as String?,
      );
    }).toList();
  }

  @override
  Future<List<FanClubMember>> getMyMemberships() async {
    final rows = await _client
        .from('fan_club_members')
        .select()
        .eq('user_id', _userId)
        .eq('status', 'active')
        .order('joined_at', ascending: false);

    final memberships = <FanClubMember>[];
    for (final row in rows) {
      final tierId = row['tier_id'] as String;
      final tierRow = await _client
          .from('fan_club_tiers')
          .select()
          .eq('id', tierId)
          .maybeSingle();
      memberships.add(FanClubMember.fromRow(
        row,
        tier: tierRow != null ? FanClubTier.fromRow(tierRow) : null,
      ));
    }
    return memberships;
  }

  @override
  Future<bool> isMember(String userId, String creatorId) async {
    // Get all tier IDs for this creator.
    final tiers = await _client
        .from('fan_club_tiers')
        .select('id')
        .eq('creator_id', creatorId);
    if (tiers.isEmpty) return false;

    final tierIds = tiers.map((t) => t['id'] as String).toList();
    final rows = await _client
        .from('fan_club_members')
        .select('id')
        .eq('user_id', userId)
        .inFilter('tier_id', tierIds)
        .eq('status', 'active')
        .limit(1);
    return rows.isNotEmpty;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Posts Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<FanClubPost>> getPosts(String creatorId) async {
    final rows = await _client
        .from('fan_club_posts')
        .select()
        .eq('creator_id', creatorId)
        .order('is_pinned', ascending: false)
        .order('created_at', ascending: false);

    // Batch-fetch tier info for posts that require a tier.
    final tierIds = rows
        .map((r) => r['required_tier_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final tierMap = <String, FanClubTier>{};
    if (tierIds.isNotEmpty) {
      final tierRows = await _client
          .from('fan_club_tiers')
          .select()
          .inFilter('id', tierIds);
      for (final t in tierRows) {
        tierMap[t['id'] as String] = FanClubTier.fromRow(t);
      }
    }

    return rows.map((row) {
      final tierId = row['required_tier_id'] as String?;
      return FanClubPost.fromRow(
        row,
        tier: tierId != null ? tierMap[tierId] : null,
      );
    }).toList();
  }

  @override
  Future<FanClubPost> createPost(
    String creatorId,
    String title,
    String body, {
    String? tierId,
    String? attachmentUrl,
  }) async {
    final row = await _client
        .from('fan_club_posts')
        .insert({
          'creator_id': creatorId,
          'required_tier_id': tierId,
          'title': title,
          'body': body,
          'attachment_url': attachmentUrl,
        })
        .select()
        .single();

    FanClubTier? tier;
    if (tierId != null) {
      final tierRow = await _client
          .from('fan_club_tiers')
          .select()
          .eq('id', tierId)
          .maybeSingle();
      if (tierRow != null) tier = FanClubTier.fromRow(tierRow);
    }

    return FanClubPost.fromRow(row, tier: tier);
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod provider Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final fanClubRepositoryProvider = Provider<FanClubRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseFanClubRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
