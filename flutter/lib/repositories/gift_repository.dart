import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/theme/app_colors.dart';
import '../features/live/gift_data.dart';
import 'podcast_repository.dart' show photoIdFromUrl;

// ═══════════════════════════════════════════════════════════════════
// Gift repository — abstract interface + mock implementation.
//
// Supabase Realtime-ready: [giftStream] will be backed by a Realtime
// channel broadcasting new gift events; [sendGift] will insert into
// a `live_gifts` table. The event shape maps 1:1.
// ═══════════════════════════════════════════════════════════════════

abstract class GiftRepository {
  /// Current coin balance for the user.
  Future<int> getBalance();

  /// Full gift catalog.
  Future<List<Gift>> getGiftCatalog();

  /// Gifts filtered by category.
  Future<List<Gift>> getGiftsByCategory(GiftCategory category);

  /// Search gifts by name.
  Future<List<Gift>> searchGifts(String query);

  /// Recently sent gifts by the user.
  Future<List<RecentGift>> getRecentGifts();

  /// Pinned gifts (host favorites).
  Future<List<PinnedGift>> getPinnedGifts();

  /// Top supporters in the room.
  Future<List<TopSupporter>> getTopSupporters(int roomId);

  /// Gift streaks for the room.
  Future<List<GiftStreak>> getGiftStreaks(int roomId);

  /// Combo bundles available.
  Future<List<GiftBundle>> getGiftBundles();

  /// Send a gift. Returns the result with updated balance and any bonuses.
  Future<GiftSendResult> sendGift({
    required int roomId,
    required String giftId,
    required String recipientId,
    int quantity = 1,
  });

  /// Stream of gifts sent in the room (for real-time overlay).
  Stream<List<GiftEvent>> giftStream(int roomId);
}

/// A gift event broadcast via the stream.
class GiftEvent {
  const GiftEvent({
    required this.id,
    required this.gift,
    required this.senderName,
    required this.senderAvatar,
    required this.recipientName,
    required this.quantity,
    required this.timestamp,
    this.senderId,
    this.streakDays,
    this.comboMultiplier,
  });

  final String id;
  final Gift gift;
  final String senderName;
  final String senderAvatar;
  final String recipientName;
  final int quantity;
  final DateTime timestamp;

  /// Sender's user uuid when known — used to attribute gift counts to
  /// room participants (whose ids are user uuids).
  final String? senderId;
  final int? streakDays;
  final double? comboMultiplier;
}

/// Mock implementation with simulated delays.
class MockGiftRepository implements GiftRepository {
  int _balance = 500;
  final Map<int, StreamController<List<GiftEvent>>> _controllers = {};
  final Map<int, List<GiftEvent>> _recent = {};
  int _seq = 0;

  @override
  Future<int> getBalance() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return _balance;
  }

  @override
  Future<List<Gift>> getGiftCatalog() async {
    await Future.delayed(const Duration(milliseconds: 50));
    return mockGiftCatalog;
  }

  @override
  Future<List<Gift>> getGiftsByCategory(GiftCategory category) async {
    await Future.delayed(const Duration(milliseconds: 30));
    if (category == GiftCategory.popular) {
      return mockGiftCatalog
          .where((g) =>
              g.category == GiftCategory.hearts ||
              g.category == GiftCategory.celebration)
          .toList();
    }
    return mockGiftCatalog.where((g) => g.category == category).toList();
  }

  @override
  Future<List<Gift>> searchGifts(String query) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final q = query.toLowerCase();
    return mockGiftCatalog
        .where((g) => g.name.toLowerCase().contains(q))
        .toList();
  }

  @override
  Future<List<RecentGift>> getRecentGifts() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return [
      RecentGift(
        giftId: 'heart',
        giftName: 'Heart',
        icon: mockGiftCatalog.firstWhere((g) => g.id == 'heart').icon,
        color: mockGiftCatalog.firstWhere((g) => g.id == 'heart').color,
        sentAt: DateTime.now().subtract(const Duration(minutes: 5)),
        sentTo: 'Alex Rivera',
      ),
      RecentGift(
        giftId: 'fire',
        giftName: 'Fire',
        icon: mockGiftCatalog.firstWhere((g) => g.id == 'fire').icon,
        color: mockGiftCatalog.firstWhere((g) => g.id == 'fire').color,
        sentAt: DateTime.now().subtract(const Duration(minutes: 12)),
        sentTo: 'Alex Rivera',
      ),
      RecentGift(
        giftId: 'star',
        giftName: 'Star',
        icon: mockGiftCatalog.firstWhere((g) => g.id == 'star').icon,
        color: mockGiftCatalog.firstWhere((g) => g.id == 'star').color,
        sentAt: DateTime.now().subtract(const Duration(hours: 1)),
        sentTo: 'Marcus Reed',
      ),
    ];
  }

  @override
  Future<List<PinnedGift>> getPinnedGifts() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return [
      PinnedGift(
        gift: mockGiftCatalog.firstWhere((g) => g.id == 'heart'),
        pinnedAt: DateTime.now().subtract(const Duration(hours: 2)),
        note: 'Host favorite',
      ),
      PinnedGift(
        gift: mockGiftCatalog.firstWhere((g) => g.id == 'diamond'),
        pinnedAt: DateTime.now().subtract(const Duration(hours: 1)),
        note: 'Premium pick',
      ),
    ];
  }

  @override
  Future<List<TopSupporter>> getTopSupporters(int roomId) async {
    await Future.delayed(const Duration(milliseconds: 40));
    return mockTopSupporters;
  }

  @override
  Future<List<GiftStreak>> getGiftStreaks(int roomId) async {
    await Future.delayed(const Duration(milliseconds: 30));
    return [
      GiftStreak(
        viewerId: 'u1',
        viewerName: 'Marcus Reed',
        viewerAvatar: '1534528741775-53994a69daeb',
        streakDays: 12,
        lastGiftType: 'Heart',
        lastGiftAt: DateTime.now().subtract(const Duration(hours: 3)),
      ),
      GiftStreak(
        viewerId: 'u2',
        viewerName: 'Priya Nair',
        viewerAvatar: '1517841905240-472988babdf9',
        streakDays: 7,
        lastGiftType: 'Fire',
        lastGiftAt: DateTime.now().subtract(const Duration(hours: 6)),
      ),
    ];
  }

  @override
  Future<List<GiftBundle>> getGiftBundles() async {
    await Future.delayed(const Duration(milliseconds: 20));
    return mockGiftBundles;
  }

  @override
  Future<GiftSendResult> sendGift({
    required int roomId,
    required String giftId,
    required String recipientId,
    int quantity = 1,
  }) async {
    await Future.delayed(const Duration(milliseconds: 80));

    final gift = mockGiftCatalog.firstWhere(
      (g) => g.id == giftId,
      orElse: () => mockGiftCatalog.first,
    );

    final totalCost = gift.price * quantity;
    if (_balance < totalCost) {
      return const GiftSendResult(success: false, remainingBalance: 0);
    }

    _balance -= totalCost;

    // Emit a gift event.
    final event = GiftEvent(
      id: 'gift-${_seq++}',
      gift: gift,
      senderName: 'You',
      senderAvatar: '1534528741775-53994a69daeb',
      recipientName: 'Alex Rivera',
      quantity: quantity,
      timestamp: DateTime.now(),
      comboMultiplier: quantity > 1 ? 1.0 + (quantity - 1) * 0.1 : null,
    );

    final list = _recent.putIfAbsent(roomId, () => []);
    list.add(event);
    if (list.length > 20) list.removeAt(0);
    _controllers[roomId]?.add([event]);

    return GiftSendResult(
      success: true,
      remainingBalance: _balance,
      gift: gift,
      comboMultiplier: event.comboMultiplier,
    );
  }

  @override
  Stream<List<GiftEvent>> giftStream(int roomId) {
    return _controllers
        .putIfAbsent(
          roomId,
          () => StreamController<List<GiftEvent>>.broadcast(
            onListen: () {
              final recent = _recent[roomId];
              if (recent != null && recent.isNotEmpty) {
                _controllers[roomId]?.add(List.of(recent));
              }
            },
          ),
        )
        .stream;
  }

  void dispose() {
    for (final c in _controllers.values) {
      c.close();
    }
    _controllers.clear();
  }
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation.
///
/// Reads the gift catalog from `gift_catalog`, balances from the
/// `get_wallet_snapshot` RPC, spending from `gift_transactions`, and sends
/// gifts through the SECURITY DEFINER `send_gift` RPC (which owns the coin
/// math, creator payout split, and transaction records). New gifts in a room
/// are streamed over a Realtime channel on `gift_transactions`.
///
/// Gift catalog rows use UUID ids; the UI model keeps the mock catalog's
/// icon/color/animation mapping by name for visuals only. Prices, categories,
/// and availability are the real database values.
class SupabaseGiftRepository implements GiftRepository {
  SupabaseGiftRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('GiftRepository requires a signed-in user.');
    }
    return user.id;
  }

  /// Visual fallback when a catalog row has no name match in the mock set.
  static const Gift _fallbackGift = Gift(
    id: '',
    name: 'Gift',
    price: 1,
    icon: Icons.card_giftcard_rounded,
    color: AppColors.gold,
    category: GiftCategory.popular,
  );

  List<Gift>? _catalogCache;
  final Map<int, StreamController<List<GiftEvent>>> _controllers = {};
  final Map<int, List<GiftEvent>> _recent = {};
  final Map<int, RealtimeChannel> _channels = {};
  /// Deduplication: set of transaction IDs already emitted locally (from
  /// sendGift). Prevents the Realtime INSERT from double-counting.
  /// Bounded to prevent unbounded memory growth.
  static const int _maxSeenIds = 100;
  final Set<String> _seenIds = {};

  // ── Helpers ─────────────────────────────────────────────────────────

  Future<String?> _roomUuidByPublicId(int publicId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  static GiftCategory _categoryFrom(String? raw) =>
      GiftCategory.values.firstWhere(
        (c) => c.name == raw,
        orElse: () => GiftCategory.popular,
      );

  static GiftAnimationType? _animationFrom(String? raw) => switch (raw) {
        'sparkle' => GiftAnimationType.sparkle,
        'explode' => GiftAnimationType.explode,
        'rainbow' => GiftAnimationType.rainbow,
        'heart_burst' => GiftAnimationType.heartBurst,
        'firework' => GiftAnimationType.firework,
        _ => null,
      };

Gift _giftFromRow(Map<String, dynamic> row) {
    final name = row['Name'] as String? ?? 'Gift';
    // Icons/colors come from the DB `Icon` / `Category` columns — never the
    // mock catalog.
    final icon = _iconFrom(row['Icon'] as String?);
    final color = _colorFrom(row['Category'] as String?);
    final animation = _animationFrom(row['Animation'] as String?);
    return Gift(
      id: row['Id'] as String,
      name: name,
      price: (row['CoinCost'] as num?)?.toInt() ?? 1,
      icon: icon,
      color: color,
      category: _categoryFrom(row['Category'] as String?),
      description: row['Description'] as String? ?? '',
      isAnimated: animation != null,
      animationType: animation,
    );
  }

  /// Maps the seeded material-icon names stored in `gift_catalog.Icon`.
  static IconData _iconFrom(String? name) => switch (name) {
        'favorite_rounded' => Icons.favorite_rounded,
        'local_fire_department_rounded' => Icons.local_fire_department_rounded,
        'auto_awesome_rounded' => Icons.auto_awesome_rounded,
        'palette_rounded' => Icons.palette_rounded,
        'front_hand_rounded' => Icons.front_hand_rounded,
        'celebration_rounded' => Icons.celebration_rounded,
        'emoji_events_rounded' => Icons.emoji_events_rounded,
        'pets_rounded' => Icons.pets_rounded,
        'flutter_dash_rounded' => Icons.flutter_dash_rounded,
        'water_rounded' => Icons.water_rounded,
        'cake_rounded' => Icons.cake_rounded,
        'local_cafe_rounded' => Icons.local_cafe_rounded,
        'icecream_rounded' => Icons.icecream_rounded,
        'star_rounded' => Icons.star_rounded,
        'thumb_up_alt_rounded' => Icons.thumb_up_alt_rounded,
        'whatshot_rounded' => Icons.whatshot_rounded,
        'diamond_rounded' => Icons.diamond_rounded,
        'rocket_launch_rounded' => Icons.rocket_launch_rounded,
        'workspace_premium_rounded' => Icons.workspace_premium_rounded,
        _ => Icons.card_giftcard_rounded,
      };

  static Color _colorFrom(String? category) => switch (category) {
        'hearts' => AppColors.coral,
        'celebration' => AppColors.gold,
        'animals' => AppColors.eco,
        'food' => AppColors.rose,
        'premium' => AppColors.violet,
        _ => AppColors.sky,
      };

  Future<List<Gift>> _fetchCatalog() async {
    final rows = await _client
        .from('gift_catalog')
        .select('"Id","Name","Description","Icon","Animation","CoinCost","Category","Rarity"')
        .eq('Status', 'active')
        .order('"CoinCost"', ascending: true);
    return rows.map(_giftFromRow).toList();
  }

  Future<Gift> _giftById(String giftId) async {
    final catalog = _catalogCache ??= await _fetchCatalog();
    return catalog.firstWhere(
      (g) => g.id == giftId,
      orElse: () => _fallbackGift,
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is DateTime) return value.toLocal();
    if (value is String) return DateTime.tryParse(value)?.toLocal();
    return null;
  }

  // ── Balance / catalog ──────────────────────────────────────────────

  @override
  Future<int> getBalance() async {
    final result = await _client.rpc('get_wallet_snapshot');
    if (result is Map) {
      return (result['coins'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  @override
  Future<List<Gift>> getGiftCatalog() async => _fetchCatalog();

  @override
  Future<List<Gift>> getGiftsByCategory(GiftCategory category) async {
    final catalog = await _fetchCatalog();
    return catalog.where((g) => g.category == category).toList();
  }

  @override
  Future<List<Gift>> searchGifts(String query) async {
    final catalog = await _fetchCatalog();
    final q = query.toLowerCase();
    return catalog
        .where((g) => g.name.toLowerCase().contains(q))
        .toList();
  }

  // ── Recent / pinned ────────────────────────────────────────────────

  @override
  Future<List<RecentGift>> getRecentGifts() async {
    final rows = await _client
        .from('gift_transactions')
        .select('"GiftId","RoomId","CreatedAt"')
        .eq('FromUserId', _userId)
        .order('"CreatedAt"', ascending: false)
        .limit(20);
    if (rows.isEmpty) return const [];

    // Resolve room titles + gift visuals in two batched queries (no N+1).
    final roomIds = rows.map((r) => r['RoomId'] as String).toSet().toList();
    final rooms = <String, String>{};
    if (roomIds.isNotEmpty) {
      final roomRows = await _client
          .from('live_audio_rooms')
          .select('"Id","Title"')
          .inFilter('Id', roomIds);
      for (final r in roomRows) {
        rooms[r['Id'] as String] = r['Title'] as String? ?? 'Live room';
      }
    }

    // Resolve gift visuals from the DB catalog in one batched fetch (reuses
    // the in-flight cache so the loadCatalog path doesn't double-query).
    final catalog = _catalogCache ??= await _fetchCatalog();
    final giftsById = {for (final g in catalog) g.id: g};
    return rows.map((row) {
      final giftId = row['GiftId'] as String? ?? '';
      final gift = giftsById[giftId] ?? _fallbackGift;
      return RecentGift(
        giftId: giftId,
        giftName: gift.name,
        icon: gift.icon,
        color: gift.color,
        sentAt: _parseDate(row['CreatedAt']) ?? DateTime.now(),
        sentTo: rooms[row['RoomId'] as String? ?? ''] ?? 'Live room',
      );
    }).toList();
  }

  @override
  Future<List<PinnedGift>> getPinnedGifts() async {
    // No pinned-gift table yet: surface the catalog's premium picks.
    final catalog = await _fetchCatalog();
    return catalog
        .where((g) => g.price >= 50)
        .take(4)
        .map((g) => PinnedGift(
              gift: g,
              pinnedAt: DateTime.now(),
              note: 'Premium pick',
            ))
        .toList();
  }

  // ── Room supporters / streaks ──────────────────────────────────────

  @override
  Future<List<TopSupporter>> getTopSupporters(int roomId) async {
    final roomUuid = await _roomUuidByPublicId(roomId);
    if (roomUuid == null) return const [];
    final rows = await _client
        .from('gift_transactions')
        .select('"FromUserId","CoinCost","CreatedAt"')
        .eq('RoomId', roomUuid)
        .limit(500);
    return _buildSupporters(rows);
  }

  Future<List<TopSupporter>> _buildSupporters(List<Map<String, dynamic>> rows) async {
    final totals = <String, ({int coins, int count})>{};
    for (final r in rows) {
      final userId = r['FromUserId'] as String?;
      if (userId == null) continue;
      final current = totals[userId] ?? (coins: 0, count: 0);
      totals[userId] = (
        coins: current.coins + ((r['CoinCost'] as num?)?.toInt() ?? 0),
        count: current.count + 1,
      );
    }
    if (totals.isEmpty) return const [];

    final ids = totals.keys.toList();
    // `profiles` is public-read; `users` RLS is owner-only.
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,avatar_url')
        .inFilter('id', ids);
    final users = <String, Map<String, dynamic>>{
      for (final u in profileRows) u['id'] as String: u,
    };

    final ranked = ids.toList()..sort((a, b) => totals[b]!.coins.compareTo(totals[a]!.coins));
    return List.generate(ranked.length.clamp(0, 5), (i) {
      final userId = ranked[i];
      final u = users[userId];
      return TopSupporter(
        userId: userId,
        userName: u?['display_name'] as String? ?? 'Supporter',
        userAvatar: photoIdFromUrl(u?['avatar_url'] as String? ?? ''),
        totalCoins: totals[userId]!.coins,
        giftCount: totals[userId]!.count,
        rank: i + 1,
      );
    });
  }

  @override
  Future<List<GiftStreak>> getGiftStreaks(int roomId) async {
    final roomUuid = await _roomUuidByPublicId(roomId);
    if (roomUuid == null) return const [];
    final rows = await _client
        .from('gift_transactions')
        .select('"FromUserId","GiftId","CreatedAt"')
        .eq('RoomId', roomUuid)
        .limit(500);
    if (rows.isEmpty) return const [];

    final byUser = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      final userId = r['FromUserId'] as String?;
      if (userId == null) continue;
      byUser.putIfAbsent(userId, () => []).add(r);
    }

    final ids = byUser.keys.toList();
    // `profiles` is public-read; `users` RLS is owner-only.
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,avatar_url')
        .inFilter('id', ids);
    final users = <String, Map<String, dynamic>>{
      for (final u in profileRows) u['id'] as String: u,
    };

    return byUser.entries.map((entry) {
      final gifts = entry.value;
      final days = gifts
          .map((r) {
            final d = _parseDate(r['CreatedAt']);
            return d == null ? null : DateTime(d.year, d.month, d.day);
          })
          .whereType<DateTime>()
          .toSet();
      gifts.sort((a, b) {
        final da = _parseDate(a['CreatedAt']) ?? DateTime(1970);
        final db = _parseDate(b['CreatedAt']) ?? DateTime(1970);
        return db.compareTo(da);
      });
      final last = gifts.first;
      final u = users[entry.key];
      return GiftStreak(
        viewerId: entry.key,
        viewerName: u?['display_name'] as String? ?? 'Supporter',
        viewerAvatar: photoIdFromUrl(u?['avatar_url'] as String? ?? ''),
        streakDays: days.length,
        lastGiftType: (last['GiftId'] as String?) ?? 'Gift',
        lastGiftAt: _parseDate(last['CreatedAt']) ?? DateTime.now(),
      );
    }).toList();
  }

  @override
  Future<List<GiftBundle>> getGiftBundles() async => const [];

  // ── Send ───────────────────────────────────────────────────────────

  @override
  Future<GiftSendResult> sendGift({
    required int roomId,
    required String giftId,
    required String recipientId,
    int quantity = 1,
  }) async {
    final roomUuid = await _roomUuidByPublicId(roomId);
    if (roomUuid == null) {
      return GiftSendResult(success: false, remainingBalance: await getBalance());
    }

    final result = await _client.rpc('send_gift', params: {
      'p_room_id': roomUuid,
      'p_gift_id': giftId,
      'p_quantity': quantity,
    });

    if (result is Map && (result['ok'] as bool? ?? false)) {
      final remaining = (result['remaining_balance'] as num?)?.toInt() ?? 0;
      final gift = await _giftById(giftId);

      final event = GiftEvent(
        id: 'gift-${DateTime.now().microsecondsSinceEpoch}',
        gift: gift,
        senderName: 'You',
        senderAvatar: '',
        recipientName: 'Host',
        quantity: quantity,
        timestamp: DateTime.now(),
        comboMultiplier: quantity > 1 ? 1.0 + (quantity - 1) * 0.1 : null,
      );
      // Track the local event so the Realtime INSERT doesn't double-count.
      _seenIds.add(event.id);
      // Bound the set to prevent unbounded growth in long sessions.
      if (_seenIds.length > _maxSeenIds) {
        // FIFO eviction: remove the oldest half to avoid clearing everything
        // at once (a full clear would briefly allow duplicate processing).
        final toRemove = _seenIds.take(_seenIds.length ~/ 2).toList();
        _seenIds.removeAll(toRemove);
      }
      final list = _recent.putIfAbsent(roomId, () => []);
      list.add(event);
      if (list.length > 20) list.removeAt(0);
      _controllers[roomId]?.add([event]);

      return GiftSendResult(
        success: true,
        remainingBalance: remaining,
        gift: gift,
        comboMultiplier: event.comboMultiplier,
      );
    }

    return GiftSendResult(success: false, remainingBalance: await getBalance());
  }

  // ── Realtime stream ────────────────────────────────────────────────

  @override
  Stream<List<GiftEvent>> giftStream(int roomId) {
    return _controllers
        .putIfAbsent(
          roomId,
          () => StreamController<List<GiftEvent>>.broadcast(
            onListen: () => _subscribe(roomId),
          ),
        )
        .stream;
  }

  Future<void> _subscribe(int roomId) async {
    if (_channels.containsKey(roomId)) return;
    final roomUuid = await _roomUuidByPublicId(roomId);
    if (roomUuid == null) return;
    final channel = _client
        .channel('live-gifts:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'gift_transactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: roomUuid,
          ),
          callback: (payload) async {
            final event = await _eventFromRow(payload.newRecord);
            if (event == null) return;
            // Skip if this event was already emitted locally (sendGift).
            if (_seenIds.contains(event.id)) {
              _seenIds.remove(event.id);
              return;
            }
            final list = _recent.putIfAbsent(roomId, () => []);
            list.add(event);
            if (list.length > 20) list.removeAt(0);
            _controllers[roomId]?.add([event]);
          },
        )
        .subscribe();
    _channels[roomId] = channel;
  }

  Future<GiftEvent?> _eventFromRow(Map<String, dynamic> row) async {
    final giftId = row['GiftId'] as String?;
    if (giftId == null) return null;
    final gift = await _giftById(giftId);
    final fromUserId = row['FromUserId'] as String?;
    var senderName = 'Someone';
    var senderAvatar = '';
    if (fromUserId != null && fromUserId != _userId) {
      // `profiles` is public-read; `users` RLS is owner-only.
      final p = await _client
          .from('profiles')
          .select('display_name,avatar_url')
          .eq('id', fromUserId)
          .maybeSingle();
      senderName = p?['display_name'] as String? ?? 'Someone';
      senderAvatar = photoIdFromUrl(p?['avatar_url'] as String? ?? '');
    } else {
      senderName = 'You';
    }
    return GiftEvent(
      id: row['Id'] as String? ?? '',
      gift: gift,
      senderName: senderName,
      senderAvatar: senderAvatar,
      senderId: fromUserId,
      recipientName: 'Host',
      quantity: 1,
      timestamp: _parseDate(row['CreatedAt']) ?? DateTime.now(),
    );
  }

  void dispose() {
    for (final c in _controllers.values) {
      c.close();
    }
    _controllers.clear();
    for (final ch in _channels.values) {
      _client.removeChannel(ch);
    }
    _channels.clear();
    _seenIds.clear();
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final giftRepositoryProvider = Provider<GiftRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    final repo = SupabaseGiftRepository(client: client);
    ref.onDispose(repo.dispose);
    return repo;
  }
  if (!SupabaseConfig.isConfigured) {
    final repo = MockGiftRepository();
    ref.onDispose(repo.dispose);
    return repo;
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
