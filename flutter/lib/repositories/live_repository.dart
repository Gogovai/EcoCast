import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';
import '../features/home/home_data.dart';
import '../features/live/live_data.dart';
import 'live_presence.dart';
import 'podcast_repository.dart' show photoIdFromUrl;

abstract class LiveRepository {
  Future<List<LiveRoom>> getLiveRooms({
    int limit = 50,
    int offset = 0,
    String? search,
    String? viewerId,
    String? category,
  });
  Future<LiveRoom> getLiveRoom(int id);
  Future<LiveRoom?> getActiveHostedRoom();
  Future<void> authorizeRoomEntry(int roomId);
  Future<String?> hostUserId(int roomId);
  Future<List<String>> getCategories();
  Future<List<Creator>> getCreators();
  Future<String?> roomUuid(int publicId);
  Future<void> heartbeatRoom(int roomId);
  Future<void> heartbeatPresence(int roomId);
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

class LiveRoomAccessException implements Exception {
  const LiveRoomAccessException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SupabaseLiveRepository implements LiveRepository {
  SupabaseLiveRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  Future<String?> _uuid(int publicId) async =>
      (await _client
              .from('live_audio_rooms')
              .select('"Id"')
              .eq('PublicId', publicId)
              .maybeSingle())?['Id']
          as String?;
  Future<LiveRoom> _mapRoom(Map<String, dynamic> r) async {
    final hostId = r['HostCreatorId'] as String?;
    String hostName = 'Host';
    String hostAvatar = '';
    if (hostId != null) {
      try {
        final p = await _client
            .from('profiles')
            .select('id,display_name,avatar_url')
            .eq('id', hostId)
            .maybeSingle();
        hostName = p?['display_name'] as String? ?? 'Host';
        hostAvatar = p?['avatar_url'] as String? ?? '';
      } catch (e) {
        debugPrint('[live_repository] profile lookup failed for $hostId: $e');
      }
    }
    return LiveRoom(
      id: (r['PublicId'] as num).toInt(),
      title: r['Title'] as String? ?? '',
      host: Creator(
        id: 0,
        name: hostName,
        handle: '@host',
        avatar: photoIdFromUrl(hostAvatar),
        followers: '',
        category: r['Category'] as String? ?? '',
        verified: false,
        podcasts: 0,
      ),
      category: r['Category'] as String? ?? '',
      listeners: (r['ListenerCount'] as num? ?? 0).toInt().toString(),
      pinnedMessage: '',
      coverUrl: r['CoverImageUrl'] as String?,
    );
  }

  @override
  Future<List<LiveRoom>> getLiveRooms({
    int limit = 50,
    int offset = 0,
    String? search,
    String? viewerId,
    String? category,
  }) async {
    List<dynamic> rows;
    try {
      rows = await _client.rpc(
        'get_live_rooms',
        params: {
          'p_category': category == null || category == 'All' ? null : category,
          'p_search': search?.trim().isEmpty == true ? null : search?.trim(),
          'p_viewer_id': viewerId,
          'p_limit': limit,
          'p_offset': offset,
        },
      );
    } catch (e) {
      debugPrint(
        '[live_repository] get_live_rooms RPC failed, falling back to direct query: $e',
      );
      var q = _client
          .from('live_audio_rooms')
          .select(
            '"PublicId","HostCreatorId","Title","Category","CoverImageUrl","ListenerCount","Description","Language"',
          )
          .eq('Status', 'live');
      if (category != null && category != 'All') q = q.eq('Category', category);
      if (search != null && search.trim().isNotEmpty)
        q = q.or(
          'Title.ilike.%${search.trim()}%,Description.ilike.%${search.trim()}%',
        );
      rows = await q
          .order('ListenerCount', ascending: false)
          .order('StartedAt', ascending: false)
          .range(offset, offset + limit - 1);
    }
    final maps = rows.cast<Map<String, dynamic>>();
    return Future.wait(maps.map(_mapRoom));
  }

  @override
  Future<LiveRoom> getLiveRoom(int id) async {
    final r = await _client
        .from('live_audio_rooms')
        .select(
          '"Id","PublicId","HostCreatorId","Title","Category","CoverImageUrl","ListenerCount","StartedAt","HostMicMuted"',
        )
        .eq('PublicId', id)
        .maybeSingle();
    if (r == null) throw StateError('Live room $id not found.');
    return _mapRoom(r);
  }

  @override
  Future<LiveRoom?> getActiveHostedRoom() async {
    final u = _client.auth.currentUser;
    if (u == null) return null;
    final r = await _client
        .from('live_audio_rooms')
        .select('"PublicId"')
        .eq('HostCreatorId', u.id)
        .eq('Status', 'live')
        .order('StartedAt', ascending: false)
        .limit(1)
        .maybeSingle();
    final id = (r?['PublicId'] as num?)?.toInt();
    return id == null ? null : getLiveRoom(id);
  }

  @override
  Future<void> authorizeRoomEntry(int roomId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const LiveRoomAccessException('Sign in to enter this live room.');
    }

    final room = await _client
        .from('live_audio_rooms')
        .select('"Id","HostCreatorId","IsLocked","Status"')
        .eq('PublicId', roomId)
        .maybeSingle();
    if (room == null || room['Status'] != 'live') {
      throw const LiveRoomAccessException(
        'This live room is unavailable or has ended.',
      );
    }

    final roomUuid = room['Id'] as String;
    final isHost = room['HostCreatorId'] == userId;
    if (!isHost && room['IsLocked'] == true) {
      throw const LiveRoomAccessException(
        'You do not have access to this live room.',
      );
    }

    final ban = await _client
        .from('live_room_bans')
        .select('room_id')
        .eq('room_id', roomUuid)
        .eq('user_id', userId)
        .maybeSingle();
    if (ban != null) {
      throw const LiveRoomAccessException(
        'You do not have access to this live room.',
      );
    }
  }

  @override
  Future<String?> hostUserId(int roomId) async =>
      (await _client
              .from('live_audio_rooms')
              .select('"HostCreatorId"')
              .eq('PublicId', roomId)
              .maybeSingle())?['HostCreatorId']
          as String?;
  @override
  Future<String?> roomUuid(int publicId) => _uuid(publicId);
  @override
  Future<void> heartbeatRoom(int roomId) async {
    final u = await _uuid(roomId);
    if (u != null)
      await _client.rpc('heartbeat_live_room', params: {'p_room_id': u});
  }

  @override
  Future<void> heartbeatPresence(int roomId) async {
    final u = await _uuid(roomId);
    if (u == null) return;
    try {
      await _client.rpc('heartbeat_live_presence', params: {'p_room_id': u});
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
      await _heartbeatPresenceDirect(u);
    }
  }

  /// Direct presence refresh for deployments that do not ship the
  /// heartbeat_live_presence RPC (PGRST202 / schema cache miss). Uses the
  /// per-user RLS policies on live_room_presence so listeners stay inside the
  /// presence window and counts/participant lists remain accurate.
  Future<void> _heartbeatPresenceDirect(String roomUuid) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    String? role;
    try {
      final member = await _client
          .from('live_room_members')
          .select('"Role"')
          .eq('RoomId', roomUuid)
          .eq('UserId', uid)
          .isFilter('"LeftAt"', null)
          .order('"JoinedAt"', ascending: false)
          .limit(1)
          .maybeSingle();
      role = member?['Role'] as String?;
    } catch (_) {
      role = null;
    }
    final now = DateTime.now().toUtc().toIso8601String();
    try {
      final updated = await _client
          .from('live_room_presence')
          .update({
            'Status': 'online',
            'Role': ?role,
            'LastSeen': now,
          })
          .eq('RoomId', roomUuid)
          .eq('UserId', uid)
          .select();
      if (updated.isNotEmpty) return;
    } on PostgrestException catch (_) {
      // Fall through to insert below.
    }
    try {
      await _client.from('live_room_presence').insert({
        'RoomId': roomUuid,
        'UserId': uid,
        'Status': 'online',
        'Role': ?role,
        'LastSeen': now,
      });
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
  }

  @override
  Stream<void> liveRoomsChanged() {
    final c = StreamController<void>.broadcast();
    final ch = _client
        .channel('live-room-catalog')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_audio_rooms',
          callback: (_) {
            if (!c.isClosed) c.add(null);
          },
        )
        .subscribe();
    c.onCancel = () => _client.removeChannel(ch);
    return c.stream;
  }

  @override
  Stream<String?> roomStatusStream(int roomId) {
    final c = StreamController<String?>.broadcast();
    _setupStatus(roomId, c);
    return c.stream;
  }

  Future<void> _setupStatus(int id, StreamController<String?> c) async {
    final u = await _uuid(id);
    if (u == null || c.isClosed) return;
    final r = await _client
        .from('live_audio_rooms')
        .select('"Status"')
        .eq('"Id"', u)
        .maybeSingle();
    if (c.isClosed) return;
    c.add(r?['Status'] as String? ?? 'ended');
    final ch = _client
        .channel('live-room-status:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_audio_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'Id',
            value: u,
          ),
          callback: (p) {
            if (!c.isClosed)
              c.add(
                p.eventType == PostgresChangeEvent.delete
                    ? 'ended'
                    : p.newRecord['Status'] as String?,
              );
          },
        )
        .subscribe();
    c.onCancel = () => _client.removeChannel(ch);
  }

  @override
  Future<List<String>> getCategories() async {
    final rows = await _client.rpc('get_live_categories') as List;
    final n = rows
        .map((r) => (r as Map)['name'] as String?)
        .whereType<String>()
        .toList();
    return n.isEmpty ? liveCategories : n;
  }

  @override
  Future<List<Creator>> getCreators() async {
    final rows = await _client.rpc(
      'get_popular_creators',
      params: {'p_limit': 12},
    ) as List;
    return List.generate(rows.length, (i) {
      final r = rows[i] as Map;
      return Creator(
        id: i + 1,
        name: r['full_name'] as String? ?? 'Creator',
        handle: '@${r['username'] as String? ?? 'creator${i + 1}'}',
        avatar: photoIdFromUrl(r['avatar_url'] as String? ?? ''),
        followers: '',
        category: '',
        verified: r['is_verified'] as bool? ?? false,
        podcasts: (r['podcast_count'] as num?)?.toInt() ?? 0,
      );
    });
  }

  @override
  Future<void> joinRoom(int roomId) async {
    final u = await _uuid(roomId);
    if (u == null) throw StateError('Live room not found.');
    await _client.rpc('join_live_room', params: {'p_room_id': u});
  }

  @override
  Future<void> leaveRoom(int roomId) async {
    final u = await _uuid(roomId);
    if (u != null)
      await _client.rpc('leave_live_room', params: {'p_room_id': u});
  }

  @override
  Future<void> sendReaction(int roomId, {String type = 'heart'}) async {
    final u = await _uuid(roomId);
    if (u == null) throw StateError('Live room not found.');
    await _client.rpc(
      'send_live_reaction',
      params: {'p_room_id': u, 'p_reaction_type': type},
    );
  }

  @override
  Future<int> getReactionCount(int roomId) async =>
      ((await _client
                  .from('live_audio_rooms')
                  .select('"ReactionCount"')
                  .eq('PublicId', roomId)
                  .maybeSingle())?['ReactionCount']
              as num?)
          ?.toInt() ??
      0;
  @override
  Stream<LiveRoomReaction> roomReactionsStream(int roomId) {
    final c = StreamController<LiveRoomReaction>.broadcast();
    _setupReactions(roomId, c);
    return c.stream;
  }

  Future<void> _setupReactions(
    int id,
    StreamController<LiveRoomReaction> c,
  ) async {
    final u = await _uuid(id);
    if (u == null || c.isClosed) return;
    final me = _client.auth.currentUser?.id;
    final ch = _client
        .channel('live-reaction-events:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_reactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: u,
          ),
          callback: (p) {
            final r = p.newRecord;
            if (me != null && r['UserId'] == me) return;
            if (!c.isClosed)
              c.add(
                LiveRoomReaction(
                  userId: r['UserId'] as String? ?? '',
                  type: r['ReactionType'] as String? ?? 'heart',
                  createdAt: dbDateTime(r['CreatedAt']) ?? DateTime.now(),
                ),
              );
          },
        )
        .subscribe();
    c.onCancel = () => _client.removeChannel(ch);
  }

  @override
  Future<void> sendMessage(int roomId, String text) async {
    final u = await _uuid(roomId);
    if (u == null) throw StateError('Live room not found.');
    final r = await _client.rpc(
      'send_live_message',
      params: {
        'p_room_id': u,
        'p_message': text.trim(),
        'p_message_type': 'chat',
      },
    );
    if (r is Map && r['ok'] == false)
      throw StateError(r['reason'] as String? ?? 'send_failed');
  }

  @override
  Stream<LiveRoomMessage> roomMessagesStream(int roomId) {
    final c = StreamController<LiveRoomMessage>.broadcast();
    _setupMessages(roomId, c);
    return c.stream;
  }

  Future<void> _setupMessages(
    int id,
    StreamController<LiveRoomMessage> c,
  ) async {
    final u = await _uuid(id);
    if (u == null || c.isClosed) return;
    final me = _client.auth.currentUser?.id;
    final ch = _client
        .channel('live-message-events:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: u,
          ),
          callback: (p) async {
            final r = p.newRecord;
            final uid = r['UserId'] as String?;
            if (me != null && uid == me) return;
            final profile = uid == null
                ? null
                : await _client
                      .from('profiles')
                      .select('display_name,avatar_url')
                      .eq('id', uid)
                      .maybeSingle();
            if (!c.isClosed)
              c.add(
                LiveRoomMessage(
                  id: r['Id'] as String? ?? '',
                  userId: uid ?? '',
                  name: profile?['display_name'] as String? ?? 'Listener',
                  avatar: photoIdFromUrl(
                    profile?['avatar_url'] as String? ?? '',
                  ),
                  text: r['Message'] as String? ?? '',
                  type: r['MessageType'] as String? ?? 'chat',
                  createdAt: dbDateTime(r['CreatedAt']) ?? DateTime.now(),
                ),
              );
          },
        )
        .subscribe();
    c.onCancel = () => _client.removeChannel(ch);
  }

  @override
  Stream<LiveRoomStats> liveStatsStream(int roomId) {
    final c = StreamController<LiveRoomStats>.broadcast();
    _setupStats(roomId, c);
    return c.stream;
  }

  Future<void> _setupStats(int id, StreamController<LiveRoomStats> c) async {
    final u = await _uuid(id);
    if (u == null || c.isClosed) return;
    await _emitStats(id, u, c);
    final ch = _client
        .channel('live-stats:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_audio_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'Id',
            value: u,
          ),
          callback: (_) => _emitStats(id, u, c),
        )
        .subscribe();
    final ch2 = _client
        .channel('live-stage:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_room_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: u,
          ),
          callback: (_) => _emitStats(id, u, c),
        )
        .subscribe();
    final ch3 = _client
        .channel('live-presence-stats:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_room_presence',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: u,
          ),
          callback: (_) => _emitStats(id, u, c),
        )
        .subscribe();
    c.onCancel = () {
      _client.removeChannel(ch);
      _client.removeChannel(ch2);
      _client.removeChannel(ch3);
    };
  }

  /// Reconcile room stats from the authoritative live sources the app already has:
  ///
  ///   - [live_room_presence] for currently connected users (excludes host),
  ///   - [live_room_members] for current stage participants,
  ///   - [live_audio_rooms] / [live_room_analytics] as a fallback projection only.
  ///
  /// This avoids stale database counts, host-inclusive listener counts, and
  /// double-counting from duplicate rows or reconnects.
  Future<void> _emitStats(
    int id,
    String u,
    StreamController<LiveRoomStats> c,
  ) async {
    if (c.isClosed) return;
    final results = await Future.wait<Object?>([
      _client
          .from('live_audio_rooms')
          .select('"StartedAt","HostMicMuted","ListenerCount","HostCreatorId"')
          .eq('"Id"', u)
          .maybeSingle(),
      _client
          .from('live_room_analytics')
          .select('"PeakListeners","CurrentListeners"')
          .eq('RoomId', u)
          .maybeSingle(),
      _client
          .from('live_room_members')
          .select('"UserId","Role","IsMuted","JoinedAt"')
          .eq('RoomId', u)
          .isFilter('"LeftAt"', null),
      _client
          .from('live_room_presence')
          .select('"UserId","Status","Role","LastSeen"')
          .eq('RoomId', u)
          .eq('"Status"', 'online')
          .gte(
            '"LastSeen"',
            DateTime.now().toUtc().subtract(livePresenceTtl).toIso8601String(),
          ),
    ]);
    final room = results[0] as Map<String, dynamic>?;
    final a = results[1] as Map<String, dynamic>?;
    final members = results[2] as List<dynamic>? ?? [];
    final presence = results[3] as List<dynamic>? ?? [];

    final hostId = room?['HostCreatorId'] as String?;
    final memberList = members.cast<Map<String, dynamic>>();
    final presenceRows = presence.cast<Map<String, dynamic>>();
    final connectedListeners = connectedListenerIds(
      presence: presenceRows,
      members: memberList,
      hostId: hostId,
    );
    final listenerCount = connectedListeners.length;
    final activeParticipantIds = activePresenceUserIds(presenceRows);

    // If the host is not already in the members list, include them as host so
    // the speaker panel still shows the creator.
    final stageSet = {
      for (final m in memberList)
        if (const {'host', 'co_host', 'speaker'}.contains(m['Role']) &&
            m['UserId'] is String &&
            activeParticipantIds.contains(m['UserId']))
          m['UserId'] as String,
    };
    if (hostId != null && !stageSet.contains(hostId)) {
      stageSet.add(hostId);
    }
    final peak = (a?['PeakListeners'] as num?)?.toInt() ?? listenerCount;

    // Build stage speakers from members, enriched with profiles.
    final stageRows = memberList.where((m) {
      final role = m['Role'] as String?;
      final uid = m['UserId'] as String?;
      return uid != null &&
          (role == 'host' || role == 'co_host' || role == 'speaker') &&
          stageSet.contains(uid);
    }).toList();
    stageRows.sort((a, b) {
      final aRole = a['Role'] as String?;
      final bRole = b['Role'] as String?;
      if (aRole == 'host') return -1;
      if (bRole == 'host') return 1;
      final aTime = a['JoinedAt']?.toString() ?? '';
      final bTime = b['JoinedAt']?.toString() ?? '';
      return aTime.compareTo(bTime);
    });

    final stageIds = stageRows.map((m) => m['UserId'] as String).toList();
    final profiles = stageIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : await _client
              .from('profiles')
              .select('id,display_name,avatar_url')
              .inFilter('id', stageIds);
    final byId = <String, Map<String, dynamic>>{};
    for (final p in profiles) {
      final id = p['id'] as String?;
      if (id != null) byId[id] = p;
    }

    final speakers = stageRows.map((m) {
      final uid = m['UserId'] as String;
      final p = byId[uid];
      final role = m['Role'] as String?;
      final isHost = role == 'host';
      final isMuted =
          (m['IsMuted'] as bool? ?? false) ||
          (isHost && (room?['HostMicMuted'] as bool? ?? false));
      return LiveSpeaker(
        id: uid,
        name: p?['display_name'] as String? ?? (isHost ? 'Host' : 'Speaker'),
        avatar: photoIdFromUrl(p?['avatar_url'] as String? ?? ''),
        isHost: isHost,
        speaking: !isMuted,
      );
    }).toList();

    if (!c.isClosed)
      c.add(
        LiveRoomStats(
          listeners: listenerCount,
          peakListeners: peak,
          online: listenerCount + speakers.length,
          startedAt: dbDateTime(room?['StartedAt']) ?? DateTime.now(),
          network: NetworkQuality.excellent,
          hostSpeaking: !(room?['HostMicMuted'] as bool? ?? false),
          speakers: speakers,
          currentListenerIds: connectedListeners.toList(),
        ),
      );
  }

  @override
  Stream<LiveViewerEvent> liveViewerEvents(int roomId) {
    final c = StreamController<LiveViewerEvent>.broadcast();
    _setupViewers(roomId, c);
    return c.stream;
  }

  Future<void> _setupViewers(
    int id,
    StreamController<LiveViewerEvent> c,
  ) async {
    final u = await _uuid(id);
    if (u == null || c.isClosed) return;
    final rows = await _client
        .from('live_room_presence')
        .select('"UserId"')
        .eq('RoomId', u)
        .eq('"Status"', 'online')
        .limit(10);
    final ids = rows.map((r) => r['UserId'] as String).toList();
    if (ids.isNotEmpty) {
      final ps = await _client
          .from('profiles')
          .select('id,display_name,avatar_url')
          .inFilter('id', ids);
      for (final p in ps) {
        if (!c.isClosed)
          c.add(
            LiveViewerEvent(
              id: p['id'] as String,
              name: p['display_name'] as String? ?? 'Listener',
              avatar: photoIdFromUrl(p['avatar_url'] as String? ?? ''),
              joined: true,
              timestamp: DateTime.now(),
            ),
          );
      }
    }
    final ch = _client
        .channel('live-presence:$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_room_presence',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: u,
          ),
          callback: (p) async {
            final r = p.eventType == PostgresChangeEvent.delete
                ? p.oldRecord
                : p.newRecord;
            final uid = r['UserId'] as String?;
            if (uid == null) return;
            final prof = await _client
                .from('profiles')
                .select('display_name,avatar_url')
                .eq('id', uid)
                .maybeSingle();
            if (!c.isClosed)
              c.add(
                LiveViewerEvent(
                  id: uid,
                  name: prof?['display_name'] as String? ?? 'Listener',
                  avatar: photoIdFromUrl(prof?['avatar_url'] as String? ?? ''),
                  joined:
                      p.eventType != PostgresChangeEvent.delete &&
                      (r['Status'] as String? ?? 'online') == 'online',
                  timestamp: DateTime.now(),
                ),
              );
          },
        )
        .subscribe();
    c.onCancel = () => _client.removeChannel(ch);
  }
}

final liveRepositoryProvider = Provider<LiveRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return SupabaseLiveRepository(client: client);
  return _NullLiveRepository();
});

/// Fallback when Supabase is not yet initialized (runs after runApp in
/// _backgroundInit).  Returns empty results so the UI renders a valid
/// empty state instead of crashing.
class _NullLiveRepository implements LiveRepository {
  static final _emptyLive = LiveRoom(
    id: 0,
    title: '',
    host: Creator(
      id: 0,
      name: '',
      handle: '',
      avatar: '',
      followers: '',
      category: '',
      verified: false,
      podcasts: 0,
    ),
    category: '',
    listeners: '0',
    pinnedMessage: '',
  );
  @override
  Future<List<LiveRoom>> getLiveRooms({
    int limit = 50,
    int offset = 0,
    String? search,
    String? viewerId,
    String? category,
  }) async => const [];
  @override
  Future<LiveRoom> getLiveRoom(int id) async => _emptyLive;
  @override
  Future<LiveRoom?> getActiveHostedRoom() async => null;

  @override
  Future<void> authorizeRoomEntry(int roomId) async {
    throw const LiveRoomAccessException(
      'Live rooms are unavailable in demo mode.',
    );
  }

  @override
  Future<String?> hostUserId(int roomId) async => null;
  @override
  Future<List<String>> getCategories() async => liveCategories;
  @override
  Future<List<Creator>> getCreators() async => const [];
  @override
  Future<String?> roomUuid(int publicId) async => null;
  @override
  Future<void> heartbeatRoom(int roomId) async {}
  @override
  Future<void> heartbeatPresence(int roomId) async {}
  @override
  Stream<void> liveRoomsChanged() => const Stream.empty();
  @override
  Stream<String?> roomStatusStream(int roomId) => Stream.value('ended');
  @override
  Stream<LiveRoomStats> liveStatsStream(int roomId) => const Stream.empty();
  @override
  Stream<LiveViewerEvent> liveViewerEvents(int roomId) => const Stream.empty();
  @override
  Future<void> joinRoom(int roomId) async {}
  @override
  Future<void> leaveRoom(int roomId) async {}
  @override
  Future<void> sendReaction(int roomId, {String type = 'heart'}) async {}
  @override
  Future<int> getReactionCount(int roomId) async => 0;
  @override
  Stream<LiveRoomReaction> roomReactionsStream(int roomId) =>
      const Stream.empty();
  @override
  Future<void> sendMessage(int roomId, String text) async {}
  @override
  Stream<LiveRoomMessage> roomMessagesStream(int roomId) =>
      const Stream.empty();
}
