import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';
import '../core/config/supabase_config.dart';
import '../features/home/home_data.dart';
import '../features/live/live_data.dart';
import 'podcast_repository.dart' show photoIdFromUrl;

abstract class LiveRepository {
  Future<List<LiveRoom>> getLiveRooms({int limit = 50, int offset = 0, String? search, String? viewerId, String? category});
  Future<LiveRoom> getLiveRoom(int id);
  Future<LiveRoom?> getActiveHostedRoom();
  Future<String?> hostUserId(int roomId);
  Future<List<String>> getCategories();
  Future<List<Creator>> getCreators();
  Future<String?> roomUuid(int publicId);
  Future<void> heartbeatRoom(int roomId);
  Stream<void> liveRoomsChanged();
  Stream<String?> roomStatusStream(int roomId);
  Stream<LiveRoomStats> liveStatsStream(int roomId);
  Stream<LiveViewerEvent> liveViewerEvents(int roomId);
  Future<void> joinRoom(int roomId);
  Future<void> leaveRoom(int roomId);
  Future<void> sendReaction(int roomId, {String type = 'heart'});
  Future<int> getReactionCount(int roomId);
  Stream<LiveRoomReaction> roomReactionsStream(int roomId);
  Future<void> sendMessage(int roomId, String text);
  Stream<LiveRoomMessage> roomMessagesStream(int roomId);
}

/// Production live repository. The live feature intentionally has no runtime
/// demo repository: a configured app must use Supabase/LiveKit so counts,
/// identities, timers and presence can never be fabricated.
class SupabaseLiveRepository implements LiveRepository {
  SupabaseLiveRepository({SupabaseClient? client}) : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  static const List<String> _roomColumns = [
    '"Id"','"PublicId"','"HostCreatorId"','"Title"','"Description"','"Category"','"Language"','"CoverImageUrl"','"Status"','"IsRecording"','"SaveAsPodcast"','"ListenerCount"','"ReactionCount"','"GiftCount"','"SpeakerCount"','"StartedAt"','"IsLocked"','"HostMicMuted"','"SlowModeEnabled"','"SlowModeSeconds"','"FollowersOnly"','"PinnedMessageId"','"RecordingMetadata"',
  ];

  Future<String?> _roomUuidByPublicId(int publicId) async {
    final row = await _client.from('live_audio_rooms').select('"Id"').eq('PublicId', publicId).maybeSingle();
    return row?['Id'] as String?;
  }

  Future<List<LiveRoom>> _mapRooms(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return const [];
    final ids = rows.map((r) => r['HostCreatorId'] as String?).whereType<String>().toSet().toList();
    final profiles = <String, Map<String, dynamic>>{};
    if (ids.isNotEmpty) {
      final data = await _client.from('profiles').select('id,display_name,avatar_url').inFilter('id', ids);
      for (final p in data) profiles[p['id'] as String] = p;
    }
    return rows.map((row) {
      final p = profiles[row['HostCreatorId'] as String? ?? ''];
      return LiveRoom(
        id: (row['PublicId'] as num).toInt(),
        title: row['Title'] as String? ?? '',
        host: Creator(
          id: 0,
          name: p?['display_name'] as String? ?? 'Host',
          handle: '@host',
          avatar: photoIdFromUrl(p?['avatar_url'] as String? ?? ''),
          followers: '',
          category: row['Category'] as String? ?? '',
          verified: false,
          podcasts: 0,
        ),
        category: row['Category'] as String? ?? '',
        listeners: _formatListeners((row['ListenerCount'] as num?)?.toInt() ?? 0),
        pinnedMessage: '',
        coverUrl: row['CoverImageUrl'] as String?,
      );
    }).toList(growable: false);
  }

  static String _formatListeners(int count) {
    final s = count.toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }

  @override
  Future<List<LiveRoom>> getLiveRooms({int limit = 50, int offset = 0, String? search, String? viewerId, String? category}) async {
    final q = search?.trim();
    final rows = await _client.rpc('get_live_rooms', params: {
      'p_category': (category == null || category == 'All') ? null : category,
      'p_search': q == null || q.isEmpty ? null : q,
      'p_viewer_id': viewerId,
      'p_limit': limit,
      'p_offset': offset,
    });
    return _mapRooms((rows as List).cast<Map<String, dynamic>>());
  }

  @override
  Future<LiveRoom> getLiveRoom(int id) async {
    final row = await _client.from('live_audio_rooms').select(_roomColumns.join(',')).eq('PublicId', id).maybeSingle();
    if (row == null) throw StateError('Live room $id not found.');
    return (await _mapRooms([row])).first;
  }

  @override
  Future<LiveRoom?> getActiveHostedRoom() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _client.from('live_audio_rooms').select('"PublicId"').eq('HostCreatorId', user.id).eq('Status', 'live').order('StartedAt', ascending: false).limit(1).maybeSingle();
    final id = (row?['PublicId'] as num?)?.toInt();
    return id == null ? null : getLiveRoom(id);
  }

  @override
  Future<String?> hostUserId(int roomId) async {
    final row = await _client.from('live_audio_rooms').select('"HostCreatorId"').eq('PublicId', roomId).maybeSingle();
    return row?['HostCreatorId'] as String?;
  }

  @override
  Future<String?> roomUuid(int publicId) => _roomUuidByPublicId(publicId);

  @override
  Future<void> heartbeatRoom(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    await _client.rpc('heartbeat_live_room', params: {'p_room_id': uuid});
  }

  @override
  Stream<void> liveRoomsChanged() {
    final controller = StreamController<void>.broadcast();
    final channel = _client.channel('live-room-catalog').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'live_audio_rooms', callback: (_) { if (!controller.isClosed) controller.add(null); }).subscribe();
    controller.onCancel = () => _client.removeChannel(channel);
    return controller.stream;
  }

  @override
  Stream<String?> roomStatusStream(int roomId) {
    final controller = StreamController<String?>.broadcast();
    _setupRoomStatusChannel(roomId, controller);
    return controller.stream;
  }

  Future<void> _setupRoomStatusChannel(int roomId, StreamController<String?> controller) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    final row = await _client.from('live_audio_rooms').select('"Status"').eq('"Id"', uuid).maybeSingle();
    if (controller.isClosed) return;
    controller.add(row?['Status'] as String? ?? 'ended');
    final channel = _client.channel('live-room-status:$roomId').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'live_audio_rooms', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'Id', value: uuid), callback: (payload) { if (!controller.isClosed) controller.add(payload.eventType == PostgresChangeEvent.delete ? 'ended' : payload.newRecord['Status'] as String?); }).subscribe();
    controller.onCancel = () => _client.removeChannel(channel);
  }

  @override
  Future<List<String>> getCategories() async {
    final rows = await _client.rpc('get_live_categories');
    final names = (rows as List).map((r) => (r as Map)['name'] as String?).whereType<String>().where((n) => n.isNotEmpty).toList();
    return names.isEmpty ? liveCategories : names;
  }

  @override
  Future<List<Creator>> getCreators() async {
    final rows = (await _client.rpc('get_popular_creators', params: {'p_limit': 12}) as List);
    return List.generate(rows.length, (i) {
      final r = rows[i] as Map;
      return Creator(id: i + 1, name: r['full_name'] as String? ?? 'Creator', handle: '@${r['username'] as String? ?? 'creator${i + 1}'}', avatar: photoIdFromUrl(r['avatar_url'] as String? ?? ''), followers: '', category: '', verified: r['is_verified'] as bool? ?? false, podcasts: (r['podcast_count'] as num?)?.toInt() ?? 0);
    });
  }

  @override
  Future<void> joinRoom(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room not found.');
    await _client.rpc('join_live_room', params: {'p_room_id': uuid});
  }

  @override
  Future<void> leaveRoom(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
    await _client.rpc('leave_live_room', params: {'p_room_id': uuid});
  }

  @override
  Future<void> sendReaction(int roomId, {String type = 'heart'}) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room not found.');
    await _client.rpc('send_live_reaction', params: {'p_room_id': uuid, 'p_reaction_type': type});
  }

  @override
  Future<int> getReactionCount(int roomId) async {
    final row = await _client.from('live_audio_rooms').select('"ReactionCount"').eq('PublicId', roomId).maybeSingle();
    return (row?['ReactionCount'] as num?)?.toInt() ?? 0;
  }

  @override
  Stream<LiveRoomReaction> roomReactionsStream(int roomId) {
    final controller = StreamController<LiveRoomReaction>.broadcast();
    _setupReactions(roomId, controller);
    return controller.stream;
  }

  Future<void> _setupReactions(int roomId, StreamController<LiveRoomReaction> controller) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    final myId = _client.auth.currentUser?.id;
    final channel = _client.channel('live-room-reaction-events:$roomId').onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'live_room_reactions', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'RoomId', value: uuid), callback: (payload) {
      final row = payload.newRecord;
      if (myId != null && row['UserId'] == myId) return;
      if (!controller.isClosed) controller.add(LiveRoomReaction(userId: row['UserId'] as String? ?? '', type: row['ReactionType'] as String? ?? 'heart', createdAt: dbDateTime(row['CreatedAt']) ?? DateTime.now()));
    }).subscribe();
    controller.onCancel = () => _client.removeChannel(channel);
  }

  @override
  Future<void> sendMessage(int roomId, String text) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room not found.');
    final result = await _client.rpc('send_live_message', params: {'p_room_id': uuid, 'p_message': text.trim(), 'p_message_type': 'chat'});
    if (result is Map && result['ok'] == false) throw StateError(result['reason'] as String? ?? 'send_failed');
  }

  @override
  Stream<LiveRoomMessage> roomMessagesStream(int roomId) {
    final controller = StreamController<LiveRoomMessage>.broadcast();
    _setupMessages(roomId, controller);
    return controller.stream;
  }

  Future<void> _setupMessages(int roomId, StreamController<LiveRoomMessage> controller) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    final myId = _client.auth.currentUser?.id;
    final channel = _client.channel('live-room-message-events:$roomId').onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'live_room_messages', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'RoomId', value: uuid), callback: (payload) async {
      final row = payload.newRecord;
      final userId = row['UserId'] as String?;
      if (myId != null && userId == myId) return;
      final profile = userId == null ? null : await _client.from('profiles').select('display_name,avatar_url').eq('id', userId).maybeSingle();
      if (!controller.isClosed) controller.add(LiveRoomMessage(id: row['Id'] as String? ?? '', userId: userId ?? '', name: profile?['display_name'] as String? ?? 'Listener', avatar: photoIdFromUrl(profile?['avatar_url'] as String? ?? ''), text: row['Message'] as String? ?? '', type: row['MessageType'] as String? ?? 'chat', createdAt: dbDateTime(row['CreatedAt']) ?? DateTime.now()));
    }).subscribe();
    controller.onCancel = () => _client.removeChannel(channel);
  }

  @override
  Stream<LiveRoomStats> liveStatsStream(int roomId) {
    final controller = StreamController<LiveRoomStats>.broadcast();
    _setupStats(roomId, controller);
    return controller.stream;
  }

  Future<void> _setupStats(int roomId, StreamController<LiveRoomStats> controller) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    await _emitStats(roomId, uuid, controller);
    if (controller.isClosed) return;
    final channel = _client.channel('live-room-stats:$roomId').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'live_room_analytics', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'RoomId', value: uuid), callback: (_) { _emitStats(roomId, uuid, controller); }).subscribe();
    controller.onCancel = () => _client.removeChannel(channel);
  }

  Future<void> _emitStats(int roomId, String uuid, StreamController<LiveRoomStats> controller) async {
    if (controller.isClosed) return;
    final analytics = await _client.from('live_room_analytics').select('"PeakListeners","CurrentListeners","RoomDuration"').eq('RoomId', uuid).maybeSingle();
    final room = await _client.from('live_audio_rooms').select('"StartedAt","HostMicMuted","ListenerCount","HostCreatorId"').eq('"Id"', uuid).maybeSingle();
    final members = await _client.from('live_room_members').select('"UserId","Role","IsMuted"').eq('RoomId', uuid).isFilter('"LeftAt"', null);
    final listenerCount = (analytics?['CurrentListeners'] as num?)?.toInt() ?? (room?['ListenerCount'] as num?)?.toInt() ?? 0;
    final peak = (analytics?['PeakListeners'] as num?)?.toInt() ?? listenerCount;
    final hostId = room?['HostCreatorId'] as String?;
    final stageMembers = members.where((m) => m['Role'] == 'host' || m['Role'] == 'co_host' || m['Role'] == 'speaker').toList();
    if (hostId != null && !stageMembers.any((m) => m['UserId'] == hostId)) stageMembers.insert(0, {'UserId': hostId, 'Role': 'host', 'IsMuted': room?['HostMicMuted'] as bool? ?? false});
    final ids = stageMembers.map((m) => m['UserId'] as String).toSet().toList();
    final profiles = ids.isEmpty ? const [] : await _client.from('profiles').select('id,display_name,avatar_url').inFilter('id', ids);
    final byId = {for (final p in profiles) p['id'] as String: p};
    final speakers = stageMembers.map((m) {
      final uid = m['UserId'] as String;
      final p = byId[uid];
      return LiveSpeaker(id: uid, name: p?['display_name'] as String? ?? 'Speaker', avatar: photoIdFromUrl(p?['avatar_url'] as String? ?? ''), isHost: m['Role'] == 'host', speaking: m['Role'] == 'host' ? !(room?['HostMicMuted'] as bool? ?? false) : !(m['IsMuted'] as bool? ?? false));
    }).toList();
    controller.add(LiveRoomStats(listeners: listenerCount, peakListeners: peak, online: listenerCount + speakers.length, startedAt: dbDateTime(room?['StartedAt']) ?? DateTime.now(), network: NetworkQuality.excellent, hostSpeaking: !(room?['HostMicMuted'] as bool? ?? false), speakers: speakers));
  }

  @override
  Stream<LiveViewerEvent> liveViewerEvents(int roomId) {
    final controller = StreamController<LiveViewerEvent>.broadcast();
    _setupViewerEvents(roomId, controller);
    return controller.stream;
  }

  Future<void> _setupViewerEvents(int roomId, StreamController<LiveViewerEvent> controller) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    final rows = await _client.from('live_room_presence').select('"UserId"').eq('RoomId', uuid).eq('"Status"', 'online').limit(6);
    final ids = rows.map((r) => r['UserId'] as String).toList();
    if (ids.isNotEmpty) {
      final profiles = await _client.from('profiles').select('id,display_name,avatar_url').inFilter('id', ids);
      for (final p in profiles) controller.add(LiveViewerEvent(id: p['id'] as String, name: p['display_name'] as String? ?? 'Listener', avatar: photoIdFromUrl(p['avatar_url'] as String? ?? ''), joined: true, timestamp: DateTime.now()));
    }
    final channel = _client.channel('live-room-presence-events:$roomId').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'live_room_presence', filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'RoomId', value: uuid), callback: (payload) async {
      final row = payload.eventType == PostgresChangeEvent.delete ? payload.oldRecord : payload.newRecord;
      final uid = row['UserId'] as String?;
      if (uid == null) return;
      final p = await _client.from('profiles').select('display_name,avatar_url').eq('id', uid).maybeSingle();
      if (!controller.isClosed) controller.add(LiveViewerEvent(id: uid, name: p?['display_name'] as String? ?? 'Listener', avatar: photoIdFromUrl(p?['avatar_url'] as String? ?? ''), joined: payload.eventType != PostgresChangeEvent.delete && (row['Status'] as String? ?? 'online') == 'online', timestamp: DateTime.now()));
    }).subscribe();
    controller.onCancel = () => _client.removeChannel(channel);
  }
}

final liveRepositoryProvider = Provider<LiveRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) throw StateError('Supabase must be initialized for live rooms.');
  return SupabaseLiveRepository(client: client);
});
