import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import '../features/live/live_reaction.dart';
import 'authentication_repository.dart';

/// Abstract interface for live-room reactions.
///
/// No backend yet — [MockReactionRepository] simulates a batched realtime
/// feed so the UI only ever talks to this interface. When Supabase Realtime
/// lands, [reactionStream] will be backed by a Realtime channel (broadcast /
/// postgres changes) and [sendReaction] will insert into a `live_reactions`
/// table; the event shape ([List<LiveReaction>] batches) maps 1:1.
abstract class ReactionRepository {
  /// The reaction types available in live rooms.
  List<ReactionType> getReactionTypes();

  /// Batched stream of new reactions for [roomId].
  ///
  /// Emits a snapshot of the most recent reactions immediately on listen,
  /// then coalesced batches as they arrive — rapid tapping never yields more
  /// than one event per frame.
  Stream<List<LiveReaction>> reactionStream(int roomId);

  /// Send one reaction in [roomId].
  ///
  /// The mock buffers sends and flushes them as a single batch on the next
  /// event-loop turn; a real backend would insert a row and Realtime would
  /// broadcast the change back on [reactionStream].
  Future<void> sendReaction(int roomId, ReactionType type);
}

/// Mock implementation with a per-room, batched event feed.
class MockReactionRepository implements ReactionRepository {
  final Map<int, StreamController<List<LiveReaction>>> _controllers = {};
  final Map<int, List<LiveReaction>> _recent = {};
  final Map<int, List<LiveReaction>> _buffer = {};
  final Map<int, bool> _flushScheduled = {};
  final Map<int, int> _seq = {};

  @override
  List<ReactionType> getReactionTypes() => ReactionType.values;

  @override
  Stream<List<LiveReaction>> reactionStream(int roomId) {
    return _controllers
        .putIfAbsent(
          roomId,
          () => StreamController<List<LiveReaction>>.broadcast(
            onListen: () {
              // Replay a snapshot so a freshly subscribed UI sees the counts
              // accumulated so far (Realtime broadcasts the same way).
              final recent = _recent[roomId];
              if (recent != null && recent.isNotEmpty) {
                _controllers[roomId]?.add(List.of(recent));
              }
            },
          ),
        )
        .stream;
  }

  @override
  Future<void> sendReaction(int roomId, ReactionType type) async {
    final id = (_seq[roomId] ?? 0) + 1;
    _seq[roomId] = id;
    (_buffer[roomId] ??= []).add(
      LiveReaction(id: id, type: type, timestamp: DateTime.now()),
    );
    _scheduleFlush(roomId);
  }

  /// Coalesces sends: every tap before the next event-loop turn becomes one
  /// batch, so a rapid burst never spams the stream with per-tap events.
  void _scheduleFlush(int roomId) {
    if (_flushScheduled[roomId] ?? false) return;
    _flushScheduled[roomId] = true;
    scheduleMicrotask(() {
      _flushScheduled[roomId] = false;
      final batch = _buffer.remove(roomId);
      if (batch == null || batch.isEmpty) return;
      final recent = _recent.putIfAbsent(roomId, () => []);
      recent.addAll(batch);
      if (recent.length > 40) recent.removeRange(0, recent.length - 40);
      _controllers[roomId]?.add(List.of(batch));
    });
  }

  void dispose() {
    for (final c in _controllers.values) {
      c.close();
    }
    _controllers.clear();
  }
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation backed by Realtime postgres changes on
/// `live_room_reactions`.
///
/// Sends go through the `send_live_reaction` RPC (which also bumps the room's
/// `ReactionCount` and analytics); the inserted row is then broadcast back on
/// [reactionStream]. Because the model's [LiveReaction.id] is an int (used by
/// the UI to coalesce spawns) but the table key is a uuid, a per-room
/// monotonic counter is used for emitted events.
class SupabaseReactionRepository implements ReactionRepository {
  SupabaseReactionRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  final Map<int, int> _seq = {};

  Future<String?> _roomUuidByPublicId(int publicId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  static ReactionType _typeFrom(String? value) =>
      ReactionType.values.firstWhere(
        (t) => t.name == value,
        orElse: () => ReactionType.heart,
      );

  @override
  List<ReactionType> getReactionTypes() => ReactionType.values;

  @override
  Stream<List<LiveReaction>> reactionStream(int roomId) {
    final controller = StreamController<List<LiveReaction>>.broadcast();
    _setupReactionChannel(roomId, controller);
    return controller.stream;
  }

  Future<void> _setupReactionChannel(
    int roomId,
    StreamController<List<LiveReaction>> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    // Replay the most recent reactions so a fresh subscriber sees the room's
    // accumulated activity (same as the mock's on-listen snapshot).
    final recent = await _client
        .from('live_room_reactions')
        .select('"ReactionType","CreatedAt"')
        .eq('RoomId', uuid)
        .order('"CreatedAt"', ascending: false)
        .limit(40);
    if (recent.isNotEmpty) {
      final replay = recent.reversed.map((r) {
        return LiveReaction(
          id: _nextId(roomId),
          type: _typeFrom(r['ReactionType'] as String?),
          timestamp: dbDateTime(r['CreatedAt']) ?? DateTime.now(),
        );
      }).toList();
      controller.add(replay);
    }
    if (controller.isClosed) return;
    final channel = _client
        .channel('live-reactions:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_reactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) {
            if (!controller.hasListener || controller.isClosed) return;
            final record = payload.newRecord;
            controller.add([
              LiveReaction(
                id: _nextId(roomId),
                type: _typeFrom(record['ReactionType'] as String?),
                timestamp: dbDateTime(record['CreatedAt']) ?? DateTime.now(),
              ),
            ]);
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  int _nextId(int roomId) {
    final id = (_seq[roomId] ?? 0) + 1;
    _seq[roomId] = id;
    return id;
  }

  @override
  Future<void> sendReaction(int roomId, ReactionType type) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    try {
      await _client.rpc('send_live_reaction', params: {
        'p_room_id': uuid,
        'p_reaction_type': type.name,
      });
    } on PostgrestException catch (e) {
      // Self-heal: a 23503 FK error means this account is missing its `users`
      // row (pre-migration account). Re-provision it and retry once.
      if (e.code == '23503') {
        await SupabaseAuthenticationRepository.ensureUserProfile(
          client: _client,
        );
        await _client.rpc('send_live_reaction', params: {
          'p_room_id': uuid,
          'p_reaction_type': type.name,
        });
      } else {
        rethrow;
      }
    }
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final reactionRepositoryProvider = Provider<ReactionRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseReactionRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    final repo = MockReactionRepository();
    ref.onDispose(repo.dispose);
    return repo;
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
