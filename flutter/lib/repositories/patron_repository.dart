import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â
// Patron Program Ã¢â‚¬â€ models & repository
//
// Recurring fan funding (Patreon-style) built into the app.  Creators define
// tiers with a coin cost and billing interval; listeners subscribe and are
// charged each cycle.
// Ã¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢ÂÃ¢â€¢Â

// Ã¢â€â‚¬Ã¢â€â‚¬ Models Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class PatronTier {
  const PatronTier({
    required this.id,
    required this.creatorId,
    required this.name,
    this.description,
    required this.amountCoins,
    required this.intervalMonths,
    this.perks = const [],
    this.isActive = true,
    this.patronCount = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String creatorId;
  final String name;
  final String? description;
  final int amountCoins;
  final int intervalMonths;
  final List<String> perks;
  final bool isActive;
  final int patronCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory PatronTier.fromRow(Map<String, dynamic> row) {
    final rawPerks = row['perks'];
    final perks = rawPerks is List
        ? rawPerks.map((e) => e.toString()).toList()
        : <String>[];
    return PatronTier(
      id: row['id'] as String,
      creatorId: row['creator_id'] as String,
      name: row['name'] as String,
      description: row['description'] as String?,
      amountCoins: (row['amount_coins'] as num).toInt(),
      intervalMonths: (row['interval_months'] as num).toInt(),
      perks: perks,
      isActive: row['is_active'] as bool? ?? true,
      patronCount: (row['patron_count'] as num?)?.toInt() ?? 0,
      createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
      updatedAt: _parseDate(row['updated_at']) ?? DateTime.now(),
    );
  }

  static DateTime? _parseDate(Object? v) {
    if (v is DateTime) return v.toLocal();
    if (v is String) return DateTime.tryParse(v)?.toLocal();
    return null;
  }

  String get intervalLabel {
    if (intervalMonths == 1) return 'Monthly';
    if (intervalMonths == 3) return 'Quarterly';
    if (intervalMonths == 6) return 'Semi-annual';
    return 'Every $intervalMonths months';
  }
}

class PatronSubscription {
  const PatronSubscription({
    required this.id,
    required this.patronId,
    required this.tierId,
    required this.status,
    required this.startedAt,
    required this.nextBillingAt,
    this.cancelledAt,
    required this.createdAt,
    this.tier,
    this.patronName,
    this.patronAvatar,
  });

  final String id;
  final String patronId;
  final String tierId;
  final String status;
  final DateTime startedAt;
  final DateTime nextBillingAt;
  final DateTime? cancelledAt;
  final DateTime createdAt;
  final PatronTier? tier;
  final String? patronName;
  final String? patronAvatar;

  factory PatronSubscription.fromRow(
    Map<String, dynamic> row, {
    PatronTier? tier,
    String? patronName,
    String? patronAvatar,
  }) {
    return PatronSubscription(
      id: row['id'] as String,
      patronId: row['patron_id'] as String,
      tierId: row['tier_id'] as String,
      status: row['status'] as String? ?? 'active',
      startedAt: _parseDate(row['started_at']) ?? DateTime.now(),
      nextBillingAt: _parseDate(row['next_billing_at']) ?? DateTime.now(),
      cancelledAt: _parseDate(row['cancelled_at']),
      createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
      tier: tier,
      patronName: patronName,
      patronAvatar: patronAvatar,
    );
  }

  static DateTime? _parseDate(Object? v) {
    if (v is DateTime) return v.toLocal();
    if (v is String) return DateTime.tryParse(v)?.toLocal();
    return null;
  }

  bool get isActive => status == 'active';
}

class PatronTransaction {
  const PatronTransaction({
    required this.id,
    required this.subscriptionId,
    required this.amountCoins,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String subscriptionId;
  final int amountCoins;
  final String status;
  final DateTime createdAt;

  factory PatronTransaction.fromRow(Map<String, dynamic> row) {
    return PatronTransaction(
      id: row['id'] as String,
      subscriptionId: row['subscription_id'] as String,
      amountCoins: (row['amount_coins'] as num).toInt(),
      status: row['status'] as String? ?? 'completed',
      createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
    );
  }

  static DateTime? _parseDate(Object? v) {
    if (v is DateTime) return v.toLocal();
    if (v is String) return DateTime.tryParse(v)?.toLocal();
    return null;
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Abstract interface Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

abstract class PatronRepository {
  /// Public read: active tiers for a creator (listener view).
  Future<List<PatronTier>> getCreatorTiers(String creatorId);

  /// Creator managing their own tiers (includes inactive).
  Future<List<PatronTier>> getMyTiers();

  /// Create a new tier.
  Future<PatronTier> createTier({
    required String name,
    String? description,
    required int amountCoins,
    int intervalMonths = 1,
    List<String>? perks,
  });

  /// Update an existing tier.
  Future<void> updateTier(
    String tierId, {
    String? name,
    String? description,
    int? amountCoins,
    int? intervalMonths,
    List<String>? perks,
    bool? isActive,
  });

  /// Delete a tier (cascades to subscriptions).
  Future<void> deleteTier(String tierId);

  /// Subscribe the current user to a tier.
  Future<PatronSubscription> subscribe(String tierId);

  /// Cancel a subscription (soft-delete, status Ã¢â€ â€™ cancelled).
  Future<void> cancelSubscription(String subscriptionId);

  /// Pause a subscription.
  Future<void> pauseSubscription(String subscriptionId);

  /// Resume a paused subscription.
  Future<void> resumeSubscription(String subscriptionId);

  /// The current user's active subscriptions.
  Future<List<PatronSubscription>> getMySubscriptions();

  /// A creator's patrons (all active subscriptions across their tiers).
  Future<List<PatronSubscription>> getCreatorPatrons(String creatorId);

  /// Total patron count for a creator.
  Future<int> getCreatorPatronCount(String creatorId);

  /// Monthly patron earnings for a creator.
  Future<int> getCreatorPatronEarnings(String creatorId);
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class SupabasePatronRepository implements PatronRepository {
  SupabasePatronRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('PatronRepository requires a signed-in user.');
    }
    return user.id;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Tiers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<PatronTier>> getCreatorTiers(String creatorId) async {
    final rows = await _client
        .from('patron_tiers')
        .select()
        .eq('creator_id', creatorId)
        .eq('is_active', true)
        .order('amount_coins', ascending: true);
    return rows.map(PatronTier.fromRow).toList();
  }

  @override
  Future<List<PatronTier>> getMyTiers() async {
    final rows = await _client
        .from('patron_tiers')
        .select()
        .eq('creator_id', _userId)
        .order('created_at', ascending: false);
    return rows.map(PatronTier.fromRow).toList();
  }

  @override
  Future<PatronTier> createTier({
    required String name,
    String? description,
    required int amountCoins,
    int intervalMonths = 1,
    List<String>? perks,
  }) async {
    final row = await _client
        .from('patron_tiers')
        .insert({
          'creator_id': _userId,
          'name': name,
          'description': description,
          'amount_coins': amountCoins,
          'interval_months': intervalMonths,
          'perks': perks ?? [],
        })
        .select()
        .single();
    return PatronTier.fromRow(row);
  }

  @override
  Future<void> updateTier(
    String tierId, {
    String? name,
    String? description,
    int? amountCoins,
    int? intervalMonths,
    List<String>? perks,
    bool? isActive,
  }) async {
    final updates = <String, dynamic>{};
    if (name != null) updates['name'] = name;
    if (description != null) updates['description'] = description;
    if (amountCoins != null) updates['amount_coins'] = amountCoins;
    if (intervalMonths != null) updates['interval_months'] = intervalMonths;
    if (perks != null) updates['perks'] = perks;
    if (isActive != null) updates['is_active'] = isActive;
    updates['updated_at'] = DateTime.now().toUtc().toIso8601String();
    if (updates.isEmpty) return;
    await _client.from('patron_tiers').update(updates).eq('id', tierId);
  }

  @override
  Future<void> deleteTier(String tierId) async {
    await _client.from('patron_tiers').delete().eq('id', tierId);
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Subscriptions Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<PatronSubscription> subscribe(String tierId) async {
    final tier = await _client
        .from('patron_tiers')
        .select()
        .eq('id', tierId)
        .single();

    final intervalMonths = (tier['interval_months'] as num?)?.toInt() ?? 1;
    final nextBilling = DateTime.now().toUtc().add(
          Duration(days: intervalMonths * 30),
        );

    final row = await _client
        .from('patron_subscriptions')
        .insert({
          'patron_id': _userId,
          'tier_id': tierId,
          'next_billing_at': nextBilling.toIso8601String(),
        })
        .select()
        .single();

    // Increment patron count on the tier.
    await _client.rpc('increment_patron_count', params: {
      'p_tier_id': tierId,
    }).catchError((_) {
      // Fallback: direct update if RPC not deployed.
      _client.from('patron_tiers').update({
        'patron_count': (tier['patron_count'] as num?)?.toInt() ?? 0 + 1,
      }).eq('id', tierId);
    });

    // Record the initial transaction.
    await _client.from('patron_transactions').insert({
      'subscription_id': row['id'] as String,
      'amount_coins': (tier['amount_coins'] as num).toInt(),
    });

    return PatronSubscription.fromRow(row);
  }

  @override
  Future<void> cancelSubscription(String subscriptionId) async {
    await _client
        .from('patron_subscriptions')
        .update({
          'status': 'cancelled',
          'cancelled_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', subscriptionId);

    // Decrement patron count on the tier.
    final sub = await _client
        .from('patron_subscriptions')
        .select('tier_id')
        .eq('id', subscriptionId)
        .single();
    final tierId = sub['tier_id'] as String;
    final tier = await _client
        .from('patron_tiers')
        .select('patron_count')
        .eq('id', tierId)
        .single();
    final current = (tier['patron_count'] as num?)?.toInt() ?? 0;
    if (current > 0) {
      await _client
          .from('patron_tiers')
          .update({'patron_count': current - 1}).eq('id', tierId);
    }
  }

  @override
  Future<void> pauseSubscription(String subscriptionId) async {
    await _client
        .from('patron_subscriptions')
        .update({'status': 'paused'}).eq('id', subscriptionId);
  }

  @override
  Future<void> resumeSubscription(String subscriptionId) async {
    final sub = await _client
        .from('patron_subscriptions')
        .select('tier_id')
        .eq('id', subscriptionId)
        .single();
    final tierId = sub['tier_id'] as String;
    final tier = await _client
        .from('patron_tiers')
        .select('interval_months')
        .eq('id', tierId)
        .single();
    final intervalMonths = (tier['interval_months'] as num?)?.toInt() ?? 1;
    final nextBilling = DateTime.now().toUtc().add(
          Duration(days: intervalMonths * 30),
        );
    await _client
        .from('patron_subscriptions')
        .update({
          'status': 'active',
          'next_billing_at': nextBilling.toIso8601String(),
        })
        .eq('id', subscriptionId);
  }

  @override
  Future<List<PatronSubscription>> getMySubscriptions() async {
    final rows = await _client
        .from('patron_subscriptions')
        .select()
        .eq('patron_id', _userId)
        .order('created_at', ascending: false);
    final subs = <PatronSubscription>[];
    for (final row in rows) {
      final tierId = row['tier_id'] as String;
      final tierRow = await _client
          .from('patron_tiers')
          .select()
          .eq('id', tierId)
          .maybeSingle();
      subs.add(PatronSubscription.fromRow(
        row,
        tier: tierRow != null ? PatronTier.fromRow(tierRow) : null,
      ));
    }
    return subs;
  }

  @override
  Future<List<PatronSubscription>> getCreatorPatrons(String creatorId) async {
    // Get all tiers for this creator.
    final tiers = await _client
        .from('patron_tiers')
        .select('id')
        .eq('creator_id', creatorId);
    if (tiers.isEmpty) return const [];

    final tierIds = tiers.map((t) => t['id'] as String).toList();
    final rows = await _client
        .from('patron_subscriptions')
        .select()
        .inFilter('tier_id', tierIds)
        .order('created_at', ascending: false);

    // Batch-fetch tier + patron profile data.
    final tierMap = <String, PatronTier>{
      for (final t in tiers)
        t['id'] as String: PatronTier.fromRow(t),
    };

    final patronIds = rows
        .map((r) => r['patron_id'] as String)
        .toSet()
        .toList();
    final profiles = patronIds.isNotEmpty
        ? await _client
            .from('profiles')
            .select('id,display_name,avatar_url')
            .inFilter('id', patronIds)
        : <Map<String, dynamic>>[];
    final profileMap = <String, Map<String, dynamic>>{
      for (final p in profiles) p['id'] as String: p,
    };

    return rows.map((row) {
      final patronId = row['patron_id'] as String;
      final profile = profileMap[patronId];
      return PatronSubscription.fromRow(
        row,
        tier: tierMap[row['tier_id'] as String],
        patronName: profile?['display_name'] as String?,
        patronAvatar: profile?['avatar_url'] as String?,
      );
    }).toList();
  }

  @override
  Future<int> getCreatorPatronCount(String creatorId) async {
    final tiers = await _client
        .from('patron_tiers')
        .select('patron_count')
        .eq('creator_id', creatorId);
    return tiers.fold<int>(
      0,
      (sum, t) => sum + ((t['patron_count'] as num?)?.toInt() ?? 0),
    );
  }

  @override
  Future<int> getCreatorPatronEarnings(String creatorId) async {
    final tiers = await _client
        .from('patron_tiers')
        .select('id,amount_coins')
        .eq('creator_id', creatorId)
        .eq('is_active', true);
    if (tiers.isEmpty) return 0;

    final tierMap = <String, int>{
      for (final t in tiers)
        t['id'] as String: (t['amount_coins'] as num).toInt(),
    };
    final tierIds = tierMap.keys.toList();

    final rows = await _client
        .from('patron_subscriptions')
        .select('tier_id')
        .inFilter('tier_id', tierIds)
        .eq('status', 'active');

    return rows.fold<int>(
      0,
      (sum, r) => sum + (tierMap[r['tier_id'] as String] ?? 0),
    );
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod provider Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final patronRepositoryProvider = Provider<PatronRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabasePatronRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
