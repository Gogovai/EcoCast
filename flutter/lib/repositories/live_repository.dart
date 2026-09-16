import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import '../features/home/home_data.dart';
import '../features/live/live_data.dart';
import 'podcast_repository.dart' show photoIdFromUrl;

/// Abstract interface for live room data.
abstract class LiveRepository {
  /// All live rooms (paginated; [search] and [category] run on the backend,
  /// [viewerId] lifts the viewer's followed creators to the top).
  Future<List<LiveRoom>> getLiveRooms({
    int limit = 50,
    int offset = 0,
    String? search,
    String? viewerId,
    String? category,
  });

  /// A single live room by id.
  Future<LiveRoom> getLiveRoom(int id);

  /// Finds the authenticated creator's still-live room after a refresh.
  Future<LiveRoom?> getActiveHostedRoom();

  /// Resolves the host's auth/profile UUID from the room's public id.
  Future<String?> hostUserId(int roomId);

  /// Available live categories (derived from real live rooms).
  Future<List<String>> getCategories();

  /// Creators available for hosting (real ranking via the
  /// `get_popular_creators` RPC — never the RLS-restricted `users` table).
  Future<List<Creator>> getCreators();

  /// Resolves the room's DB uuid from its app-facing public id.
  Future<String?> roomUuid(int publicId);

  /// Host heartbeat — keeps the room alive so the crash-safe cleanup never
  /// ends a room whose host is still streaming.
  Future<void> heartbeatRoom(int roomId);

  /// Emits whenever the live room catalog changes (Supabase Realtime).
  Stream<void> liveRoomsChanged();

  /// Stream of the room's current status ('live' / 'ended') — the room
  /// screen uses it to close gracefully when the host ends the room or the
  /// crash-safe cleanup finishes it. Emits immediately on listen.
  Stream<String?> roomStatusStream(int roomId);

  /// Stream of live-room telemetry snapshots (listeners, speakers, network,
  /// duration). Emits immediately on listen, then on every analytics /
  /// room change via Supabase Realtime.
  Stream<LiveRoomStats> liveStatsStream(int roomId);

  /// Stream of viewers joining / leaving the room (Realtime presence).
  Stream<LiveViewerEvent> liveViewerEvents(int roomId);

  /// Join the room (creates presence + membership, bumps counters).
  Future<void> joinRoom(int roomId);

  /// Leave the room (removes presence, marks membership left).
  Future<void> leaveRoom(int roomId);

  /// Sends a heart reaction to the room — persisted via the
  /// `send_live_reaction` RPC and broadcast to other listeners through
  /// Realtime.
  Future<void> sendReaction(int roomId, {String type = 'heart'});

  /// The room's current reaction count (`live_audio_rooms."ReactionCount"`).
  Future<int> getReactionCount(int roomId);

  /// Reactions sent by OTHER listeners, delivered live via Realtime. The
  /// sender's own reactions are applied locally for instant feedback and
  /// filtered out here, so the UI can render every event as a new heart.
  Stream<LiveRoomReaction> roomReactionsStream(int roomId);

  /// Sends a chat message to the room (`send_live_message` RPC — enforces
  /// slow mode, follower-only and chat-mute rules server-side).
  Future<void> sendMessage(int roomId, String text);

  /// Chat messages sent by OTHER listeners, delivered live via Realtime
  /// (sender name + avatar resolved from public profiles). The sender's own
  /// message is appended locally for instant feedback and filtered out here.
  Stream<LiveRoomMessage> roomMessagesStream(int roomId);
}

/// Mock implementation backed by [mockLiveRooms] / [mockCreators] /
/// [liveCategories]. Telemetry is simulated with a lightweight engine that
/// only runs while a room has at least one active subscription.
class MockLiveRepository implements LiveRepository {
  final Map<int, StreamController<LiveRoomStats>> _statsControllers = {};
  final Map<int, StreamController<LiveViewerEvent>> _viewerControllers = {};
  final Map<int, StreamController<String?>> _statusControllers = {};
  final Map<int, _RoomSim> _sims = {};
  final Map<int, StreamController<LiveRoomReaction>> _reactionControllers = {};
  final Map<int, StreamController<LiveRoomMessage>> _messageControllers = {};
  final Map<int, int> _reactionCounts = {};
  Timer? _tick;

  @override
  Future<List<LiveRoom>> getLiveRooms({
    int limit = 50,
    int offset = 0,
    String? search,
    String? viewerId,
    String? category,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    var rooms = mockLiveRooms;
    if (category != null && category != 'All') {
      rooms = rooms
          .where((r) => r.category == category)
          .toList(growable: false);
    }
    final q = search?.trim().toLowerCase();
    if (q != null && q.isNotEmpty) {
      rooms = rooms
          .where(
            (r) =>
                r.title.toLowerCase().contains(q) ||
                r.category.toLowerCase().contains(q) ||
                r.host.name.toLowerCase().contains(q),
          )
          .toList(growable: false);
    }
    final start = offset.clamp(0, rooms.length);
    return rooms.sublist(start, (start + limit).clamp(0, rooms.length));
  }

  @override
  Future<LiveRoom> getLiveRoom(int id) async {
    await Future.delayed(const Duration(milliseconds: 30));
    return mockLiveRooms.firstWhere(
      (r) => r.id == id,
      orElse: () => mockLiveRooms.first,
    );
  }

  @override
  Future<LiveRoom?> getActiveHostedRoom() async => null;

  @override
  Future<String?> hostUserId(int roomId) async => null;

  @override
  Future<String?> roomUuid(int publicId) async => 'room-$publicId';

  @override
  Future<void> heartbeatRoom(int roomId) async {}

  @override
  Stream<void> liveRoomsChanged() => const Stream<void>.empty();

  /// Stream of the room's status (mock: 'live' until [simulateRoomEnd]).
  @override
  Stream<String?> roomStatusStream(int roomId) {
    return _statusControllers
        .putIfAbsent(
          roomId,
          () => StreamController<String?>.broadcast(
            onListen: () {
              _statusControllers[roomId]?.add('live');
            },
          ),
        )
        .stream;
  }

  /// Test / simulation hook: ends the room so listeners observe the
  /// graceful close flow.
  void simulateRoomEnd(int roomId) {
    _statusControllers[roomId]?.add('ended');
  }

  /// Test / simulation hook: emits a viewer join/leave event so the audience
  /// HUD and the live chat reflect presence changes.
  void simulateViewerEvent(
    int roomId, {
    required bool joined,
    String? name,
    String? avatar,
    String? id,
  }) {
    final rng = math.Random();
    final controller = _viewerControllers.putIfAbsent(
      roomId,
      () => StreamController<LiveViewerEvent>.broadcast(
        onListen: () {
          _sims.putIfAbsent(roomId, () => _newSim(roomId));
          _sims[roomId]!.seed();
          _ensureTicking();
        },
      ),
    );
    controller.add(
      LiveViewerEvent(
        id: id ?? 'sim-${DateTime.now().microsecondsSinceEpoch}',
        name:
            name ??
            _RoomSim._eventNames[rng.nextInt(_RoomSim._eventNames.length)],
        avatar:
            avatar ??
            _RoomSim._eventAvatars[rng.nextInt(_RoomSim._eventAvatars.length)],
        joined: joined,
        timestamp: DateTime.now(),
      ),
    );
  }

  @override
  Future<List<String>> getCategories() async =>
      Future.delayed(const Duration(milliseconds: 20), () => liveCategories);

  @override
  Future<List<Creator>> getCreators() async =>
      Future.delayed(const Duration(milliseconds: 40), () => mockCreators);

  @override
  Future<void> joinRoom(int roomId) async {}

  // Leave is fire-and-forget from dispose — a delayed future would leave a
  // pending timer when the widget tree is torn down in tests.
  @override
  Future<void> leaveRoom(int roomId) async {}

  @override
  Future<void> sendReaction(int roomId, {String type = 'heart'}) async {
    _reactionCounts[roomId] = (_reactionCounts[roomId] ?? 128) + 1;
    // Demo mode has no other listeners — the reaction is counted locally
    // and the sender's own heart is rendered by the UI immediately.
  }

  @override
  Future<int> getReactionCount(int roomId) async =>
      _reactionCounts[roomId] ?? 128;

  @override
  Stream<LiveRoomReaction> roomReactionsStream(int roomId) {
    return _reactionControllers
        .putIfAbsent(
          roomId,
          () => StreamController<LiveRoomReaction>.broadcast(),
        )
        .stream;
  }

  @override
  Future<void> sendMessage(int roomId, String text) async {
    // Demo mode: the message is appended locally by the UI — no other
    // listeners exist to broadcast to.
  }

  @override
  Stream<LiveRoomMessage> roomMessagesStream(int roomId) {
    return _messageControllers
        .putIfAbsent(
          roomId,
          () => StreamController<LiveRoomMessage>.broadcast(),
        )
        .stream;
  }

  // ── Telemetry ────────────────────────────────────────────────────────

  @override
  Stream<LiveRoomStats> liveStatsStream(int roomId) {
    return _statsControllers
        .putIfAbsent(
          roomId,
          () => StreamController<LiveRoomStats>.broadcast(
            onListen: () {
              _sims.putIfAbsent(roomId, () => _newSim(roomId));
              _sims[roomId]!.emitNow();
              _ensureTicking();
            },
            onCancel: _stopIfIdle,
          ),
        )
        .stream;
  }

  @override
  Stream<LiveViewerEvent> liveViewerEvents(int roomId) {
    return _viewerControllers
        .putIfAbsent(
          roomId,
          () => StreamController<LiveViewerEvent>.broadcast(
            onListen: () {
              _sims.putIfAbsent(roomId, () => _newSim(roomId));
              _sims[roomId]!.seed();
              _ensureTicking();
            },
            onCancel: _stopIfIdle,
          ),
        )
        .stream;
  }

  _RoomSim _newSim(int roomId) => _RoomSim(
    roomId: roomId,
    emitStats: _emitStats,
    emitEvent: _emitViewerEvent,
  );

  void _ensureTicking() {
    _tick ??= Timer.periodic(const Duration(seconds: 2), (_) {
      for (final sim in _sims.values) {
        sim.tick();
      }
    });
  }

  void _stopIfIdle() {
    final active =
        _statsControllers.values.any((c) => c.hasListener) ||
        _viewerControllers.values.any((c) => c.hasListener);
    if (!active) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _emitStats(int roomId, LiveRoomStats stats) {
    _statsControllers[roomId]?.add(stats);
  }

  void _emitViewerEvent(int roomId, LiveViewerEvent event) {
    _viewerControllers[roomId]?.add(event);
  }

  void dispose() {
    _tick?.cancel();
    _tick = null;
    for (final c in _statsControllers.values) {
      c.close();
    }
    for (final c in _viewerControllers.values) {
      c.close();
    }
    for (final c in _statusControllers.values) {
      c.close();
    }
    for (final c in _reactionControllers.values) {
      c.close();
    }
    for (final c in _messageControllers.values) {
      c.close();
    }
  }
}

/// Per-room simulation engine (kept from the original mock).
class _RoomSim {
  _RoomSim({
    required this.roomId,
    required this.emitStats,
    required this.emitEvent,
  }) {
    final room = mockLiveRooms.firstWhere(
      (r) => r.id == roomId,
      orElse: () => mockLiveRooms.first,
    );
    final seed = fallbackRoomStats(room);
    listeners = seed.listeners;
    peakListeners = seed.peakListeners;
    online = seed.online;
    startedAt = seed.startedAt;
    network = seed.network;
    hostSpeaking = seed.hostSpeaking;
    speakers = List.of(seed.speakers);
  }

  final int roomId;
  final void Function(int roomId, LiveRoomStats stats) emitStats;
  final void Function(int roomId, LiveViewerEvent event) emitEvent;

  final math.Random _rng = math.Random();
  late int listeners;
  late int peakListeners;
  late int online;
  late DateTime startedAt;
  late NetworkQuality network;
  late bool hostSpeaking;
  late List<LiveSpeaker> speakers;

  final List<_JoinedViewer> _joinedViewers = [];
  int _viewerSeq = 0;

  static const List<String> _eventNames = [
    'Aya Nakamura',
    'Sam Wilson',
    'Emma Clarke',
    'Carlos Ruiz',
    'Lena Schmidt',
    'Mike Okafor',
    'Nina Volkov',
    'Tom Becker',
  ];

  static const List<String> _eventAvatars = [
    '1517841905240-472988babdf9',
    '1534528741775-53994a69daeb',
    '1524504388940-b1c1722653e1',
    '1500648767791-00dcc994a43e',
    '1619895862022-09114b41f16f',
    '1494790108377-be9c29b29330',
    '1438761681033-6461ffad8d80',
    '1472099645785-5658abf4ff4e',
  ];

  LiveRoomStats snapshot() => LiveRoomStats(
    listeners: listeners,
    peakListeners: peakListeners,
    online: online,
    startedAt: startedAt,
    network: network,
    hostSpeaking: hostSpeaking,
    speakers: List.unmodifiable(speakers),
  );

  void emitNow() => emitStats(roomId, snapshot());

  void seed() {
    for (var i = 0; i < 3; i++) {
      final id = 'viewer-${_viewerSeq++}';
      _joinedViewers.add(
        _JoinedViewer(
          id: id,
          name: _eventNames[i % _eventNames.length],
          avatar: _eventAvatars[i % _eventAvatars.length],
        ),
      );
      emitEvent(
        roomId,
        LiveViewerEvent(
          id: id,
          name: _eventNames[i % _eventNames.length],
          avatar: _eventAvatars[i % _eventAvatars.length],
          joined: true,
          timestamp: DateTime.now(),
        ),
      );
    }
  }

  void tick() {
    var delta = _rng.nextInt(7) - 3;
    if (_rng.nextInt(6) == 0) {
      delta += (_rng.nextBool() ? 1 : -1) * (12 + _rng.nextInt(28));
    }
    listeners = math.max(120, listeners + delta);
    peakListeners = math.max(peakListeners, listeners);
    online = listeners + speakers.length;

    if (_rng.nextInt(9) == 0) network = _nextNetwork();
    if (_rng.nextInt(4) == 0) hostSpeaking = !hostSpeaking;

    final updated = <LiveSpeaker>[];
    for (var i = 0; i < speakers.length; i++) {
      var sp = speakers[i];
      if (i > 0 && _rng.nextInt(6) == 0) {
        sp = sp.copyWith(speaking: !sp.speaking);
      }
      updated.add(sp);
    }
    if (!hostSpeaking &&
        updated.length > 1 &&
        !updated.skip(1).any((s) => s.speaking)) {
      final pick = 1 + _rng.nextInt(updated.length - 1);
      updated[pick] = updated[pick].copyWith(speaking: true);
    }
    speakers = updated;

    if (_rng.nextInt(3) == 0) _maybeJoinOrLeave();

    emitStats(roomId, snapshot());
  }

  NetworkQuality _nextNetwork() {
    const levels = NetworkQuality.values;
    final i = levels.indexOf(network);
    final shift = _rng.nextBool() ? 1 : -1;
    return levels[(i + shift).clamp(0, levels.length - 1)];
  }

  void _maybeJoinOrLeave() {
    if (_joinedViewers.isNotEmpty && _rng.nextBool()) {
      final v = _joinedViewers.removeAt(0);
      emitEvent(
        roomId,
        LiveViewerEvent(
          id: v.id,
          name: v.name,
          avatar: v.avatar,
          joined: false,
          timestamp: DateTime.now(),
        ),
      );
    } else if (_joinedViewers.length < 5) {
      final id = 'viewer-${_viewerSeq++}';
      final name = _eventNames[_rng.nextInt(_eventNames.length)];
      final avatar = _eventAvatars[_rng.nextInt(_eventAvatars.length)];
      _joinedViewers.add(_JoinedViewer(id: id, name: name, avatar: avatar));
      emitEvent(
        roomId,
        LiveViewerEvent(
          id: id,
          name: name,
          avatar: avatar,
          joined: true,
          timestamp: DateTime.now(),
        ),
      );
    }
  }
}

class _JoinedViewer {
  const _JoinedViewer({
    required this.id,
    required this.name,
    required this.avatar,
  });

  final String id;
  final String name;
  final String avatar;
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation.
///
/// Reads the room catalog from the `live_audio_rooms` table (host info from
/// `users`), and backs the telemetry streams with Supabase Realtime postgres
/// changes: `live_room_analytics` drives [liveStatsStream], `live_room_presence`
/// drives [liveViewerEvents]. Joining / leaving call the `join_live_room` /
/// `leave_live_room` RPCs.
class SupabaseLiveRepository implements LiveRepository {
  SupabaseLiveRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const List<String> _roomColumns = [
    '"Id"',
    '"PublicId"',
    '"HostCreatorId"',
    '"Title"',
    '"Description"',
    '"Category"',
    '"Language"',
    '"CoverImageUrl"',
    '"Status"',
    '"IsRecording"',
    '"SaveAsPodcast"',
    '"ListenerCount"',
    '"ReactionCount"',
    '"GiftCount"',
    '"SpeakerCount"',
    '"StartedAt"',
    '"IsLocked"',
    '"HostMicMuted"',
    '"SlowModeEnabled"',
    '"SlowModeSeconds"',
    '"FollowersOnly"',
    '"PinnedMessageId"',
    '"RecordingMetadata"',
  ];

  Future<String?> _roomUuidByPublicId(int publicId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  Future<List<LiveRoom>> _mapRooms(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return const [];

    // Host names + avatars in one batched query. Public identity lives on
    // `profiles` (public RLS); `users` is owner-only, so cross-user lookups
    // there would silently return nothing.
    final hostIds = rows
        .map((r) => r['HostCreatorId'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    final hosts = <String, Map<String, dynamic>>{};
    if (hostIds.isNotEmpty) {
      final profileRows = await _client
          .from('profiles')
          .select('id,display_name,avatar_url')
          .inFilter('id', hostIds);
      for (final u in profileRows) {
        hosts[u['id'] as String] = u;
      }
    }

    return rows.map((row) {
      final host = hosts[row['HostCreatorId'] as String? ?? ''];
      final hostName = host?['display_name'] as String? ?? 'Host';
      final avatar = photoIdFromUrl(host?['avatar_url'] as String? ?? '');
      return LiveRoom(
        id: (row['PublicId'] as num).toInt(),
        title: row['Title'] as String? ?? '',
        host: Creator(
          id: 0,
          name: hostName,
          handle: '@host',
          avatar: avatar,
          followers: '',
          category: row['Category'] as String? ?? '',
          verified: false,
          podcasts: 0,
        ),
        category: row['Category'] as String? ?? '',
        listeners: _formatListeners(
          (row['ListenerCount'] as num?)?.toInt() ?? 0,
        ),
        pinnedMessage: '',
        coverUrl: row['CoverImageUrl'] as String?,
      );
    }).toList();
  }

  static String _formatListeners(int count) {
    final s = count.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  @override
  Future<List<LiveRoom>> getLiveRooms({
    int limit = 50,
    int offset = 0,
    String? search,
    String? viewerId,
    String? category,
  }) async {
    final q = search?.trim();
    final rows = await _client.rpc(
      'get_live_rooms',
      params: {
        'p_category': (category == null || category == 'All') ? null : category,
        'p_search': (q == null || q.isEmpty) ? null : q,
        'p_viewer_id': viewerId,
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    return _mapRooms((rows as List).cast<Map<String, dynamic>>());
  }

  @override
  Future<LiveRoom> getLiveRoom(int id) async {
    final row = await _client
        .from('live_audio_rooms')
        .select(_roomColumns.join(','))
        .eq('PublicId', id)
        .maybeSingle();
    if (row == null) throw StateError('Live room $id not found.');
    return (await _mapRooms([row])).first;
  }

  @override
  Future<LiveRoom?> getActiveHostedRoom() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _client
        .from('live_audio_rooms')
        .select('"PublicId"')
        .eq('HostCreatorId', user.id)
        .eq('Status', 'live')
        .order('StartedAt', ascending: false)
        .limit(1)
        .maybeSingle();
    final publicId = (row?['PublicId'] as num?)?.toInt();
    return publicId == null ? null : getLiveRoom(publicId);
  }

  @override
  Future<String?> hostUserId(int roomId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"HostCreatorId"')
        .eq('PublicId', roomId)
        .maybeSingle();
    return row?['HostCreatorId'] as String?;
  }

  @override
  Future<String?> roomUuid(int publicId) => _roomUuidByPublicId(publicId);

  @override
  Future<void> heartbeatRoom(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    try {
      await _client.rpc('heartbeat_live_room', params: {'p_room_id': uuid});
    } catch (e) {
      debugPrint('[live] heartbeat failed: $e');
    }
  }

  @override
  Stream<void> liveRoomsChanged() {
    final controller = StreamController<void>.broadcast();
    late final RealtimeChannel channel;
    void emit() {
      if (!controller.isClosed) controller.add(null);
    }

    channel = _client
        .channel('live-room-catalog')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_audio_rooms',
          callback: (_) => emit(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_audio_rooms',
          callback: (_) => emit(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'live_audio_rooms',
          callback: (_) => emit(),
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
    return controller.stream;
  }

  /// Stream of the room's status ('live' / 'ended'), kept live via Realtime
  /// postgres changes on `live_audio_rooms` filtered to this room.
  @override
  Stream<String?> roomStatusStream(int roomId) {
    final controller = StreamController<String?>.broadcast();
    _setupRoomStatusChannel(roomId, controller);
    return controller.stream;
  }

  Future<void> _setupRoomStatusChannel(
    int roomId,
    StreamController<String?> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    final row = await _client
        .from('live_audio_rooms')
        .select('"Status"')
        .eq('"Id"', uuid)
        .maybeSingle();
    if (controller.isClosed) return;
    controller.add(row?['Status'] as String? ?? 'ended');
    if (controller.isClosed) return;
    final channel = _client
        .channel('live-room-status:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_audio_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'Id',
            value: uuid,
          ),
          callback: (payload) {
            final status = payload.newRecord['Status'] as String?;
            if (!controller.isClosed) controller.add(status);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'live_audio_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'Id',
            value: uuid,
          ),
          callback: (payload) {
            if (!controller.isClosed) controller.add('ended');
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  @override
  Future<List<String>> getCategories() async {
    try {
      final rows = await _client.rpc('get_live_categories');
      final names = (rows as List)
          .map((r) => (r as Map)['name'] as String?)
          .whereType<String>()
          .where((n) => n.isNotEmpty)
          .toList();
      if (names.isNotEmpty) return names;
    } catch (e) {
      debugPrint('[live] getCategories RPC failed, using defaults: $e');
    }
    return liveCategories;
  }

  @override
  Future<List<Creator>> getCreators() async {
    final rows = await _client.rpc(
      'get_popular_creators',
      params: {'p_limit': 12},
    );
    final list = rows as List;
    return List.generate(list.length, (i) {
      final row = list[i] as Map;
      final name = row['full_name'] as String? ?? 'Creator';
      final username = row['username'] as String? ?? 'creator${i + 1}';
      return Creator(
        id: i + 1,
        name: name,
        handle: '@$username',
        avatar: photoIdFromUrl(row['avatar_url'] as String? ?? ''),
        followers: '',
        category: '',
        verified: (row['is_verified'] as bool?) ?? false,
        podcasts: ((row['podcast_count'] as num?)?.toInt()) ?? 0,
      );
    });
  }

  @override
  Future<void> joinRoom(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    await _client.rpc('join_live_room', params: {'p_room_id': uuid});
  }

  @override
  Future<void> leaveRoom(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    await _client.rpc('leave_live_room', params: {'p_room_id': uuid});
  }

  // ── Messages via Realtime ────────────────────────────────────────────

  @override
  Future<void> sendMessage(int roomId, String text) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    try {
      await _client.rpc(
        'send_live_message',
        params: {
          'p_room_id': uuid,
          'p_message': text,
          'p_message_type': 'chat',
        },
      );
    } catch (e) {
      debugPrint('[live] sendMessage failed: $e');
    }
  }

  @override
  Stream<LiveRoomMessage> roomMessagesStream(int roomId) {
    final controller = StreamController<LiveRoomMessage>.broadcast();
    _setupMessagesChannel(roomId, controller);
    return controller.stream;
  }

  /// Subscribes to `live_room_messages` inserts for the room. The sender's
  /// own rows are skipped — their message is already rendered locally — so
  /// every emitted event is another listener's comment.
  Future<void> _setupMessagesChannel(
    int roomId,
    StreamController<LiveRoomMessage> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    final myId = _client.auth.currentUser?.id;
    final channel = _client
        .channel('live-messages:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) async {
            if (controller.isClosed) return;
            final row = payload.newRecord;
            final userId = row['UserId'] as String?;
            if (myId != null && userId == myId) return;
            final message = (row['Message'] as String?)?.trim() ?? '';
            if (message.isEmpty) return;
            // Resolve the sender's display name + avatar (public profiles).
            var name = 'Listener';
            var avatar = '';
            if (userId != null) {
              final profile = await _client
                  .from('profiles')
                  .select('display_name,avatar_url')
                  .eq('id', userId)
                  .maybeSingle();
              name = profile?['display_name'] as String? ?? 'Listener';
              avatar = photoIdFromUrl(profile?['avatar_url'] as String? ?? '');
            }
            controller.add(
              LiveRoomMessage(
                id: row['Id'] as String? ?? '',
                userId: userId ?? '',
                name: name,
                avatar: avatar,
                text: message,
                type: row['MessageType'] as String? ?? 'chat',
                createdAt: dbDateTime(row['CreatedAt']) ?? DateTime.now(),
              ),
            );
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  // ── Reactions via Realtime ───────────────────────────────────────────

  @override
  Future<void> sendReaction(int roomId, {String type = 'heart'}) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    try {
      await _client.rpc(
        'send_live_reaction',
        params: {'p_room_id': uuid, 'p_reaction_type': type},
      );
    } catch (e) {
      debugPrint('[live] sendReaction failed: $e');
    }
  }

  @override
  Future<int> getReactionCount(int roomId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"ReactionCount"')
        .eq('PublicId', roomId)
        .maybeSingle();
    return (row?['ReactionCount'] as num?)?.toInt() ?? 0;
  }

  @override
  Stream<LiveRoomReaction> roomReactionsStream(int roomId) {
    final controller = StreamController<LiveRoomReaction>.broadcast();
    _setupReactionsChannel(roomId, controller);
    return controller.stream;
  }

  /// Subscribes to `live_room_reactions` inserts for the room. The sender's
  /// own rows are skipped — their heart is already rendered locally for
  /// instant feedback — so every emitted event is another listener's reaction.
  Future<void> _setupReactionsChannel(
    int roomId,
    StreamController<LiveRoomReaction> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    final myId = _client.auth.currentUser?.id;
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
            if (controller.isClosed) return;
            final row = payload.newRecord;
            final userId = row['UserId'] as String?;
            if (myId != null && userId == myId) return;
            controller.add(
              LiveRoomReaction(
                userId: userId ?? '',
                type: row['ReactionType'] as String? ?? 'heart',
                createdAt: dbDateTime(row['CreatedAt']) ?? DateTime.now(),
              ),
            );
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  // ── Telemetry via Realtime ───────────────────────────────────────────

  @override
  Stream<LiveRoomStats> liveStatsStream(int roomId) {
    final controller = StreamController<LiveRoomStats>.broadcast();
    _setupStatsChannel(roomId, controller);
    return controller.stream;
  }

  /// Resolves the room's DB uuid, emits the current snapshot, then subscribes
  /// to `live_room_analytics` changes for that room on the realtime
  /// publication (`RoomId` is a uuid column, so the DB-level filter needs the
  /// uuid — not the app-facing PublicId).
  Future<void> _setupStatsChannel(
    int roomId,
    StreamController<LiveRoomStats> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    await _emitStatsFromAnalytics(roomId, controller);
    if (controller.isClosed) return;
    final channel = _client
        .channel('live-stats:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_room_analytics',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) async {
            await _emitStatsFromAnalytics(roomId, controller);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_analytics',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) async {
            await _emitStatsFromAnalytics(roomId, controller);
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  Future<void> _emitStatsFromAnalytics(
    int roomId,
    StreamController<LiveRoomStats> ctrl,
  ) async {
    if (!ctrl.hasListener) return;
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;

    final analytics = await _client
        .from('live_room_analytics')
        .select('"PeakListeners","CurrentListeners","RoomDuration"')
        .eq('RoomId', uuid)
        .maybeSingle();
    final room = await _client
        .from('live_audio_rooms')
        .select('"StartedAt","HostMicMuted","ListenerCount"')
        .eq('"Id"', uuid)
        .maybeSingle();
    final members = await _client
        .from('live_room_members')
        .select('"UserId","Role","IsMuted"')
        .eq('RoomId', uuid)
        .isFilter('"LeftAt"', null);

    final listeners =
        (analytics?['CurrentListeners'] as num?)?.toInt() ??
        (room?['ListenerCount'] as num?)?.toInt() ??
        0;
    final peak = (analytics?['PeakListeners'] as num?)?.toInt() ?? listeners;

    // Stage: host first, then co-hosts, then speakers. The members query has
    // no guaranteed row order, so the host is identified by role — never by
    // position.
    const roleOrder = ['host', 'co_host', 'speaker'];
    final onStage =
        members
            .where((m) => m['Role'] == 'co_host' || m['Role'] == 'speaker')
            .toList()
          ..sort((a, b) {
            final ra = roleOrder.indexOf(a['Role'] as String);
            final rb = roleOrder.indexOf(b['Role'] as String);
            if (ra != rb) return ra.compareTo(rb);
            return (a['UserId'] as String).compareTo(b['UserId'] as String);
          });
    final speakers = <LiveSpeaker>[];
    if (onStage.isNotEmpty) {
      final speakerUuids = onStage.map((m) => m['UserId'] as String).toList();
      // `profiles` is public-read; `users` RLS is owner-only.
      final profileRows = await _client
          .from('profiles')
          .select('id,display_name,avatar_url')
          .inFilter('id', speakerUuids);
      final byId = {for (final u in profileRows) u['id'] as String: u};
      for (final m in onStage) {
        final uid = m['UserId'] as String;
        final u = byId[uid];
        speakers.add(
          LiveSpeaker(
            id: uid,
            name: u?['display_name'] as String? ?? 'Speaker',
            avatar: photoIdFromUrl(u?['avatar_url'] as String? ?? ''),
            isHost: m['Role'] == 'host',
            speaking: m['Role'] == 'host'
                ? !((room?['HostMicMuted'] as bool?) ?? false)
                : !(m['IsMuted'] as bool? ?? false),
          ),
        );
      }
    }

    ctrl.add(
      LiveRoomStats(
        listeners: listeners,
        peakListeners: peak,
        online: listeners + speakers.length + 1, // +1 for host
        startedAt: dbDateTime(room?['StartedAt']) ?? DateTime.now(),
        network: NetworkQuality.excellent,
        hostSpeaking: !((room?['HostMicMuted'] as bool?) ?? false),
        speakers: speakers,
      ),
    );
  }

  @override
  Stream<LiveViewerEvent> liveViewerEvents(int roomId) {
    final controller = StreamController<LiveViewerEvent>.broadcast();
    _setupViewerChannel(roomId, controller);
    return controller.stream;
  }

  /// Resolves the room uuid, replays the current online presence, then
  /// subscribes to `live_room_presence` inserts / deletes for that room.
  Future<void> _setupViewerChannel(
    int roomId,
    StreamController<LiveViewerEvent> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    await _emitInitialViewers(roomId, controller);
    if (controller.isClosed) return;
    final channel = _client
        .channel('live-viewers:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_presence',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) async {
            await _emitViewerEvent(
              roomId,
              controller,
              payload.newRecord,
              joined: true,
            );
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'live_room_presence',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) async {
            await _emitViewerEvent(
              roomId,
              controller,
              payload.oldRecord,
              joined: false,
            );
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  Future<void> _emitInitialViewers(
    int roomId,
    StreamController<LiveViewerEvent> controller,
  ) async {
    if (!controller.hasListener) return;
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    final rows = await _client
        .from('live_room_presence')
        .select('"UserId"')
        .eq('RoomId', uuid)
        .eq('"Status"', 'online')
        .limit(6);
    final userIds = rows.map((r) => r['UserId'] as String).toList();
    if (userIds.isEmpty) return;
    // `profiles` is public-read; `users` RLS is owner-only.
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,avatar_url')
        .inFilter('id', userIds);
    for (final u in profileRows) {
      controller.add(
        LiveViewerEvent(
          id: u['id'] as String,
          name: u['display_name'] as String? ?? 'Listener',
          avatar: photoIdFromUrl(u['avatar_url'] as String? ?? ''),
          joined: true,
          timestamp: DateTime.now(),
        ),
      );
    }
  }

  Future<void> _emitViewerEvent(
    int roomId,
    StreamController<LiveViewerEvent> controller,
    Map<String, dynamic> record, {
    required bool joined,
  }) async {
    if (!controller.hasListener) return;
    final uid = record['UserId'] as String?;
    if (uid == null) return;
    // `profiles` is public-read; `users` RLS is owner-only.
    final profile = await _client
        .from('profiles')
        .select('display_name,avatar_url')
        .eq('id', uid)
        .maybeSingle();
    controller.add(
      LiveViewerEvent(
        id: uid,
        name: profile?['display_name'] as String? ?? 'Listener',
        avatar: photoIdFromUrl(profile?['avatar_url'] as String? ?? ''),
        joined: joined,
        timestamp: DateTime.now(),
      ),
    );
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final liveRepositoryProvider = Provider<LiveRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseLiveRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    // Development / demo mode — use the mock.
    final repo = MockLiveRepository();
    ref.onDispose(repo.dispose);
    return repo;
  }
  // Production: Supabase is configured but the client is unavailable.
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
