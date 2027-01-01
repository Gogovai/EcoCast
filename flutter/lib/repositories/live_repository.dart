import '../core/share/content_key.dart';
import 'dart:async';
import 'live_refresh.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/utils/db_parse.dart';
import '../features/home/home_data.dart';
import '../features/live/live_data.dart';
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

  /// Returns the stored host ID after validating this viewer’s access.
  Future<String?> authorizeRoomEntry(int roomId);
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
  final _roomUuids = <int, String>{};

  Future<String?> _uuid(int publicId) async {
    final cached = _roomUuids[publicId];
    if (cached != null) return cached;
    final uuid =
        (await _client
                .from('live_audio_rooms')
                .select('"Id"')
                .eq('PublicId', publicId)
                .maybeSingle())?['Id']
            as String?;
    if (uuid != null) _rememberRoomUuid(publicId, uuid);
    return uuid;
  }

  void _rememberRoomUuid(int publicId, String uuid) {
    // Cache the stable identifier only. Authorization and status stay fresh.
    ContentKey.remember('live-room', publicId, uuid);
    _roomUuids.remove(publicId);
    _roomUuids[publicId] = uuid;
    if (_roomUuids.length > 64) _roomUuids.remove(_roomUuids.keys.first);
  }

  Future<LiveRoom> _mapRoom(Map<String, dynamic> r) async {
    final uuid = r['Id'];
    if (uuid is String) _rememberRoomUuid((r['PublicId'] as num).toInt(), uuid);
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
      description: r['Description'] as String? ?? '',
      host: Creator(
        userId: hostId ?? '',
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
      startedAt: dbDateTime(r['StartedAt']),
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
            '"Id","PublicId","HostCreatorId","Title","Category","CoverImageUrl","ListenerCount","Description","Language","StartedAt"',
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
          '"Id","PublicId","HostCreatorId","Title","Description","Category","CoverImageUrl","ListenerCount","StartedAt","HostMicMuted"',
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
  Future<String?> authorizeRoomEntry(int roomId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const LiveRoomAccessException('Sign in to enter this live room.');
    }

    final room = await _client
        .from('live_audio_rooms')
        .select('"Id","HostCreatorId","IsLocked","FollowersOnly","Status"')
        .eq('PublicId', roomId)
        .maybeSingle();
    if (room == null || room['Status'] != 'live') {
      throw const LiveRoomAccessException(
        'This live room is unavailable or has ended.',
      );
    }

    final roomUuid = room['Id'] as String;
    final hostId = room['HostCreatorId'] as String?;
    final isHost = hostId == userId;
    if (!isHost && room['IsLocked'] == true) {
      throw const LiveRoomAccessException(
        'You do not have access to this live room.',
      );
    }
    if (!isHost && room['FollowersOnly'] == true) {
      if (hostId == null) {
        throw const LiveRoomAccessException(
          'This room is restricted to the host\'s followers.',
        );
      }
      final follow = await _client
          .from('user_follows')
          .select('follower_id')
          .eq('follower_id', userId)
          .eq('following_id', hostId)
          .maybeSingle();
      if (follow == null) {
        throw const LiveRoomAccessException(
          'Follow the host to join this live room.',
        );
      }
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
    _rememberRoomUuid(roomId, roomUuid);
    return hostId;
  }

  @override
  Future<String?> roomUuid(int publicId) => _uuid(publicId);
  @override
  Future<void> heartbeatRoom(int roomId) async {
    final u = await _uuid(roomId);
    if (u != null)
      await _client.rpc('heartbeat_live_room', params: {'p_room_id': u});
  }

  @override
  Stream<void> liveRoomsChanged() {
    final c = StreamController<void>.broadcast();
    final changes = RoomChanges.catalog();
    final ch = _client
        .channel('live-room-catalog')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'live_audio_rooms',
          callback: (payload) {
            if (payload.eventType == PostgresChangeEvent.update &&
                !changes.changed(payload.newRecord)) return;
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
    unawaited(
      _setupStatus(roomId, c).catchError((Object error) {
        debugPrint('[live_room] room status lookup failed: $error');
      }),
    );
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
    final status = r?['Status'] as String?;
    if (status != null) c.add(status);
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

  // After a browser reload, reuse only an active membership owned by
  // the authenticated user. A fresh join otherwise replaces a speaker with
  // a listener. Room access and token checks still run on every entry.
  Future<void> resumeOrJoin(int roomId) async {
    final u = await _uuid(roomId);
    final user = _client.auth.currentUser?.id;
    if (u == null || user == null) throw StateError('No active session');
    final member = await _client.from('live_room_members')
        .select('Role')
        .eq('RoomId', u)
        .eq('UserId', user)
        .isFilter('LeftAt', null)
        .limit(1)
        .maybeSingle();
    if (member == null) await joinRoom(roomId);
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
    final controller = StreamController<LiveRoomStats>();
    RealtimeChannel? channel;
    Timer? timer;
    var stopped = false;
    final changes = RoomChanges(const ['HostMicMuted','Status','ListenerCount','SpeakerCount']);
    var fetching = false;
    var dirty = false;

    Future<void> start() async {
      try {
        final uuid = await _uuid(roomId);
        if (uuid == null || stopped) return;
        late void Function() schedule;
        Future<void> refresh() async {
          if (stopped) return;
          fetching = true;
          dirty = false;
          try {
            await _emitStats(roomId, uuid, controller);
          } catch (error) {
            debugPrint('[live_room] stats refresh failed: $error');
          } finally {
            fetching = false;
            if (dirty && !stopped) schedule();
          }
        }

        schedule = () {
          dirty = true;
          if (stopped || fetching || timer?.isActive == true) return;
          timer = Timer(const Duration(milliseconds: 750), refresh);
        };
        channel = _client
            .channel('live-stats:$roomId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'live_audio_rooms',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'Id',
                value: uuid,
              ),
              callback: (payload) {
                if (changes.changed(payload.newRecord)) schedule();
              },
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'live_room_members',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'RoomId',
                value: uuid,
              ),
              callback: (_) => schedule(),
            )
            .subscribe((status, _) {
              if (status == RealtimeSubscribeStatus.subscribed) schedule();
            });
        await refresh();
      } catch (error) {
        debugPrint('[live_room] stats subscription failed: $error');
      }
    }

    controller.onListen = start;
    controller.onCancel = () async {
      stopped = true;
      timer?.cancel();
      final active = channel;
      unawaited(controller.close());
      if (active != null) await _client.removeChannel(active);
    };
    return controller.stream;
  }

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
          .select('"UserId","LastSeen","Status"')
          .eq('RoomId', u),
    ]);
    final room = results[0] as Map<String, dynamic>?;
    final a = results[1] as Map<String, dynamic>?;
    final members = results[2] as List<dynamic>? ?? [];
    final presenceRows = results[3] as List<dynamic>? ?? [];
    final hostId = room?['HostCreatorId'] as String?;
    final memberList = members.cast<Map<String, dynamic>>();
    final presenceRecords = presenceRows.cast<Map<String, dynamic>>();
    final hasPresenceRecords = presenceRecords.isNotEmpty;
    final freshPresenceIds = freshLivePresenceIds(presenceRecords);
    final stage = memberList.where((m) {
      final role = m['Role'];
      if (role == 'host') return true;
      if (role != 'co_host' && role != 'speaker') return false;
      final userId = m['UserId'] as String?;
      return !hasPresenceRecords ||
          (userId != null && freshPresenceIds.contains(userId));
    }).toList();
    if (hostId != null && !stage.any((m) => m['UserId'] == hostId))
      stage.add({
        'UserId': hostId,
        'Role': 'host',
        'IsMuted': room?['HostMicMuted'] as bool? ?? false,
        'JoinedAt': '',
      });
    stage.sort((a, b) {
      if (a['Role'] == 'host') return -1;
      if (b['Role'] == 'host') return 1;
      final aTime = a['JoinedAt']?.toString() ?? '';
      final bTime = b['JoinedAt']?.toString() ?? '';
      return aTime.compareTo(bTime);
    });
    final stageIds = stage.map((m) => m['UserId'] as String).toSet();
    final activeListenerIds = memberList
        .where((m) => m['Role'] == 'listener')
        .map((m) => m['UserId'] as String?)
        .whereType<String>()
        .where((id) => id != hostId)
        .toSet();
    // A completely empty presence result can occur during legacy room startup
    // or a Realtime recovery; use active memberships as a temporary fallback.
    // Once presence records exist, count only members with a recent heartbeat.
    // This prevents force-closed or disconnected clients remaining online
    // forever merely because their membership row was not explicitly closed.
    final listeners = hasPresenceRecords
        ? activeListenerIds.intersection(freshPresenceIds).length
        : activeListenerIds.length;
    final peak = (a?['PeakListeners'] as num?)?.toInt() ?? listeners;
    final ids = stage.map((m) => m['UserId'] as String).toList();
    final ps = ids.isEmpty
        ? const []
        : await _client
              .from('profiles')
              .select('id,display_name,avatar_url')
              .inFilter('id', ids);
    final byId = {for (final p in ps) p['id'] as String: p};
    final speakers = stage.map((m) {
      final p = byId[m['UserId']];
      return LiveSpeaker(
        id: m['UserId'] as String,
        name: p?['display_name'] as String? ?? 'Speaker',
        avatar: photoIdFromUrl(p?['avatar_url'] as String? ?? ''),
        isHost: m['Role'] == 'host',
        speaking: m['Role'] == 'host'
            ? !(room?['HostMicMuted'] as bool? ?? false)
            : !(m['IsMuted'] as bool? ?? false),
      );
    }).toList();
    if (!c.isClosed)
      c.add(
        LiveRoomStats(
          listeners: listeners,
          peakListeners: peak,
          online: listeners + speakers.length,
          startedAt: dbDateTime(room?['StartedAt']) ?? DateTime.now(),
          network: NetworkQuality.unknown,
          hostSpeaking: !(room?['HostMicMuted'] as bool? ?? false),
          speakers: speakers,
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
  Future<String?> authorizeRoomEntry(int roomId) async {
    throw const LiveRoomAccessException(
      'Live rooms are unavailable in demo mode.',
    );
  }

  @override
  Future<List<String>> getCategories() async => liveCategories;
  @override
  Future<List<Creator>> getCreators() async => const [];
  @override
  Future<String?> roomUuid(int publicId) async => null;
  @override
  Future<void> heartbeatRoom(int roomId) async {}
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
