import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';
import '../features/live/live_reaction.dart';
import 'authentication_repository.dart';

abstract class ReactionRepository {
  List<ReactionType> getReactionTypes();
  Stream<List<LiveReaction>> reactionStream(int roomId);
  Future<void> sendReaction(int roomId, ReactionType type);
}

class SupabaseReactionRepository implements ReactionRepository {
  SupabaseReactionRepository({SupabaseClient? client}) : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;
  final Map<int, int> _seq = {};
  Future<String?> _roomUuidByPublicId(int id) async { final row = await _client.from('live_audio_rooms').select('\"Id\"').eq('PublicId', id).maybeSingle(); return row?['Id'] as String?; }
  static ReactionType _typeFrom(String? value) => ReactionType.values.firstWhere((t) => t.name == value, orElse: () => ReactionType.heart);
  @override List<ReactionType> getReactionTypes() => ReactionType.values;
  @override Stream<List<LiveReaction>> reactionStream(int roomId) { final controller = StreamController<List<LiveReaction>>.broadcast(); _setup(roomId, controller); return controller.stream; }
  Future<void> _setup(int roomId, StreamController<List<LiveReaction>> controller) async {
    final uuid = await _roomUuidByPublicId(roomId); if (uuid == null || controller.isClosed) return;
    final recent = await _client.from('live_room_reactions').select('\"ReactionType\",\"CreatedAt\"').eq('RoomId', uuid).order('\"CreatedAt\"', ascending: false).limit(40);
    if (recent.isNotEmpty && !controller.isClosed) controller.add(recent.reversed.map((r) => LiveReaction(id: _nextId(roomId), type: _typeFrom(r['ReactionType'] as String?), timestamp: dbDateTime(r['CreatedAt']) ?? DateTime.now())).toList());
    final myId = _client.auth.currentUser?.id;
    final channel = _client.channel('live-reactions:$roomId').onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'live_room_reactions', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'RoomId', value: uuid), callback: (payload) { if (controller.isClosed) return; final row = payload.newRecord; if (myId != null && row['UserId'] == myId) return; controller.add([LiveReaction(id: _nextId(roomId), type: _typeFrom(row['ReactionType'] as String?), timestamp: dbDateTime(row['CreatedAt']) ?? DateTime.now())]); }).subscribe();
    controller.onCancel = () => _client.removeChannel(channel);
  }
  int _nextId(int roomId) { final id = (_seq[roomId] ?? 0) + 1; _seq[roomId] = id; return id; }
  @override Future<void> sendReaction(int roomId, ReactionType type) async {
    final uuid = await _roomUuidByPublicId(roomId); if (uuid == null) throw StateError('Live room not found.');
    try { await _client.rpc('send_live_reaction', params: {'p_room_id': uuid, 'p_reaction_type': type.name}); } on PostgrestException catch (e) { if (e.code != '23503') rethrow; await SupabaseAuthenticationRepository.ensureUserProfile(client: _client); await _client.rpc('send_live_reaction', params: {'p_room_id': uuid, 'p_reaction_type': type.name}); }
  }
}

final reactionRepositoryProvider = Provider<ReactionRepository>((ref) { final client = SupabaseConfig.tryResolveClient(); if (client == null) throw StateError('Supabase must be initialized for live reactions.'); return SupabaseReactionRepository(client: client); });

/// Test-only in-memory repository. It is never selected by production providers.
@visibleForTesting
class MockReactionRepository implements ReactionRepository {
  final Map<int, StreamController<List<LiveReaction>>> _controllers = {};
  final Map<int, List<LiveReaction>> _recent = {};
  int _seq = 0;
  @override List<ReactionType> getReactionTypes() => ReactionType.values;
  @override Stream<List<LiveReaction>> reactionStream(int roomId) => _controllers.putIfAbsent(roomId, () => StreamController<List<LiveReaction>>.broadcast(onListen: () { final r = _recent[roomId]; if (r != null && r.isNotEmpty) _controllers[roomId]?.add(List.of(r)); })).stream;
  @override Future<void> sendReaction(int roomId, ReactionType type) async { final event = LiveReaction(id: ++_seq, type: type, timestamp: DateTime.now()); final list = _recent.putIfAbsent(roomId, () => []); list.add(event); if (list.length > 40) list.removeAt(0); _controllers[roomId]?.add([event]); }
  void dispose() { for (final c in _controllers.values) c.close(); _controllers.clear(); }
}
