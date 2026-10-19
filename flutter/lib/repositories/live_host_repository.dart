import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import '../features/home/home_data.dart' show Creator;
import '../features/live/live_data.dart';
import '../features/live/live_host_data.dart';
import 'live_presence.dart';
import 'podcast_repository.dart' show photoIdFromUrl;

/// Resolves the current user's stage state from the two server records that
/// describe it: their membership role and their latest call-in request.
///
/// The membership row is authoritative for *presence on stage*: leaving the
/// stage (or being demoted) sets `Role = 'listener'` but leaves the accepted
/// request row as `approved` history. Treating that history as proof of stage
/// presence resurrected the "Leave Stage" button on the next realtime member
/// event, so the resolved state must never map `approved` to `speaker` on its
/// own.
LiveStageStatus resolveLiveStageStatus({
  String? role,
  bool isMuted = false,
  String? requestStatus,
}) {
  if (role == 'host' || role == 'co_host' || role == 'speaker') {
    return LiveStageStatus(StageStatus.speaker, isMuted: isMuted);
  }
  switch (requestStatus) {
    case 'pending':
      return const LiveStageStatus(StageStatus.pending);
    case 'rejected':
      return const LiveStageStatus(StageStatus.rejected);
    default:
      // `approved` (already left/demoted) is history, not stage presence.
      return const LiveStageStatus(StageStatus.listener);
  }
}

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
  SupabaseLiveHostRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Live stage-status controllers, cached per room so the room screen's
  /// stream survives rebuilds and the repository can push optimistic updates
  /// (raise hand Ã¢â€ â€™ pending, cancel/leave Ã¢â€ â€™ listener) the moment the RPC
  /// succeeds, instead of waiting for a realtime round-trip.
  final Map<int, StreamController<LiveStageStatus>> _stageControllers = {};

  /// The subscribed realtime channel per room. Tracked so repeated
  /// [stageStatusStream] calls (provider re-subscriptions, multiple widgets)
  /// never open a second channel on the same realtime topic — a duplicate
  /// topic join silently kills event delivery for the whole channel.
  final Map<int, RealtimeChannel> _stageChannels = {};
  final Set<int> _stageChannelSetupInFlight = {};

  /// Last observed realtime subscription status, surfaced in the temporary
  /// stage debug tag so E2E runs can distinguish "no events" from
  /// "subscription never succeeded".
  static String stageChannelDebug = 'none';

  /// In-memory tracking of recording start times per room.
  /// Since the database doesn't have a recording_started_at column yet,
  /// we track this in memory. For production, add a column to
  /// live_audio_rooms to persist this across restarts.
  final Map<int, DateTime?> _recordingStartedAt = {};

  /// Resolves the app-facing PublicId to the DB uuid used by the live tables.
  Future<String?> _roomUuidByPublicId(int publicId) async {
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
        .from('live_audio_rooms')
        .select(
          '"Status","Title","Category","HostMicMuted","IsRecording","IsLocked","GiftsEnabled","StageRequestsEnabled","MaxSpeakers","GreetingMessage","CoverImageUrl","BackgroundAudioUrl","BackgroundAudioVolume","BackgroundAudioPlaying"',
        )
        .eq('"Id"', uuid)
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
    await _client.from('live_audio_rooms').update(values).eq('"Id"', uuid);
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

    return LiveRoom(
      id: publicId,
      title: title,
      host: Creator(
        id: 0,
        name:
            user.userMetadata?['full_name'] as String? ?? user.email ?? 'Host',
        handle: '@host',
        avatar: photoIdFromUrl(
          user.userMetadata?['avatar_url'] as String? ?? '',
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

  Future<void> _setupHostStateChannel(
    int roomId,
    StreamController<LiveHostState> controller,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null || controller.isClosed) return;
    await _emitHostState(roomId, uuid, controller);
    if (controller.isClosed) return;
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
          callback: (payload) async {
            await _emitHostState(roomId, uuid, controller);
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
          callback: (payload) async {
            await _emitHostState(roomId, uuid, controller);
          },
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
          callback: (payload) async {
            await _emitHostState(roomId, uuid, controller);
          },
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
          callback: (payload) async {
            await _emitHostState(roomId, uuid, controller);
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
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
        .eq('"Id"', uuid)
        .maybeSingle();
    final hostUuid = room?['HostCreatorId'] as String?;

    final rows = await _client
        .from('live_room_members')
        .select('"UserId","Role","IsMuted","JoinedAt"')
        .eq('RoomId', uuid)
        .isFilter('"LeftAt"', null);
    if (rows.isEmpty) return const [];

    final presenceRows = await _client
        .from('live_room_presence')
        .select('"UserId","Status","LastSeen"')
        .eq('RoomId', uuid)
        .eq('"Status"', 'online')
        .gte(
          '"LastSeen"',
          DateTime.now().toUtc().subtract(livePresenceTtl).toIso8601String(),
        );
    final activeIds = activePresenceUserIds(
      presenceRows.cast<Map<String, dynamic>>(),
    );
    final activeRows = rows
        .where(
          (row) =>
              row['UserId'] == hostUuid || activeIds.contains(row['UserId']),
        )
        .toList();
    if (activeRows.isEmpty) return const [];

    final membersById = <String, Map<String, dynamic>>{};
    for (final row in activeRows) {
      final id = row['UserId'] as String;
      final existing = membersById[id];
      if (existing == null ||
          (row['JoinedAt']?.toString() ?? '').compareTo(
                existing['JoinedAt']?.toString() ?? '',
              ) >
              0) {
        membersById[id] = Map<String, dynamic>.from(row);
      }
    }
    final userIds = membersById.keys.toList();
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

    return membersById.values.map((row) {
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
        .eq('"Id"', uuid);
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> endLive(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    // Delegate to end_live_room which cleans presence, updates analytics,
    // and verifies host authorization Ã¢â‚¬â€ a direct UPDATE skips all of that.
    await _client.rpc('end_live_room', params: {'p_room_id': uuid});
    return _fetchHostState(roomId, uuid);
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
    await _client.rpc(
      'invite_speaker',
      params: {'p_room_id': uuid, 'p_user_id': userId},
    );
    await _syncLiveKitParticipantRole(roomId, userId);
    _emitStageRemote(roomId, userId, StageStatus.speaker);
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
    _emitStageRemote(roomId, userId, StageStatus.listener);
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
    if (participantId.isNotEmpty) {
      _emitStageRemote(roomId, participantId, StageStatus.speaker);
    }
    return _fetchHostState(roomId, uuid);
  }

  /// Pushes the affected viewer's stage transition to the room's cached
  /// stage-status stream so other clients reconcile immediately from the same
  /// source of truth used by the local stream.
  void _emitStageRemote(int roomId, String userId, StageStatus status) {
    final controller = _stageControllers[roomId];
    if (controller == null || controller.isClosed) return;
    if (userId.isEmpty) return;
    // The cached controller belongs to *this client's* stage state. Host
    // actions target other participants (approve/remove/invite), and those
    // transitions reach the affected client through Realtime — pushing them
    // here would overwrite the host's own state with someone else's.
    if (userId != _client.auth.currentUser?.id) return;
    controller.add(LiveStageStatus(status));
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
    final request = await _client
        .from('live_speaker_requests')
        .select('user_id')
        .eq('room_id', uuid)
        .eq('id', requestId)
        .maybeSingle();
    final participantId = request?['user_id'] as String?;
    if (participantId != null && participantId.isNotEmpty) {
      _emitStageRemote(roomId, participantId, StageStatus.rejected);
    }
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<void> requestToSpeak(int roomId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) return;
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
    if (uuid == null) return;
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
    if (uuid == null) return;
    await _client.rpc('leave_stage', params: {'p_room_id': uuid});
    // The database role is now `listener`; reflect that locally before any
    // LiveKit permission sync so a failed sync can never leave the UI stuck
    // on stage.
    final userId = _client.auth.currentUser?.id;
    if (userId != null) {
      _emitStageRemote(roomId, userId, StageStatus.listener);
    }
    _emitStageLocal(roomId, StageStatus.listener);
    if (userId != null) {
      try {
        await _syncLiveKitParticipantRole(roomId, userId);
      } catch (_) {
        // Best-effort: the fresh-token reconnect path re-syncs LiveKit
        // permissions, and the DB role already denies publishing.
      }
    }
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
    if (role == 'speaker') {
      _emitStageRemote(roomId, userId, StageStatus.speaker);
    } else if (role == 'listener' || role == 'co_host' || role == 'host') {
      _emitStageRemote(roomId, userId, StageStatus.listener);
    }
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
    var ext = extension.toLowerCase();
    const allowedExt = ['jpg', 'jpeg', 'png', 'webp'];
    if (!allowedExt.contains(ext)) ext = 'jpg';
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

    // Preserve the canonical values so a rejected server-side publish does
    // not leave Realtime showing music as active when no track was published.
    final previous = await _client
        .from('live_audio_rooms')
        .select(
          '"BackgroundAudioUrl","BackgroundAudioVolume","BackgroundAudioPlaying"',
        )
        .eq('"Id"', uuid)
        .maybeSingle();

    await _patchRoom(roomId, {
      'BackgroundAudioUrl': url,
      'BackgroundAudioVolume': volume,
      'BackgroundAudioPlaying': shouldPlay,
    });

    try {
      // The agent is the only publisher; local just_audio playback would not
      // reach listeners and would double-play after the LiveKit track arrives.
      await _client.functions.invoke(
        'livekit-background-audio',
        body: {
          'room_id': roomId,
          'url': url,
          'volume': volume,
          'is_playing': shouldPlay,
        },
      );
    } catch (error) {
      if (previous != null) {
        try {
          await _patchRoom(roomId, {
            'BackgroundAudioUrl': previous['BackgroundAudioUrl'],
            'BackgroundAudioVolume': previous['BackgroundAudioVolume'],
            'BackgroundAudioPlaying': previous['BackgroundAudioPlaying'],
          });
        } catch (rollbackError) {
          // Keep the original publish error as the surfaced failure.
          debugPrint(
            '[live_host_repository] background audio rollback failed: $rollbackError',
          );
        }
      }
      rethrow;
    }

    return _fetchHostState(roomId, uuid);
  }

  /// Stream of the current user's stage state, rebuilt from their membership
  /// role and pending speaker request, kept live via Realtime on
  /// `live_room_members` + `live_speaker_requests`.
  @override
  Stream<LiveStageStatus> stageStatusStream(int roomId) {
    final controller = _stageControllers.putIfAbsent(
      roomId,
      () => StreamController<LiveStageStatus>.broadcast(),
    );
    if (!_stageChannels.containsKey(roomId) &&
        _stageChannelSetupInFlight.add(roomId)) {
      unawaited(
        _setupStageStatusChannel(roomId, controller).whenComplete(() {
          _stageChannelSetupInFlight.remove(roomId);
        }),
      );
    }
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
    final uuid = await _roomUuidByPublicId(roomId);
    final userId = _client.auth.currentUser?.id;
    if (uuid == null || userId == null || controller.isClosed) return;
    stageChannelDebug = '$roomId:creating';

    Future<void> emitCurrent() async {
      if (!controller.hasListener || controller.isClosed) return;
      // The join RPC closes prior memberships, but defensive: a legacy
      // duplicate active row would make `.maybeSingle()` throw a 406
      // (object+json requires exactly one row), so pin to the newest.
      final member = await _client
          .from('live_room_members')
          .select('"Role","IsMuted"')
          .eq('RoomId', uuid)
          .eq('UserId', userId)
          .isFilter('"LeftAt"', null)
          .order('"JoinedAt"', ascending: false)
          .limit(1)
          .maybeSingle();
      final role = member?['Role'] as String?;
      if (role == 'host' || role == 'co_host' || role == 'speaker') {
        controller.add(
          resolveLiveStageStatus(
            role: role,
            isMuted: member?['IsMuted'] as bool? ?? false,
          ),
        );
        return;
      }
      final request = await _client
          .from('live_speaker_requests')
          .select('status')
          .eq('room_id', uuid)
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      controller.add(
        resolveLiveStageStatus(
          role: role,
          requestStatus: request?['status'] as String?,
        ),
      );
    }

    // Providers subscribe asynchronously and re-subscribe when the room screen
    // is rebuilt. Re-emit the canonical state whenever a listener attaches so
    // an approval that landed while nobody was listening can never stick the
    // UI on a stale stage state.
    controller.onListen = () {
      unawaited(emitCurrent());
    };
    await emitCurrent();
    if (controller.isClosed) return;

    void onMemberChange(Map<String, dynamic> record) {
      if (record['UserId'] == userId) emitCurrent();
    }

    void onRequestChange(Map<String, dynamic> record) {
      if (record['user_id'] != userId) return;
      switch (record['status'] as String?) {
        case 'approved':
        case 'rejected':
        case 'pending':
          // Re-read the membership row: an `approved` request is terminal
          // history once the speaker leaves or is demoted, and only the member
          // role can prove whether they are still on stage.
          unawaited(emitCurrent());
        default:
          break;
      }
    }

    final channel = _client
        .channel('live-stage:$roomId')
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
          // Cancelled / withdrawn requests delete the row — back to listener.
          callback: (payload) {
            if (payload.oldRecord['user_id'] == userId) {
              controller.add(const LiveStageStatus(StageStatus.listener));
            }
          },
        );
    _stageChannels[roomId] = channel;

    Timer? resubscribeTimer;
    void scheduleResubscribe() {
      if (controller.isClosed || !controller.hasListener) return;
      resubscribeTimer?.cancel();
      resubscribeTimer = Timer(const Duration(seconds: 2), () {
        if (controller.isClosed || !controller.hasListener) return;
        if (identical(_stageChannels[roomId], channel)) {
          _stageChannels.remove(roomId);
        }
        try {
          unawaited(_client.removeChannel(channel));
        } catch (_) {}
        if (!_stageChannels.containsKey(roomId) &&
            _stageChannelSetupInFlight.add(roomId)) {
          unawaited(
            _setupStageStatusChannel(roomId, controller).whenComplete(() {
              _stageChannelSetupInFlight.remove(roomId);
            }),
          );
        }
      });
    }

    channel.subscribe((status, error) {
      stageChannelDebug = '$roomId:${status.name}';
      if (status == RealtimeSubscribeStatus.subscribed) {
        unawaited(emitCurrent());
      } else if (status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        // The socket can drop/rejoin while the room is open; re-establish a
        // fresh channel so approved stage changes keep arriving. Skipped once
        // the screen is gone (no listeners) or the room was left.
        scheduleResubscribe();
      }
    });
    controller.onCancel = () {
      resubscribeTimer?.cancel();
      _stageChannels.remove(roomId);
      stageChannelDebug = '$roomId:cancelled';
      try {
        unawaited(_client.removeChannel(channel));
      } catch (_) {}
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
    return SupabaseLiveHostRepository(client: client);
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
