import 'dart:async';
import 'live_refresh.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import '../features/home/home_data.dart' show Creator;
import '../features/live/live_data.dart';
import '../features/live/live_host_data.dart';
import 'podcast_repository.dart' show photoIdFromUrl;
import 'background_audio_confirmation.dart';
import 'live_repository.dart' show liveRepositoryProvider;

/// Abstract interface for host/co-host live-room controls.
///
/// No backend calls yet Ã¢â‚¬â€ [MockLiveHostRepository] simulates the host state,
/// speaker requests and audience roster so the UI only ever talks to this
/// interface. Chat moderation (pin, mute, block, chat modes) is handled by
/// the existing `LiveCommentRepository`.
abstract class LiveHostRepository {
  /// Creates a new live room owned by the current user and starts it live
  /// immediately. Returns the created room with its app-facing id
  /// ([LiveRoom.id] = the DB `PublicId`) ready for the host panel.
  ///
  /// When [coverImageBytes] is provided it is uploaded to the public
  /// `covers` bucket and its URL is persisted on the room record
  /// (`live_audio_rooms."CoverImageUrl"`) so discovery can show the banner.
  Future<LiveRoom> createRoom({
    required String title,
    required String category,
    String description = '',
    List<String> tags = const [],
    Uint8List? coverImageBytes,
    String? coverImageExt,
  });

  /// Stream of host state snapshots (live, mic, recording, lock, title,
  /// category, stage). Emits immediately on listen.
  Stream<LiveHostState> hostStateStream(int roomId);

  /// Stream of viewers requesting to join the stage as speakers.
  Stream<SpeakerRequest> speakerRequestStream(int roomId);

  /// The current audience roster for moderation.
  Future<List<AudienceMember>> getAudience(int roomId);

  /// Audience analytics for the live session.
  Future<LiveRoomAnalytics> getAnalytics(int roomId);

  Future<LiveHostState> startLive(int roomId);
  Future<LiveHostState> endLive(int roomId);
  Future<void> confirmRoomEnd(int roomId);
  Future<LiveHostState> setMicMuted(int roomId, bool muted);
  Future<LiveHostState> setRecording(int roomId, bool recording);
  Future<LiveHostState> setRoomLocked(int roomId, bool locked);
  Future<LiveHostState> setRoomTitle(int roomId, String title);
  Future<LiveHostState> setRoomCategory(int roomId, String category);
  Future<LiveHostState> setGreetingMessage(int roomId, String message);

  /// Uploads a new room backdrop image and patches the room's cover URL.
  Future<LiveHostState> setRoomCover(
    int roomId,
    Uint8List imageBytes,
    String extension,
  );
  Future<LiveHostState> removeRoomCover(int roomId);
  Future<LiveHostState> setBackgroundAudio(
    int roomId, {
    required String? url,
    required double volume,
    required bool isPlaying,
  });

  Future<LiveHostState> inviteSpeaker(int roomId, String userId);
  Future<LiveHostState> removeSpeaker(int roomId, String userId);
  Future<LiveHostState> approveSpeakerRequest(int roomId, String requestId);
  Future<LiveHostState> rejectSpeakerRequest(int roomId, String requestId);

  /// Promotes / demotes a member between listener / speaker / co_host.
  Future<LiveHostState> setMemberRole(int roomId, String userId, String role);

  /// The current audience member requests to join the stage as a speaker.
  /// Emits a [SpeakerRequest] on [speakerRequestStream] so the host sees it
  /// land in the queue, and a pending [LiveStageStatus] on
  /// [stageStatusStream] so the requester's UI reflects it.
  Future<void> requestToSpeak(int roomId);

  /// Withdraws the current user's pending stage request.
  Future<void> cancelRequestToSpeak(int roomId);

  /// Leaves the stage as a speaker/co-host (back to listener).
  Future<void> leaveStage(int roomId);

  /// Stream of the current user's stage state in [roomId] (listener Ã¢â€ â€™
  /// pending Ã¢â€ â€™ speaker / rejected) driven by realtime member + request
  /// changes. Emits the current state immediately on listen.
  Stream<LiveStageStatus> stageStatusStream(int roomId);

  /// Toggles whether viewers can send gifts (server-enforced).
  Future<LiveHostState> setGiftsEnabled(int roomId, bool enabled);

  /// Toggles whether viewers can request to join the stage.
  Future<LiveHostState> setStageRequestsEnabled(int roomId, bool enabled);

  Future<LiveHostState> muteAudienceMember(int roomId, String userId);
  Future<LiveHostState> unmuteAudienceMember(int roomId, String userId);
  Future<LiveHostState> forceMuteAudienceMember(int roomId, String userId);
  Future<LiveHostState> removeAudienceMember(int roomId, String userId);
  Future<LiveHostState> blockUser(int roomId, String userId);
}
// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

/// Supabase-backed implementation of the host control panel.
///
/// Host state ([LiveHostState]) is rebuilt from `live_audio_rooms` +
/// `live_room_members` and kept live via Realtime postgres changes on both
/// tables. The speaker queue streams from `live_speaker_requests` inserts.
/// Every host action maps to either a room/member update (host-only RLS
/// policies) or a SECURITY DEFINER RPC (`approve_speaker_request`,
/// `reject_speaker_request`, `invite_speaker`, `request_to_speak`).
class SupabaseLiveHostRepository implements LiveHostRepository {
  SupabaseLiveHostRepository({SupabaseClient? client, this.resolveRoom})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final Future<String?> Function(int)? resolveRoom;

  /// Live stage-status controllers, cached per room so the room screen's
  /// stream survives rebuilds and the repository can push optimistic updates
  /// (raise hand Ã¢â€ â€™ pending, cancel/leave Ã¢â€ â€™ listener) the moment the RPC
  /// succeeds, instead of waiting for a realtime round-trip.
  final Map<int, StreamController<LiveStageStatus>> _stageControllers = {};

  /// In-memory tracking of recording start times per room.
  /// Since the database doesn't have a recording_started_at column yet,
  /// we track this in memory. For production, add a column to
  /// live_audio_rooms to persist this across restarts.
  final Map<int, DateTime?> _recordingStartedAt = {};

  /// Resolves the app-facing PublicId to the DB uuid used by the live tables.
  Future<String?> _roomUuidByPublicId(int publicId) async {
    final resolve = resolveRoom;
    if (resolve != null) return resolve(publicId);
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  /// Synchronizes the canonical database role with the active LiveKit
  /// participant. LiveKit Cloud revokes stale publish tokens on permission
  /// changes; client-side reconnect logic alone is not an authorization layer.
  Future<void> _syncLiveKitParticipantRole(
    int roomId,
    String participantId,
  ) async {
    final response = await _client.functions.invoke(
      'livekit-sync-participant-role',
      body: {'room_id': roomId, 'participant_id': participantId},
    );
    final data = response.data;
    if (data is Map && data['ok'] == false) {
      throw StateError(
        data['error'] as String? ??
            'LiveKit participant permissions could not be synchronized.',
      );
    }
  }

  Future<LiveHostState> _fetchHostState(int roomId, String uuid) async {
    final room = await _client
        .rpc('my_live_room_media', params: {'p_room': roomId})
        .select(
          '"Status","Title","Category","HostMicMuted","IsRecording","IsLocked","GiftsEnabled","StageRequestsEnabled","MaxSpeakers","GreetingMessage","CoverImageUrl","BackgroundAudioUrl","BackgroundAudioVolume","BackgroundAudioPlaying"',
        )
        .maybeSingle();
    if (room == null) {
      throw StateError('Live room $roomId not found.');
    }

    final members = await _client
        .from('live_room_members')
        .select('"UserId","Role","IsMuted","IsForceMuted"')
        .eq('RoomId', uuid)
        .isFilter('"LeftAt"', null);

    final stageUuids = members
        .where(
          (m) =>
              m['Role'] == 'host' ||
              m['Role'] == 'co_host' ||
              m['Role'] == 'speaker',
        )
        .map((m) => m['UserId'] as String)
        .toList();
    final stage = <LiveSpeaker>[];
    if (stageUuids.isNotEmpty) {
      // `profiles` is public-read; `users` RLS is owner-only.
      final profileRows = await _client
          .from('profiles')
          .select('id,display_name,avatar_url')
          .inFilter('id', stageUuids);
      final byId = {for (final u in profileRows) u['id'] as String: u};
      // Host first, then co-hosts, then speakers Ã¢â‚¬â€ matching the panel order.
      const roleOrder = ['host', 'co_host', 'speaker'];
      final sorted = members.where(
        (m) =>
            m['Role'] == 'host' ||
            m['Role'] == 'co_host' ||
            m['Role'] == 'speaker',
      );
      final ordered = sorted.toList()
        ..sort((a, b) {
          final ra = roleOrder.indexOf(a['Role'] as String);
          final rb = roleOrder.indexOf(b['Role'] as String);
          if (ra != rb) return ra.compareTo(rb);
          return (a['UserId'] as String).compareTo(b['UserId'] as String);
        });
      for (final m in ordered) {
        final uid = m['UserId'] as String;
        final u = byId[uid];
        stage.add(
          LiveSpeaker(
            id: uid,
            name: u?['display_name'] as String? ?? 'Speaker',
            avatar: photoIdFromUrl(u?['avatar_url'] as String? ?? ''),
            isHost: m['Role'] == 'host',
            speaking: !(m['IsMuted'] as bool? ?? false),
            isMuted: m['IsMuted'] as bool? ?? false,
            isForceMuted: m['IsForceMuted'] as bool? ?? false,
          ),
        );
      }
    }

    return _mapRoomState(room, stage);
  }

  LiveHostState _mapRoomState(Map<String, dynamic> room, List<LiveSpeaker> stage) {
    return LiveHostState(
      isLive: room['Status'] == 'live',
      micMuted: room['HostMicMuted'] as bool? ?? false,
      isRecording: room['IsRecording'] as bool? ?? false,
      locked: room['IsLocked'] as bool? ?? false,
      title: room['Title'] as String? ?? '',
      category: room['Category'] as String? ?? '',
      stage: stage,
      giftsEnabled: room['GiftsEnabled'] as bool? ?? true,
      stageRequestsEnabled: room['StageRequestsEnabled'] as bool? ?? true,
      maxSpeakers: (room['MaxSpeakers'] as num?)?.toInt() ?? 8,
      greetingMessage: room['GreetingMessage'] as String? ?? '',
      coverImageUrl: room['CoverImageUrl'] as String?,
      backgroundAudioUrl: room['BackgroundAudioUrl'] as String?,
      backgroundAudioVolume:
          (room['BackgroundAudioVolume'] as num?)?.toDouble() ?? 0.35,
      backgroundAudioPlaying: room['BackgroundAudioPlaying'] as bool? ?? false,
    );
  }

  Future<LiveHostState> _patchRoom(
    int roomId,
    Map<String, dynamic> values,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    await _client.from('live_audio_rooms').update(values).eq('Id', uuid);
    // If this is a recording change, use the method that includes in-memory recording start time
    if (values.containsKey('IsRecording')) {
      return _fetchHostStateWithRecordingStart(roomId);
    }
    return _fetchHostState(roomId, uuid);
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Create room Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<LiveRoom> createRoom({
    required String title,
    required String category,
    String description = '',
    List<String> tags = const [],
    Uint8List? coverImageBytes,
    String? coverImageExt,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Sign in to go live.');
    }

    // Upload the optional banner/flyer first so its URL can ride into the
    // `start_live_room` RPC and be persisted on the room record itself.
    String? coverUrl;
    if (coverImageBytes != null) {
      var ext = (coverImageExt ?? 'jpg').toLowerCase();
      // Defensive: never let a mangled extension corrupt the storage key
      // (older builds uploaded keys like `uid/1789.app/<uuid>`).
      const allowedExt = ['jpg', 'jpeg', 'png', 'webp'];
      if (!allowedExt.contains(ext) ||
          ext.contains('/') ||
          ext.contains('\\')) {
        ext = 'jpg';
      }
      final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      try {
        await _client.storage
            .from('covers')
            .uploadBinary(
              path,
              coverImageBytes,
              fileOptions: FileOptions(
                contentType: ext == 'png'
                    ? 'image/png'
                    : ext == 'webp'
                    ? 'image/webp'
                    : 'image/jpeg',
              ),
            );
        coverUrl = _client.storage.from('covers').getPublicUrl(path);
      } catch (_) {
        coverUrl = null;
      }
    }

    // Delegate to the start_live_room RPC which creates the room, inserts
    // the host member row, and seeds the analytics Ã¢â‚¬â€ a direct INSERT skips
    // those side-effects.
    final result = await _client.rpc(
      'start_live_room',
      params: {
        'p_title': title,
        'p_category': category,
        'p_description': description,
        'p_cover_image_url': coverUrl,
      },
    );
    if (result is! Map || result['ok'] != true) {
      final reason = result is Map ? result['reason'] : null;
      throw StateError(
        reason == 'not_creator'
            ? 'Only approved creators can go live.'
            : 'The live room could not be started.',
      );
    }
    final publicId = (result['public_id'] as num).toInt();

    // Room creation has already succeeded. A temporary profile read failure
    // must still let the host enter, with a placeholder until the UI refreshes.
    Map<String, dynamic>? profile;
    try {
      profile = await _client
          .from('profiles')
          .select('display_name,avatar_url')
          .eq('id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('[live_host_repository] Host profile lookup failed: $error');
    }

    return LiveRoom(
      id: publicId,
      title: title,
      host: Creator(
        id: 0,
        name:
            profile?['display_name'] as String? ??
            user.userMetadata?['full_name'] as String? ??
            'Host',
        handle: '@host',
        avatar: photoIdFromUrl(
          profile?['avatar_url'] as String? ?? '',
        ),
        followers: '',
        category: category,
        verified: false,
        podcasts: 0,
      ),
      category: category,
      listeners: '1',
      pinnedMessage: 'Welcome to $title \u2014 say hi in the chat!',
      coverUrl: coverUrl,
    );
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Realtime streams Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Stream<LiveHostState> hostStateStream(int roomId) {
    final controller = StreamController<LiveHostState>.broadcast();
    _setupHostStateChannel(roomId, controller);
    return controller.stream;
  }

  // Guests already get the stage from telemetry. Never ask the owner-only
  // media endpoint for guest settings or reload the roster on every event.
  Stream<LiveHostState> guestSettings(int roomId) {
    const fields = [
      'Status', 'Title', 'Category', 'HostMicMuted', 'IsRecording', 'IsLocked',
      'GiftsEnabled', 'StageRequestsEnabled', 'MaxSpeakers', 'GreetingMessage',
      'CoverImageUrl',
    ];
    final changes = RoomChanges(fields);
    final controller = StreamController<LiveHostState>();
    RealtimeChannel? channel;
    var stopped = false;
    late final RoomRefresh refresh;
    refresh = RoomRefresh(() async {
      try {
        final room = await _client.from('live_audio_rooms')
            .select(fields.join(',')).eq('PublicId', roomId).maybeSingle();
        if (!stopped && room != null) controller.add(_mapRoomState(room, const []));
      } catch (_) {
        // Keep the last settings snapshot during a transient failure.
      }
    });
    controller.onListen = () {
      channel = _client.channel('live-guest-settings:$roomId')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'live_audio_rooms',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'PublicId',
              value: roomId,
            ),
            callback: (payload) {
              if (changes.changed(payload.newRecord)) refresh.schedule();
            },
          )
          .subscribe((status, _) {
            if (status == RealtimeSubscribeStatus.subscribed) refresh.schedule();
          });
      unawaited(refresh.run());
    };
    controller.onCancel = () async {
      stopped = true;
      refresh.dispose();
      final active = channel;
      if (active != null) await _client.removeChannel(active);
    };
    return controller.stream;
  }

  Future<void> _setupHostStateChannel(
    int roomId,
    StreamController<LiveHostState> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    if (!controller.hasListener) return;
    final changes = RoomChanges(const [
      'Status','Title','Category','HostMicMuted','IsRecording','IsLocked',
      'GiftsEnabled','StageRequestsEnabled','MaxSpeakers','GreetingMessage',
      'CoverImageUrl','BackgroundAudioUrl','BackgroundAudioVolume',
      'BackgroundAudioPlaying',
    ]);
    final refresh = RoomRefresh(() => _emitHostState(roomId, uuid, controller));
    final channel = _client
        .channel('live-host:$roomId')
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
            if (changes.changed(payload.newRecord)) refresh.schedule();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (_) => refresh.schedule(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_room_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (_) => refresh.schedule(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'live_room_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (_) => refresh.schedule(),
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) refresh.schedule();
        });
    controller.onCancel = () {
      refresh.dispose();
      _client.removeChannel(channel);
    };
    await refresh.run();
  }

  Future<void> _emitHostState(
    int roomId,
    String uuid,
    StreamController<LiveHostState> controller,
  ) async {
    if (!controller.hasListener || controller.isClosed) return;
    try {
      controller.add(await _fetchHostState(roomId, uuid));
    } catch (error) {
      if (!controller.isClosed) controller.addError(error);
    }
  }

  @override
  Stream<SpeakerRequest> speakerRequestStream(int roomId) {
    final controller = StreamController<SpeakerRequest>.broadcast();
    _setupSpeakerRequestChannel(roomId, controller);
    return controller.stream;
  }

  Future<void> _setupSpeakerRequestChannel(
    int roomId,
    StreamController<SpeakerRequest> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    // Replay requests already pending so a fresh host session starts with a
    // populated queue (same pattern as the mock's on-listen replay).
    final pending = await _client
        .from('live_speaker_requests')
        .select('id,user_id,created_at')
        .eq('room_id', uuid)
        .eq('status', 'pending');
    for (final record in pending) {
      await _emitSpeakerRequest(roomId, controller, record);
    }
    if (controller.isClosed) return;
    final channel = _client
        .channel('live-speaker-requests:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_speaker_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: uuid,
          ),
          callback: (payload) async {
            await _emitSpeakerRequest(roomId, controller, payload.newRecord);
          },
        )
        // Rejected or approved requests change status Ã¢â€ â€™ remove from queue.
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_speaker_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: uuid,
          ),
          callback: (payload) {
            final status = payload.newRecord['status'] as String?;
            if (status != null && status != 'pending') {
              final id = payload.newRecord['id'] as String?;
              if (id != null) controller.add(SpeakerRequest.cancelled(id));
            }
          },
        )
        // Cancelled/withdrawn requests delete the row Ã¢â€ â€™ remove from queue.
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'live_speaker_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: uuid,
          ),
          callback: (payload) {
            final id = payload.oldRecord['id'] as String?;
            if (id != null) controller.add(SpeakerRequest.cancelled(id));
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  Future<void> _emitSpeakerRequest(
    int roomId,
    StreamController<SpeakerRequest> controller,
    Map<String, dynamic> record,
  ) async {
    if (!controller.hasListener || controller.isClosed) return;
    final userId = record['user_id'] as String?;
    if (userId == null) return;
    // Creator status and verification are exposed on public creator profiles;
    // the private `users.role` column is not needed here.
    final profile = await _client
        .from('profiles')
        .select('display_name,avatar_url')
        .eq('id', userId)
        .maybeSingle();
    final creatorProfile = await _client
        .from('creator_profiles')
        .select('user_id,is_verified')
        .eq('user_id', userId)
        .maybeSingle();
    controller.add(
      SpeakerRequest(
        id: record['id'] as String? ?? '',
        userId: userId,
        name: profile?['display_name'] as String? ?? 'Listener',
        avatar: photoIdFromUrl(profile?['avatar_url'] as String? ?? ''),
        timestamp: dbDateTime(record['created_at']) ?? DateTime.now(),
        isVerified: creatorProfile?['is_verified'] as bool? ?? false,
        isCreator: creatorProfile != null,
      ),
    );
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Audience + analytics Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<List<AudienceMember>> getAudience(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return const [];

    final room = await _client
        .from('live_audio_rooms')
        .select('"HostCreatorId"')
        .eq('Id', uuid)
        .maybeSingle();
    final hostUuid = room?['HostCreatorId'] as String?;

    final rows = await _client
        .from('live_room_members')
        .select('"UserId","Role","IsMuted","IsForceMuted","JoinedAt"')
        .eq('RoomId', uuid)
        .isFilter('"LeftAt"', null);
    if (rows.isEmpty) return const [];

    final userIds = rows.map((r) => r['UserId'] as String).toList();
    // `profiles` is public-read; `users` RLS is owner-only.
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,avatar_url')
        .inFilter('id', userIds);
    final byId = {for (final u in profileRows) u['id'] as String: u};
    final creatorRows = await _client
        .from('creator_profiles')
        .select('user_id,is_verified')
        .inFilter('user_id', userIds);
    final creatorById = {
      for (final creator in creatorRows) creator['user_id'] as String: creator,
    };

    // Follower ids of the host (followers-only gate display).
    final followers = <String>{};
    if (hostUuid != null) {
      final followRows = await _client
          .from('user_follows')
          .select('follower_id')
          .eq('following_id', hostUuid);
      for (final f in followRows) {
        followers.add(f['follower_id'] as String);
      }
    }

    return rows.map((row) {
      final uid = row['UserId'] as String;
      final role = row['Role'] as String? ?? 'listener';
      final user = byId[uid];
      final creator = creatorById[uid];
      return AudienceMember(
        id: uid,
        name: user?['display_name'] as String? ?? 'Listener',
        avatar: photoIdFromUrl(user?['avatar_url'] as String? ?? ''),
        role: role,
        onStage: role == 'host' || role == 'co_host' || role == 'speaker',
        muted: row['IsMuted'] as bool? ?? false,
        forceMuted: row['IsForceMuted'] as bool? ?? false,
        following: followers.contains(uid),
        isVerified: creator?['is_verified'] as bool? ?? false,
        isCreator: creator != null,
        joinedAt: dbDateTime(row['JoinedAt']),
      );
    }).toList();
  }

  @override
  Future<LiveRoomAnalytics> getAnalytics(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) {
      return const LiveRoomAnalytics(
        peakListeners: 0,
        totalListeners: 0,
        chatMessages: 0,
        reactions: 0,
        averageListenSeconds: 0,
      );
    }
    final row = await _client
        .from('live_room_analytics')
        .select(
          '"PeakListeners","CurrentListeners","TotalMessages","TotalReactions","AverageWatchTime"',
        )
        .eq('RoomId', uuid)
        .maybeSingle();
    final peak = (row?['PeakListeners'] as num?)?.toInt() ?? 0;
    return LiveRoomAnalytics(
      peakListeners: peak,
      totalListeners: peak,
      chatMessages: (row?['TotalMessages'] as num?)?.toInt() ?? 0,
      reactions: (row?['TotalReactions'] as num?)?.toInt() ?? 0,
      averageListenSeconds: (row?['AverageWatchTime'] as num?)?.toInt() ?? 0,
    );
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Host controls Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  @override
  Future<LiveHostState> startLive(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    await _client
        .from('live_audio_rooms')
        .update({'Status': 'live', 'StartedAt': DateTime.now().toUtc()})
        .eq('Id', uuid);
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> endLive(int roomId) async {
    final uuid = await _endRoom(roomId);
    return _fetchHostState(roomId, uuid);
  }

  // Closing the room must not depend on reading the audience after ending.
  @override
  Future<void> confirmRoomEnd(int roomId) async {
    await _endRoom(roomId);
  }

  Future<String> _endRoom(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    // Delegate to end_live_room which cleans presence, updates analytics,
    // and verifies host authorization Ã¢â‚¬â€ a direct UPDATE skips all of that.
    final response = await _client.rpc('end_live_room', params: {'p_room_id': uuid});
    if (response is! Map || response['ok'] != true) {
      // A successful HTTP response can still contain {ok:false}; never tell
      // the host the room ended when the authorization/state RPC rejected it.
      throw StateError(response is Map && response['reason'] != null
          ? 'Could not end live room: ${response['reason']}'
          : 'Could not confirm that the room ended.');
    }
    return uuid;
  }

  @override
  Future<LiveHostState> setMicMuted(int roomId, bool muted) =>
      _patchRoom(roomId, {'HostMicMuted': muted});

  @override
  Future<LiveHostState> setRecording(int roomId, bool recording) async {
    if (recording && _recordingStartedAt[roomId] == null) {
      _recordingStartedAt[roomId] = DateTime.now();
    } else if (!recording) {
      _recordingStartedAt[roomId] = null;
    }
    await _patchRoom(roomId, {'IsRecording': recording});
    return _fetchHostStateWithRecordingStart(roomId);
  }

  /// Fetches host state and includes the in-memory recording start time.
  Future<LiveHostState> _fetchHostStateWithRecordingStart(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final state = await _fetchHostState(roomId, uuid);
    return state.copyWith(recordingStartedAt: _recordingStartedAt[roomId]);
  }

  @override
  Future<LiveHostState> setRoomLocked(int roomId, bool locked) =>
      _patchRoom(roomId, {'IsLocked': locked});

  @override
  Future<LiveHostState> setRoomTitle(int roomId, String title) =>
      _patchRoom(roomId, {'Title': title});

  @override
  Future<LiveHostState> setRoomCategory(int roomId, String category) =>
      _patchRoom(roomId, {'Category': category});

  @override
  Future<LiveHostState> inviteSpeaker(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final result = await _client.rpc(
      'create_stage_invitation',
      params: {'p_room_id': uuid, 'p_user_id': userId},
    );
    if (result is Map && result['ok'] != true) {
      throw StateError(
        'Could not invite this listener to the stage: ${result['reason'] ?? 'unknown_error'}',
      );
    }
    // An invitation is only a request. Do not change the participant's
    // LiveKit permissions or stage role until the invitee explicitly accepts.
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> removeSpeaker(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    // Use set_member_role which decrements SpeakerCount Ã¢â‚¬â€ a direct UPDATE
    // on the member row would leave the room's SpeakerCount stale.
    await _client.rpc(
      'set_member_role',
      params: {'p_room_id': uuid, 'p_user_id': userId, 'p_role': 'listener'},
    );
    await _syncLiveKitParticipantRole(roomId, userId);
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> approveSpeakerRequest(
    int roomId,
    String requestId,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final request = await _client
        .from('live_speaker_requests')
        .select('user_id')
        .eq('room_id', uuid)
        .eq('id', requestId)
        .maybeSingle();
    final participantId = request?['user_id'] as String?;
    if (participantId == null || participantId.isEmpty) {
      throw StateError('Speaker request no longer exists.');
    }
    final result = await _client.rpc(
      'approve_speaker_request',
      params: {'p_room_id': uuid, 'p_request_id': requestId},
    );
    if (result is Map && result['ok'] == false) {
      final reason = result['reason'] as String? ?? 'approve_failed';
      throw StateError(switch (reason) {
        'not_authorized' => 'Only the host can approve speakers.',
        'request_not_found' => 'Request not found.',
        'not_pending' => 'Request already processed.',
        'not_member' => 'Listener has left the room.',
        'speaker_limit' => 'The stage is full.',
        _ => 'Could not approve this request.',
      });
    }
    await _syncLiveKitParticipantRole(roomId, participantId);
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> rejectSpeakerRequest(
    int roomId,
    String requestId,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final result = await _client.rpc(
      'reject_speaker_request',
      params: {'p_room_id': uuid, 'p_request_id': requestId},
    );
    if (result is Map && result['ok'] == false) {
      final reason = result['reason'] as String? ?? 'reject_failed';
      throw StateError(switch (reason) {
        'not_authorized' => 'Only the host can reject speakers.',
        'request_not_found' => 'Request not found.',
        'not_pending' => 'Request already processed.',
        _ => 'Could not reject this request.',
      });
    }
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<void> requestToSpeak(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final result = await _client.rpc(
      'request_to_speak',
      params: {'p_room_id': uuid},
    );
    if (result is Map && result['ok'] == false) {
      final reason = result['reason'] as String? ?? 'request_failed';
      throw StateError(switch (reason) {
        'stage_requests_disabled' => 'Call-in is turned off right now.',
        'speaker_limit' => 'The stage is full. Try again later.',
        'already_pending' => 'Your call-in request is already pending.',
        'already_speaker' => 'You are already on stage.',
        'not_member' => 'Join the room before requesting to speak.',
        'banned' => 'You cannot call in from this room.',
        'room_locked' => 'This room is locked.',
        'not_live' => 'The live room is no longer active.',
        _ => 'Could not send your call-in request.',
      });
    }
    // Only enter Pending after the server accepted the request.
    _emitStageLocal(roomId, StageStatus.pending);
  }

  @override
  Future<void> cancelRequestToSpeak(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final result = await _client.rpc(
      'cancel_speaker_request',
      params: {'p_room_id': uuid},
    );
    if (result is Map && result['ok'] == false) {
      throw StateError('Could not cancel the call-in request.');
    }
    _emitStageLocal(roomId, StageStatus.listener);
  }

  @override
  Future<void> leaveStage(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final result = await _client.rpc('leave_stage', params: {'p_room_id': uuid});
    if (result is Map && result['ok'] == false) {
      throw StateError('Could not leave the stage: ${result['reason'] ?? 'unknown_error'}');
    }
    final userId = _client.auth.currentUser?.id;
    if (userId != null) await _syncLiveKitParticipantRole(roomId, userId);
    _emitStageLocal(roomId, StageStatus.listener);
  }

  @override
  Future<LiveHostState> setMemberRole(
    int roomId,
    String userId,
    String role,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final result = await _client.rpc(
      'set_member_role',
      params: {'p_room_id': uuid, 'p_user_id': userId, 'p_role': role},
    );
    if (result is Map && result['ok'] == false) {
      final reason = result['reason'] as String? ?? 'role_change_failed';
      throw StateError(switch (reason) {
        'speaker_limit' => 'The stage is full.',
        'not_authorized' => 'Only the host can change member roles.',
        'cannot_change_host' => 'The host role cannot be changed.',
        'invalid_role' => 'That role is not available.',
        _ => 'Could not change the member role.',
      });
    }
    await _syncLiveKitParticipantRole(roomId, userId);
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> setGiftsEnabled(int roomId, bool enabled) =>
      _patchRoom(roomId, {'GiftsEnabled': enabled});

  @override
  Future<LiveHostState> setGreetingMessage(int roomId, String message) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final result = await _client.rpc(
      'set_live_room_greeting',
      params: {'p_room_id': uuid, 'p_message': message.trim()},
    );
    if (result is Map && result['ok'] == false) {
      throw StateError('The room greeting could not be saved.');
    }
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> setStageRequestsEnabled(int roomId, bool enabled) =>
      _patchRoom(roomId, {'StageRequestsEnabled': enabled});

  @override
  Future<LiveHostState> setRoomCover(
    int roomId,
    Uint8List imageBytes,
    String extension,
  ) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in to update the room backdrop.');
    if (imageBytes.isEmpty) {
      throw StateError('The selected room backdrop is empty.');
    }
    if (imageBytes.lengthInBytes > 10 * 1024 * 1024) {
      throw StateError('Room backdrops must be 10 MB or smaller.');
    }
    final ext = extension.trim().toLowerCase().replaceFirst('.', '');
    const allowedExt = {'jpg', 'jpeg', 'png', 'webp'};
    if (!allowedExt.contains(ext)) {
      // Do not rename HEIC/GIF bytes to JPEG: the Storage MIME and file
      // contents would disagree, causing broken images on other devices.
      throw StateError('Unsupported backdrop format. Choose JPG, PNG or WebP.');
    }
    final path =
        '${user.id}/room-cover-${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _client.storage
        .from('covers')
        .uploadBinary(
          path,
          imageBytes,
          fileOptions: FileOptions(
            contentType: ext == 'png'
                ? 'image/png'
                : ext == 'webp'
                ? 'image/webp'
                : 'image/jpeg',
          ),
        );
    final url = _client.storage.from('covers').getPublicUrl(path);
    return _patchRoom(roomId, {'CoverImageUrl': url});
  }

  @override
  Future<LiveHostState> removeRoomCover(int roomId) =>
      _patchRoom(roomId, {'CoverImageUrl': null});

  @override
  Future<LiveHostState> setBackgroundAudio(
    int roomId, {
    required String? url,
    required double volume,
    required bool isPlaying,
  }) async {
    final uri = url == null ? null : Uri.tryParse(url);
    final isLocalHttp =
        uri?.scheme == 'http' &&
        const {'localhost', '127.0.0.1', '::1'}.contains(uri?.host);
    if (url != null && uri?.scheme != 'https' && !isLocalHttp) {
      throw ArgumentError.value(url, 'url', 'Must be an HTTPS audio URL.');
    }
    if (!volume.isFinite || volume < 0 || volume > 1) {
      throw RangeError.range(volume, 0, 1, 'volume');
    }

    final shouldPlay = isPlaying && url != null;
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');

    final previous = await _client
        .rpc('my_live_room_media', params: {'p_room': roomId})
        .select(
          '"BackgroundAudioUrl","BackgroundAudioPlaying"',
        )
        .maybeSingle();

    final previousUrl = previous?['BackgroundAudioUrl'] as String?;
    final previousPlaying = previous?['BackgroundAudioPlaying'] == true;
    // A volume slider update should not trigger a fresh download/decode of the
    // same song. Keep play/pause and track selection as separate commands.
    final action = shouldPlay && previousPlaying && previousUrl == url
        ? 'volume'
        : shouldPlay
        ? 'play'
        : 'pause';

    // With no selected track there is no worker playback to change.
    if (url != null || previousUrl != null || previousPlaying) {
      // The agent is the only publisher; local just_audio playback would not
      // reach listeners and would double-play after the LiveKit track arrives.
      try {
        final response = await _client.functions.invoke(
          'livekit-background-audio',
          body: {
            'room_id': roomId,
            'url': url,
            'volume': volume,
            'is_playing': shouldPlay,
            'action': action,
          },
        );
        // A 2xx response is not proof that an agent actually published audio.
        if (response.data is! Map || response.data['ok'] != true) {
          throw StateError(
            'Room music was not confirmed by LiveKit. Try again.',
          );
        }
      } on FunctionsHttpException catch (error) {
        // Cold start may exceed one 25-second Edge request even though the
        // worker eventually publishes. Poll the *same* signed command rather
        // than starting a second download/dispatch or asking for a reupload.
        // Non-retryable errors (including 401, configuration, 403 and 500)
        // propagate without changing the saved room state.
        final commandId = pendingBackgroundAudioCommandId(error);
        if (commandId == null) {
          final message = backgroundAudioFailureMessage(error);
          if (message != null) throw StateError(message);
          rethrow;
        }
        await waitForBackgroundAudioConfirmation(
          maxAttempts: url?.contains('/bg-music/') == true ? 180 : 20,
          check: () async {
            final status = await _client.functions.invoke(
              'livekit-background-audio',
              body: {
                'room_id': roomId,
                'url': url,
                'volume': volume,
                'is_playing': shouldPlay,
                'action': 'status',
                'command_id': commandId,
              },
            );
            if (status.data is! Map) {
              throw StateError('The LiveKit audio status response was invalid.');
            }
            return Map<String, dynamic>.from(status.data as Map);
          },
        );
      }
    }

    // Realtime should see only the state acknowledged by the audio worker.
    return _patchRoom(roomId, {
      'BackgroundAudioUrl': url,
      'BackgroundAudioVolume': volume,
      'BackgroundAudioPlaying': shouldPlay,
    });
  }

  /// Stream of the current user's stage state, rebuilt from their membership
  /// role and pending speaker request, kept live via Realtime on
  /// `live_room_members` + `live_speaker_requests`.
  @override
  Stream<LiveStageStatus> stageStatusStream(int roomId) {
    final controller = _stageControllers.putIfAbsent(roomId, () {
      late final StreamController<LiveStageStatus> stream;
      stream = StreamController<LiveStageStatus>.broadcast(
        onListen: () => unawaited(_setupStageStatusChannel(roomId, stream)),
      );
      return stream;
    });
    return controller.stream;
  }

  /// Pushes an optimistic stage-state change to the room's cached stream so
  /// the UI reacts instantly to the caller's own action (request/cancel/
  /// leave). Realtime still reconciles the canonical state for other devices.
  void _emitStageLocal(int roomId, StageStatus status) {
    final controller = _stageControllers[roomId];
    if (controller == null || controller.isClosed || !controller.hasListener) {
      return;
    }
    controller.add(LiveStageStatus(status));
  }

  Future<void> _setupStageStatusChannel(
    int roomId,
    StreamController<LiveStageStatus> controller,
  ) async {
    debugPrint('[stage] setup invoked room=$roomId');
    final uuid = await _roomUuidByPublicId(roomId);
    final userId = _client.auth.currentUser?.id;
    debugPrint(
      '[stage] setup room=$roomId uuid=$uuid user=$userId '
      'closed=${controller.isClosed}',
    );
    if (uuid == null || userId == null || controller.isClosed || !controller.hasListener) return;

    var revision = 0;
    bool disposed = false;
    Future<void> emitCurrent() async {
      final current = ++revision;
      bool stale() => disposed || current != revision || controller.isClosed || !controller.hasListener;
      if (!controller.hasListener || controller.isClosed) return;
      try {
        // The join RPC closes prior memberships, but defensive: a legacy
        // duplicate active row would make `.maybeSingle()` throw a 406
        // (object+json requires exactly one row), so pin to the newest.
        final member = await _client
            .from('live_room_members')
            .select('"Role","IsMuted","IsForceMuted"')
            .eq('RoomId', uuid)
            .eq('UserId', userId)
            .isFilter('"LeftAt"', null)
            .order('"JoinedAt"', ascending: false)
            .limit(1)
            .maybeSingle();
        if (stale()) return;
        final role = member?['Role'] as String?;
        if (role == 'host' || role == 'co_host' || role == 'speaker') {
          debugPrint('[stage] emit room=$roomId role=$role');
          controller.add(
            LiveStageStatus(
              StageStatus.speaker,
              isMuted: (member?['IsMuted'] as bool? ?? false) ||
                  (member?['IsForceMuted'] as bool? ?? false),
            ),
          );
          return;
        }
        final pending = await _client
            .from('live_speaker_requests')
            .select('status')
            .eq('room_id', uuid)
            .eq('user_id', userId)
            .eq('status', 'pending')
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (stale()) return;
        debugPrint(
          '[stage] emit room=$roomId role=$role pending=${pending != null}',
        );
        controller.add(
          pending == null
              ? const LiveStageStatus(StageStatus.listener)
              : const LiveStageStatus(StageStatus.pending),
        );
      } catch (error) {
        debugPrint('[stage] emit failed room=$roomId: $error');
        // A transient read must not prevent realtime subscription.
      }
    }

    unawaited(emitCurrent());
    if (controller.isClosed) return;

    void onMemberChange(Map<String, dynamic> record) {
      debugPrint(
        '[stage] member event room=$roomId user=${record['UserId']} '
        'keys=${record.keys.take(4).toList()}',
      );
      if (record['UserId'] == userId) emitCurrent();
    }

    void onRequestChange(Map<String, dynamic> record) {
      debugPrint(
        '[stage] request event room=$roomId user=${record['user_id']} '
        'status=${record['status']}',
      );
      if (record['user_id'] != userId) return;
      switch (record['status'] as String?) {
        case 'approved':
          // Approval and membership changes can arrive on separate Realtime
          // channels. Re-read the canonical membership before granting a mic,
          // including host-enforced mute flags.
          unawaited(emitCurrent());
        case 'rejected':
          controller.add(const LiveStageStatus(StageStatus.rejected));
        case 'pending':
          controller.add(const LiveStageStatus(StageStatus.pending));
        default:
          break;
      }
    }

    final channel = _client
        .channel('live-stage-status:$roomId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_room_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) => onMemberChange(payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_room_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'RoomId',
            value: uuid,
          ),
          callback: (payload) => onMemberChange(payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'live_speaker_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: uuid,
          ),
          callback: (payload) => onRequestChange(payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'live_speaker_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: uuid,
          ),
          callback: (payload) => onRequestChange(payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'live_speaker_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: uuid,
          ),
          // Cancelled / withdrawn requests delete the row Ã¢â€ â€™ back to listener.
          callback: (payload) {
            if (payload.oldRecord['user_id'] == userId) {
              unawaited(emitCurrent());
            }
          },
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) unawaited(emitCurrent());
        });
    // Also reconcile missed notifications after a mobile network handoff.
    final reconciliation = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!disposed && controller.hasListener) unawaited(emitCurrent());
    });
    controller.onCancel = () {
      disposed = true;
      reconciliation.cancel();
      _stageControllers.remove(roomId);
      _client.removeChannel(channel);
    };
  }

  @override
  Future<LiveHostState> muteAudienceMember(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    // Server-validated stage control: the mute_speaker RPC only touches
    // active speakers/co-hosts and is the Podbean 'Mute them' control.
    final res = await _client.rpc(
      'mute_speaker',
      params: {'p_room_id': uuid, 'p_user_id': userId, 'p_muted': true},
    );
    if (res is Map && res['ok'] != true && res['reason'] != 'not_speaker') {
      throw StateError('Could not mute audience member: ${res["reason"]}');
    }
    if (res is Map && res['ok'] == true) {
      await _syncLiveKitParticipantRole(roomId, userId);
      return _fetchHostState(roomId, uuid);
    }
    // Not on stage (listener): persist the mute, then revoke any stale publish
    // grant from an old token/connection as a defense-in-depth measure.
    final updated = await _patchMember(roomId, userId, {'IsMuted': true});
    await _syncLiveKitParticipantRole(roomId, userId);
    return updated;
  }

  @override
  Future<LiveHostState> unmuteAudienceMember(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final res = await _client.rpc(
      'mute_speaker',
      params: {'p_room_id': uuid, 'p_user_id': userId, 'p_muted': false},
    );
    if (res is Map && res['ok'] != true && res['reason'] != 'not_speaker') {
      throw StateError('Could not unmute audience member: ${res["reason"]}');
    }
    if (res is Map && res['ok'] == true) {
      final updated = await _patchMember(roomId, userId, {
        'IsForceMuted': false,
      });
      await _syncLiveKitParticipantRole(roomId, userId);
      return updated;
    }
    final updated = await _patchMember(roomId, userId, {
      'IsMuted': false,
      'IsForceMuted': false,
    });
    await _syncLiveKitParticipantRole(roomId, userId);
    return updated;
  }

  @override
  Future<LiveHostState> forceMuteAudienceMember(
    int roomId,
    String userId,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    final res = await _client.rpc(
      'mute_speaker',
      params: {'p_room_id': uuid, 'p_user_id': userId, 'p_muted': true},
    );
    if (res is Map && res['ok'] != true && res['reason'] != 'not_speaker') {
      throw StateError(
        'Could not force-mute audience member: ${res["reason"]}',
      );
    }
    final updated = await _patchMember(roomId, userId, {
      'IsMuted': true,
      'IsForceMuted': true,
    });
    await _syncLiveKitParticipantRole(roomId, userId);
    return updated;
  }

  @override
  Future<LiveHostState> removeAudienceMember(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    // disconnect_speaker is the Podbean 'Disconnect' control: demotes the
    // speaker, releases their call-in slot, and emits the stage event.
    final res = await _client.rpc(
      'disconnect_speaker',
      params: {'p_room_id': uuid, 'p_user_id': userId},
    );
    final ok = res is Map && res['ok'] == true;
    final reason = res is Map ? res['reason'] as String? : null;
    if (ok || reason == 'not_speaker') {
      // A kicked listener (not on stage) still has to leave the room.
      if (reason == 'not_speaker') {
        await _client
            .from('live_room_members')
            .delete()
            .eq('RoomId', uuid)
            .eq('UserId', userId);
      }
      await _syncLiveKitParticipantRole(roomId, userId);
      return _fetchHostState(roomId, uuid);
    }
    throw StateError('Could not remove member: $reason');
  }

  @override
  Future<LiveHostState> blockUser(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    await _client.from('live_room_bans').upsert({
      'room_id': uuid,
      'user_id': userId,
      'reason': 'blocked',
    }, ignoreDuplicates: true);
    await _client
        .from('live_room_members')
        .delete()
        .eq('RoomId', uuid)
        .eq('UserId', userId);
    await _syncLiveKitParticipantRole(roomId, userId);
    return _fetchHostState(roomId, uuid);
  }

  Future<LiveHostState> _patchMember(
    int roomId,
    String userId,
    Map<String, dynamic> values,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    await _client
        .from('live_room_members')
        .update(values)
        .eq('RoomId', uuid)
        .eq('UserId', userId);
    return _fetchHostState(roomId, uuid);
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod providers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final liveHostRepositoryProvider = Provider<LiveHostRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseLiveHostRepository(
      client: client,
      resolveRoom: ref.watch(liveRepositoryProvider).roomUuid,
    );
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError(
      'Supabase is not configured. Build with production credentials.',
    );
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
