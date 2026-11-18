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
  SupabaseReactionRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final Map<int, int> _seq = {};
  final Map<int, RealtimeChannel> _channels = {};

  Future<String?> _roomUuidByPublicId(int id) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id"')
        .eq('PublicId', id)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  static ReactionType _typeFrom(String? value) => ReactionType.values.firstWhere(
        (type) => type.name == value,
        orElse: () => ReactionType.heart,
      );

  @override
  List<ReactionType> getReactionTypes() => ReactionType.values;

  @override
  Stream<List<LiveReaction>> reactionStream(int roomId) {
    final controller = StreamController<List<LiveReaction>>.broadcast();
    _setup(roomId, controller);
    return controller.stream;
  }

  Future<void> _setup(
    int roomId,
    StreamController<List<LiveReaction>> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;

    final myId = _client.auth.currentUser?.id;
    final channel = _client.channel('live-reactions:$roomId');
    _channels[roomId] = channel;
    channel
        .onBroadcast(
          event: 'reaction',
          callback: (payload) {
            if (controller.isClosed) return;
            try {
              final data = Map<String, dynamic>.from(payload as Map);
              final senderId = data['userId'] as String?;
              // The sender animates optimistically when tapping.
              if (myId != null && senderId == myId) return;
              final type = _typeFrom(data['type'] as String?);
              final timestamp = DateTime.tryParse(
                    data['timestamp']?.toString() ?? '',
                  ) ??
                  DateTime.now();
              controller.add([
                LiveReaction(
                  id: _nextId(roomId),
                  type: type,
                  timestamp: timestamp,
                ),
              ]);
            } catch (error) {
              // ignore: avoid_print
              print('[live_reaction] broadcast parse failed: $error');
            }
          },
        )
        .subscribe();

    controller.onCancel = () async {
      if (identical(_channels[roomId], channel)) {
        _channels.remove(roomId);
      }
      await _client.removeChannel(channel);
    };

    // Start the live subscription before querying history so reactions sent
    // during room entry are not lost while the recent-reaction query is slow.
    try {
      final recent = await _client
          .from('live_room_reactions')
          .select('"ReactionType","CreatedAt"')
          .eq('RoomId', uuid)
          .order('"CreatedAt"', ascending: false)
          .limit(40);
      if (recent.isNotEmpty && !controller.isClosed) {
        controller.add(
          recent.reversed
              .map(
                (row) => LiveReaction(
                  id: _nextId(roomId),
                  type: _typeFrom(row['ReactionType'] as String?),
                  timestamp: dbDateTime(row['CreatedAt']) ?? DateTime.now(),
                ),
              )
              .toList(growable: false),
        );
      }
    } catch (error) {
      // A history query failure must not prevent live reactions.
      // ignore: avoid_print
      print('[live_reaction] recent reaction load failed: $error');
    }
  }

  int _nextId(int roomId) {
    final id = (_seq[roomId] ?? 0) + 1;
    _seq[roomId] = id;
    return id;
  }

  @override
  Future<void> sendReaction(int roomId, ReactionType type) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room not found.');

    try {
      await _client.rpc(
        'send_live_reaction',
        params: {'p_room_id': uuid, 'p_reaction_type': type.name},
      );
    } on PostgrestException catch (error) {
      if (error.code != '23503') rethrow;
      await SupabaseAuthenticationRepository.ensureUserProfile(client: _client);
      await _client.rpc(
        'send_live_reaction',
        params: {'p_room_id': uuid, 'p_reaction_type': type.name},
      );
    }

    final channel = _channels[roomId];
    // The database insert succeeded even if a listener has not finished
    // subscribing yet. Do not turn a saved reaction into a false send error.
    if (channel == null) return;
    try {
      await channel.sendBroadcastMessage(
        event: 'reaction',
        payload: {
          'type': type.name,
          'userId': _client.auth.currentUser?.id,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (error) {
      // The RPC already committed this reaction. A transient Realtime
      // failure must not make the sender roll back a successful reaction.
      // Other listeners can still load it from the persisted history.
      // ignore: avoid_print
      print('[live_reaction] saved reaction but broadcast failed: $error');
    }
  }
}

final reactionRepositoryProvider = Provider<ReactionRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return SupabaseReactionRepository(client: client);
  if (!SupabaseConfig.isConfigured) {
    throw StateError(
      'Supabase is not configured. Build with production credentials.',
    );
  }
  throw StateError('Supabase is configured but unavailable for live reactions.');
});
