import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/theme/app_colors.dart';
import '../features/live/gift_data.dart';
import 'podcast_repository.dart' show photoIdFromUrl;

abstract class GiftRepository {
  Future<int> getBalance();
  Future<List<Gift>> getGiftCatalog();
  Future<List<Gift>> getGiftsByCategory(GiftCategory category);
  Future<List<Gift>> searchGifts(String query);
  Future<List<RecentGift>> getRecentGifts();
  Future<List<PinnedGift>> getPinnedGifts();
  Future<List<TopSupporter>> getTopSupporters(int roomId);
  Future<List<GiftStreak>> getGiftStreaks(int roomId);
  Future<List<GiftBundle>> getGiftBundles();
  Future<GiftSendResult> sendGift({required int roomId, required String giftId, required String recipientId, int quantity = 1});
  Stream<List<GiftEvent>> giftStream(int roomId);
}

class GiftEvent {
  const GiftEvent({required this.id, required this.gift, required this.senderName, required this.senderAvatar, required this.recipientName, required this.quantity, required this.timestamp, this.senderId, this.streakDays, this.comboMultiplier});
  final String id; final Gift gift; final String senderName; final String senderAvatar; final String recipientName; final int quantity; final DateTime timestamp; final String? senderId; final int? streakDays; final double? comboMultiplier;
}

class SupabaseGiftRepository implements GiftRepository {
  SupabaseGiftRepository({SupabaseClient? client}) : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;
  List<Gift>? _catalogCache;
  final Map<int, StreamController<List<GiftEvent>>> _controllers = {};
  final Map<int, List<GiftEvent>> _recent = {};
  final Map<int, RealtimeChannel> _channels = {};

  String get _userId => _client.auth.currentUser?.id ?? (throw StateError('GiftRepository requires a signed-in user.'));
  Future<String?> _roomUuidByPublicId(int id) async { final row = await _client.from('live_audio_rooms').select('"Id"').eq('PublicId', id).maybeSingle(); return row?['Id'] as String?; }
  static GiftCategory _categoryFrom(String? raw) => GiftCategory.values.firstWhere((c) => c.name == raw, orElse: () => GiftCategory.popular);
  static GiftAnimationType? _animationFrom(String? raw) => switch (raw) { 'sparkle' => GiftAnimationType.sparkle, 'explode' => GiftAnimationType.explode, 'rainbow' => GiftAnimationType.rainbow, 'heart_burst' => GiftAnimationType.heartBurst, 'firework' => GiftAnimationType.firework, _ => null };
  static IconData _iconFrom(String? name) => switch (name) { 'favorite_rounded' => Icons.favorite_rounded, 'local_fire_department_rounded' => Icons.local_fire_department_rounded, 'auto_awesome_rounded' => Icons.auto_awesome_rounded, 'palette_rounded' => Icons.palette_rounded, 'front_hand_rounded' => Icons.front_hand_rounded, 'celebration_rounded' => Icons.celebration_rounded, 'emoji_events_rounded' => Icons.emoji_events_rounded, 'pets_rounded' => Icons.pets_rounded, 'flutter_dash_rounded' => Icons.flutter_dash_rounded, 'water_rounded' => Icons.water_rounded, 'cake_rounded' => Icons.cake_rounded, 'local_cafe_rounded' => Icons.local_cafe_rounded, 'icecream_rounded' => Icons.icecream_rounded, 'star_rounded' => Icons.star_rounded, 'thumb_up_alt_rounded' => Icons.thumb_up_alt_rounded, 'whatshot_rounded' => Icons.whatshot_rounded, 'diamond_rounded' => Icons.diamond_rounded, 'rocket_launch_rounded' => Icons.rocket_launch_rounded, 'workspace_premium_rounded' => Icons.workspace_premium_rounded, _ => Icons.card_giftcard_rounded };
  static Color _colorFrom(String? category) => switch (category) { 'hearts' => AppColors.coral, 'celebration' => AppColors.gold, 'animals' => AppColors.eco, 'food' => AppColors.rose, 'premium' => AppColors.violet, _ => AppColors.sky };
  static DateTime? _date(Object? v) => v is DateTime ? v.toLocal() : v is String ? DateTime.tryParse(v)?.toLocal() : null;

  Future<List<Gift>> _fetchCatalog() async {
    final rows = await _client.from('gift_catalog').select('"Id","Name","Description","Icon","Animation","CoinCost","Category","Rarity"').eq('Status', 'active').order('"CoinCost"', ascending: true);
    return rows.map((row) { final animation = _animationFrom(row['Animation'] as String?); return Gift(id: row['Id'] as String, name: row['Name'] as String? ?? 'Gift', price: (row['CoinCost'] as num?)?.toInt() ?? 1, icon: _iconFrom(row['Icon'] as String?), color: _colorFrom(row['Category'] as String?), category: _categoryFrom(row['Category'] as String?), description: row['Description'] as String? ?? '', isAnimated: animation != null, animationType: animation); }).toList();
  }
  Future<Gift> _giftById(String id) async { final catalog = _catalogCache ??= await _fetchCatalog(); return catalog.firstWhere((g) => g.id == id); }
  @override Future<int> getBalance() async { final result = await _client.rpc('get_wallet_snapshot'); return result is Map ? (result['coins'] as num?)?.toInt() ?? 0 : 0; }
  @override Future<List<Gift>> getGiftCatalog() => _fetchCatalog();
  @override Future<List<Gift>> getGiftsByCategory(GiftCategory c) async => (await _fetchCatalog()).where((g) => g.category == c).toList();
  @override Future<List<Gift>> searchGifts(String q) async => (await _fetchCatalog()).where((g) => g.name.toLowerCase().contains(q.toLowerCase())).toList();

  @override Future<List<RecentGift>> getRecentGifts() async {
    final rows = await _client.from('gift_transactions').select('"GiftId","RoomId","CreatedAt"').eq('FromUserId', _userId).order('"CreatedAt"', ascending: false).limit(20);
    final catalog = _catalogCache ??= await _fetchCatalog(); final byId = {for (final g in catalog) g.id: g};
    return rows.map((r) { final g = byId[r['GiftId'] as String? ?? '']; return RecentGift(giftId: g.id, giftName: g.name, icon: g.icon, color: g.color, sentAt: _date(r['CreatedAt']) ?? DateTime.now(), sentTo: 'Live room'); }).toList();
  }
  @override Future<List<PinnedGift>> getPinnedGifts() async => (await _fetchCatalog()).where((g) => g.price >= 50).take(4).map((g) => PinnedGift(gift: g, pinnedAt: DateTime.now(), note: 'Premium pick')).toList();

  @override Future<List<TopSupporter>> getTopSupporters(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId); if (uuid == null) return const [];
    final rows = await _client.from('gift_transactions').select('"FromUserId","CoinCost"').eq('RoomId', uuid).limit(500); final totals = <String, ({int coins, int count})>{};
    for (final r in rows) { final id = r['FromUserId'] as String?; if (id == null) continue; final x = totals[id] ?? (coins: 0, count: 0); totals[id] = (coins: x.coins + ((r['CoinCost'] as num?)?.toInt() ?? 0), count: x.count + 1); }
    if (totals.isEmpty) return const [];
    final profiles = await _client.from('profiles').select('id,display_name,avatar_url').inFilter('id', totals.keys.toList()); final byId = {for (final p in profiles) p['id'] as String: p}; final ids = totals.keys.toList()..sort((a,b) => totals[b]!.coins.compareTo(totals[a]!.coins));
    return List.generate(ids.length.clamp(0,5), (i) { final id = ids[i]; final p = byId[id]; return TopSupporter(userId: id, userName: p?['display_name'] as String? ?? 'Supporter', userAvatar: photoIdFromUrl(p?['avatar_url'] as String? ?? ''), totalCoins: totals[id]!.coins, giftCount: totals[id]!.count, rank: i + 1); });
  }
  @override Future<List<GiftStreak>> getGiftStreaks(int roomId) async => const [];
  @override Future<List<GiftBundle>> getGiftBundles() async => const [];

  @override Future<GiftSendResult> sendGift({required int roomId, required String giftId, required String recipientId, int quantity = 1}) async {
    final uuid = await _roomUuidByPublicId(roomId); if (uuid == null) throw StateError('Live room not found.');
    final result = await _client.rpc('send_gift', params: {'p_room_id': uuid, 'p_gift_id': giftId, 'p_quantity': quantity});
    if (result is! Map || result['ok'] != true) return GiftSendResult(success: false, remainingBalance: await getBalance());
    final gift = await _giftById(giftId); final remaining = (result['remaining_balance'] as num?)?.toInt() ?? 0;
    return GiftSendResult(success: true, remainingBalance: remaining, gift: gift, comboMultiplier: quantity > 1 ? 1.0 + (quantity - 1) * 0.1 : null);
  }

  @override Stream<List<GiftEvent>> giftStream(int roomId) { final c = _controllers.putIfAbsent(roomId, () => StreamController<List<GiftEvent>>.broadcast(onListen: () => _subscribe(roomId))); return c.stream; }
  Future<void> _subscribe(int roomId) async {
    if (_channels.containsKey(roomId)) return; final uuid = await _roomUuidByPublicId(roomId); if (uuid == null) return;
    final channel = _client.channel('live-gifts:$roomId').onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'gift_transactions', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'RoomId', value: uuid), callback: (payload) async { final e = await _eventFromRow(payload.newRecord); if (e == null || _controllers[roomId]?.isClosed == true) return; final list = _recent.putIfAbsent(roomId, () => []); list.add(e); if (list.length > 20) list.removeAt(0); _controllers[roomId]?.add([e]); }).subscribe();
    _channels[roomId] = channel;
  }
  Future<GiftEvent?> _eventFromRow(Map<String,dynamic> row) async { final giftId = row['GiftId'] as String?; if (giftId == null) return null; final gift = await _giftById(giftId); final from = row['FromUserId'] as String?; final p = from == null ? null : await _client.from('profiles').select('display_name,avatar_url').eq('id', from).maybeSingle(); return GiftEvent(id: row['Id'] as String? ?? '', gift: gift, senderName: p?['display_name'] as String? ?? 'Listener', senderAvatar: photoIdFromUrl(p?['avatar_url'] as String? ?? ''), senderId: from, recipientName: 'Host', quantity: (row['Quantity'] as num?)?.toInt() ?? 1, timestamp: _date(row['CreatedAt']) ?? DateTime.now()); }
  void dispose() { for (final c in _controllers.values) c.close(); for (final ch in _channels.values) _client.removeChannel(ch); _controllers.clear(); _channels.clear(); }
}

final giftRepositoryProvider = Provider<GiftRepository>((ref) { final client = SupabaseConfig.tryResolveClient(); if (client == null) throw StateError('Supabase must be initialized for live gifts.'); final repo = SupabaseGiftRepository(client: client); ref.onDispose(repo.dispose); return repo; });
