import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';
import '../features/home/home_data.dart' show Creator, mockCreators;
import '../features/live/live_data.dart';
import '../features/live/live_host_data.dart';
import 'podcast_repository.dart' show photoIdFromUrl;

/// Abstract interface for host/co-host live-room controls.
///
/// No backend calls yet — [MockLiveHostRepository] simulates the host state,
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

  /// Stream of the current user's stage state in [roomId] (listener →
  /// pending → speaker / rejected) driven by realtime member + request
  /// changes. Emits the current state immediately on listen.
  Stream<LiveStageStatus> stageStatusStream(int roomId);

  /// Toggles whether viewers can send gifts (server-enforced).
  Future<LiveHostState> setGiftsEnabled(int roomId, bool enabled);

  /// Toggles whether viewers can request to join the stage.
  Future<LiveHostState> setStageRequestsEnabled(int roomId, bool enabled);

  Future<LiveHostState> muteAudienceMember(int roomId, String userId);
  Future<LiveHostState> unmuteAudienceMember(int roomId, String userId);
  Future<LiveHostState> removeAudienceMember(int roomId, String userId);
  Future<LiveHostState> blockUser(int roomId, String userId);
}

/// Mock implementation. Every action mutates a per-room [_HostSim] and
/// returns the updated [LiveHostState]. The simulation engine only runs
/// while at least one stream has a listener (same pattern as the live
/// telemetry mock).
class MockLiveHostRepository implements LiveHostRepository {
  MockLiveHostRepository({this.enableRequestSimulation = false});

  final bool enableRequestSimulation;
  final Map<int, _HostSim> _sims = {};
  final Map<int, StreamController<LiveHostState>> _stateControllers = {};
  final Map<int, StreamController<SpeakerRequest>> _requestControllers = {};
  final Map<int, StreamController<LiveStageStatus>> _stageControllers = {};
  final Map<int, StageStatus> _stageStatus = {};
  Timer? _tick;

  /// Room id counter for rooms created via [createRoom] (kept clear of the
  /// seed room ids 1..N so host sims never collide with catalog rooms).
  int _nextRoomId = 100;

  _HostSim _sim(int roomId, {String? title, String? category}) =>
      _sims.putIfAbsent(
        roomId,
        () => _HostSim(roomId: roomId, title: title, category: category),
      );

  @override
  Future<LiveRoom> createRoom({
    required String title,
    required String category,
    String description = '',
    List<String> tags = const [],
    Uint8List? coverImageBytes,
    String? coverImageExt,
  }) async {
    final id = _nextRoomId++;
    _sim(id, title: title, category: category);
    return LiveRoom(
      id: id,
      title: title,
      host: mockCreators.first,
      category: category,
      listeners: '1',
      pinnedMessage: 'Welcome to $title — say hi in the chat!',
      coverUrl: null,
    );
  }

  @override
  Stream<LiveHostState> hostStateStream(int roomId) {
    return _stateControllers
        .putIfAbsent(
          roomId,
          () => StreamController<LiveHostState>.broadcast(
            onListen: () {
              _sim(roomId);
              _emitState(roomId);
              _ensureTicking();
            },
            onCancel: _stopIfIdle,
          ),
        )
        .stream;
  }

  @override
  Stream<SpeakerRequest> speakerRequestStream(int roomId) {
    return _requestControllers
        .putIfAbsent(
          roomId,
          () => StreamController<SpeakerRequest>.broadcast(
            onListen: () {
              final sim = _sim(roomId);
              // Replay any requests already waiting so a fresh host session
              // starts with a populated queue.
              for (final request in sim.pendingRequests) {
                _emitRequest(roomId, request);
              }
              _ensureTicking();
            },
            onCancel: _stopIfIdle,
          ),
        )
        .stream;
  }

  void _ensureTicking() {
    if (!enableRequestSimulation) return;
    _tick ??= Timer.periodic(const Duration(seconds: 7), (_) {
      for (final sim in _sims.values) {
        final request = sim.maybeCreateRequest();
        if (request != null) _emitRequest(sim.roomId, request);
      }
    });
  }

  void _stopIfIdle() {
    final active =
        _stateControllers.values.any((c) => c.hasListener) ||
        _requestControllers.values.any((c) => c.hasListener);
    if (!active) {
      _tick?.cancel();
      _tick = null;
    }
  }

  void _emitState(int roomId) {
    if (_stateControllers[roomId]?.hasListener ?? false) {
      _stateControllers[roomId]?.add(_sim(roomId).snapshot);
    }
  }

  void _emitRequest(int roomId, SpeakerRequest request) {
    if (_requestControllers[roomId]?.hasListener ?? false) {
      _requestControllers[roomId]?.add(request);
    }
  }

  @override
  Future<List<AudienceMember>> getAudience(int roomId) async {
    await Future.delayed(const Duration(milliseconds: 30));
    return List.of(_sim(roomId).audience);
  }

  @override
  Future<LiveRoomAnalytics> getAnalytics(int roomId) async {
    await Future.delayed(const Duration(milliseconds: 40));
    return _sim(roomId).analytics;
  }

  @override
  Future<LiveHostState> startLive(int roomId) async {
    final sim = _sim(roomId)..startLive();
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> endLive(int roomId) async {
    final sim = _sim(roomId)..endLive();
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> setMicMuted(int roomId, bool muted) async {
    final sim = _sim(roomId)..setMicMuted(muted);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> setRecording(int roomId, bool recording) async {
    final sim = _sim(roomId);
    if (recording && !sim._isRecording) {
      sim._recordingStartedAt = DateTime.now();
    } else if (!recording) {
      sim._recordingStartedAt = null;
    }
    sim.setRecording(recording);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> setRoomLocked(int roomId, bool locked) async {
    final sim = _sim(roomId)..setRoomLocked(locked);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> setRoomTitle(int roomId, String title) async {
    final sim = _sim(roomId)..setRoomTitle(title);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> setRoomCategory(int roomId, String category) async {
    final sim = _sim(roomId)..setRoomCategory(category);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> setGreetingMessage(int roomId, String message) async {
    final sim = _sim(roomId)..setGreetingMessage(message);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> inviteSpeaker(int roomId, String userId) async {
    final sim = _sim(roomId)..inviteSpeaker(userId);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> removeSpeaker(int roomId, String userId) async {
    final sim = _sim(roomId)..removeSpeaker(userId);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> approveSpeakerRequest(
    int roomId,
    String requestId,
  ) async {
    final sim = _sim(roomId)..approveRequest(requestId);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> rejectSpeakerRequest(
    int roomId,
    String requestId,
  ) async {
    final sim = _sim(roomId)..rejectRequest(requestId);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<void> requestToSpeak(int roomId) async {
    final sim = _sim(roomId);
    final request = sim.createRequestForRandomMember();
    if (request != null) _emitRequest(roomId, request);
    // The requesting user (this device) is now pending on the stage.
    _setStage(roomId, StageStatus.pending);
  }

  @override
  Future<void> cancelRequestToSpeak(int roomId) async {
    _setStage(roomId, StageStatus.listener);
  }

  @override
  Future<void> leaveStage(int roomId) async {
    _setStage(roomId, StageStatus.listener);
  }

  @override
  Future<LiveHostState> setMemberRole(
    int roomId,
    String userId,
    String role,
  ) async {
    final sim = _sim(roomId);
    if (role == 'listener') {
      sim.removeSpeaker(userId);
      final member = sim.audience.firstWhere(
        (m) => m.id == userId,
        orElse: () => AudienceMember(id: userId, name: '', avatar: ''),
      );
      if (member.id.isNotEmpty) {
        sim.replaceMember(member.copyWith(role: 'listener', onStage: false));
      }
    } else if (role == 'moderator') {
      // Moderators moderate from the audience — role-only, never on stage.
      final member = sim.audience.firstWhere(
        (m) => m.id == userId,
        orElse: () => AudienceMember(id: userId, name: '', avatar: ''),
      );
      if (member.id.isNotEmpty) {
        sim.replaceMember(member.copyWith(role: 'moderator', onStage: false));
      }
    } else {
      // speaker / co_host: put on stage.
      sim.inviteSpeaker(userId);
      final member = sim.audience.firstWhere(
        (m) => m.id == userId,
        orElse: () => AudienceMember(id: userId, name: '', avatar: ''),
      );
      if (member.id.isNotEmpty) {
        sim.replaceMember(member.copyWith(role: role, onStage: true));
      }
    }
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> setGiftsEnabled(int roomId, bool enabled) async {
    final sim = _sim(roomId)..setGiftsEnabled(enabled);
    _emitState(roomId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> setStageRequestsEnabled(
    int roomId,
    bool enabled,
  ) async {
    final sim = _sim(roomId)..setStageRequestsEnabled(enabled);
    _emitState(roomId);
    return sim.snapshot;
  }

  /// Stream of the current user's stage state (mock: driven by
  /// [requestToSpeak] / [cancelRequestToSpeak] / [leaveStage] and by
  /// [simulateStageStatus], which tests and the host flows use to flip the
  /// state when a request is approved / rejected).
  @override
  Stream<LiveStageStatus> stageStatusStream(int roomId) {
    return _stageControllers
        .putIfAbsent(
          roomId,
          () => StreamController<LiveStageStatus>.broadcast(
            onListen: () => _emitStage(roomId),
          ),
        )
        .stream;
  }

  /// Test / simulation hook: force a stage-state change (e.g. the host
  /// approved or rejected the request) and notify listeners.
  void simulateStageStatus(int roomId, LiveStageStatus status) {
    _stageStatus[roomId] = status.status;
    _emitStage(roomId, status);
  }

  void _setStage(int roomId, StageStatus status) {
    _stageStatus[roomId] = status;
    _emitStage(roomId);
  }

  void _emitStage(int roomId, [LiveStageStatus? explicit]) {
    final controller = _stageControllers[roomId];
    if (controller == null || !controller.hasListener) return;
    final status =
        explicit ??
        LiveStageStatus(_stageStatus[roomId] ?? StageStatus.listener);
    controller.add(status);
  }

  @override
  Future<LiveHostState> muteAudienceMember(int roomId, String userId) async {
    final sim = _sim(roomId)..muteMember(userId, true);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> unmuteAudienceMember(int roomId, String userId) async {
    final sim = _sim(roomId)..muteMember(userId, false);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> removeAudienceMember(int roomId, String userId) async {
    final sim = _sim(roomId)..removeMember(userId);
    return sim.snapshot;
  }

  @override
  Future<LiveHostState> blockUser(int roomId, String userId) async {
    final sim = _sim(roomId)..blockMember(userId);
    return sim.snapshot;
  }

  void dispose() {
    for (final c in _stageControllers.values) {
      c.close();
    }
    _stageControllers.clear();
    _tick?.cancel();
    _tick?.cancel();
    _tick = null;
    for (final c in _stateControllers.values) {
      c.close();
    }
    for (final c in _requestControllers.values) {
      c.close();
    }
  }
}

/// Per-room host simulation: mutable state, stage, audience roster and
/// pending speaker requests.
class _HostSim {
  _HostSim({required this.roomId, String? title, String? category}) {
    final room = mockLiveRooms.firstWhere(
      (r) => r.id == roomId,
      orElse: () => mockLiveRooms.first,
    );
    final seed = fallbackRoomStats(room);
    _isLive = true;
    _micMuted = false;
    _isRecording = false;
    _locked = false;
    _giftsEnabled = true;
    _stageRequestsEnabled = true;
    _maxSpeakers = 8;
    _greetingMessage = 'Welcome to the live room!';
    _title = title ?? room.title;
    _category = category ?? room.category;
    _stage = List.of(seed.speakers);

    // Roster: stage speakers first, then a few audience-only members.
    var i = 0;
    for (final sp in _stage) {
      _audience.add(
        AudienceMember(
          id: sp.id,
          name: sp.name,
          avatar: sp.avatar,
          role: i == 0 ? 'host' : 'speaker',
          onStage: true,
          following: i == 0,
          isVerified: i <= 1, // host + first guest are verified
          isCreator: i == 0, // only the host is a creator
          joinedAt: DateTime.now().subtract(Duration(minutes: 12 + i * 4)),
        ),
      );
      i++;
    }
    for (var k = 0; k < _poolNames.length; k++) {
      _audience.add(
        AudienceMember(
          id: 'aud-$k',
          name: _poolNames[k],
          avatar: _poolAvatars[k % _poolAvatars.length],
          role: 'listener',
          following: k % 3 == 0,
          isVerified: _poolVerified[k % _poolVerified.length],
          isCreator: _poolCreator[k % _poolCreator.length],
          joinedAt: DateTime.now().subtract(Duration(minutes: 2 + k * 7)),
        ),
      );
    }

    // Seed the queue with two pending requests (staggered timestamps so the
    // waiting clocks look alive the moment the host opens the panel).
    final now = DateTime.now();
    final candidates = _audience.where((m) => !m.onStage).toList();
    if (candidates.isNotEmpty) {
      _pendingRequests.add(
        createRequestForMember(
          candidates[0],
          timestamp: now.subtract(const Duration(seconds: 95)),
        ),
      );
    }
    if (candidates.length > 1) {
      _pendingRequests.add(
        createRequestForMember(
          candidates[1],
          timestamp: now.subtract(const Duration(seconds: 26)),
        ),
      );
    }
  }

  final int roomId;
  final math.Random _rng = math.Random();

  static const List<String> _poolNames = [
    'Aya Nakamura',
    'Sam Wilson',
    'Emma Clarke',
    'Carlos Ruiz',
    'Lena Schmidt',
    'Mike Okafor',
    'Nina Volkov',
    'Tom Becker',
  ];

  static const List<String> _poolAvatars = [
    '1517841905240-472988babdf9',
    '1534528741775-53994a69daeb',
    '1524504388940-b1c1722653e1',
    '1500648767791-00dcc994a43e',
    '1619895862022-09114b41f16f',
    '1494790108377-be9c29b29330',
    '1438761681033-6461ffad8d80',
    '1472099645785-5658abf4ff4e',
  ];

  static const List<bool> _poolVerified = [
    true,
    false,
    true,
    false,
    true,
    false,
    false,
    true,
  ];

  static const List<bool> _poolCreator = [
    true,
    false,
    false,
    false,
    true,
    false,
    false,
    false,
  ];

  late bool _isLive;
  late bool _micMuted;
  late bool _isRecording;
  late bool _locked;
  late bool _giftsEnabled;
  late bool _stageRequestsEnabled;
  late int _maxSpeakers;
  late String _greetingMessage;
  late String _title;
  late String _category;
  late List<LiveSpeaker> _stage;
  final List<AudienceMember> _audience = [];
  final List<SpeakerRequest> _pendingRequests = [];
  int _requestSeq = 0;
  DateTime? _recordingStartedAt;

  LiveHostState get snapshot => LiveHostState(
    isLive: _isLive,
    micMuted: _micMuted,
    isRecording: _isRecording,
    locked: _locked,
    title: _title,
    category: _category,
    stage: List.unmodifiable(_stage),
    giftsEnabled: _giftsEnabled,
    stageRequestsEnabled: _stageRequestsEnabled,
    maxSpeakers: _maxSpeakers,
    greetingMessage: _greetingMessage,
    recordingStartedAt: _recordingStartedAt,
  );

  LiveRoomAnalytics get analytics {
    final seed = fallbackRoomStats(
      mockLiveRooms.firstWhere(
        (r) => r.id == roomId,
        orElse: () => mockLiveRooms.first,
      ),
    );
    return LiveRoomAnalytics(
      peakListeners: seed.peakListeners,
      totalListeners: seed.peakListeners * 3 + 214,
      chatMessages: 180 + roomId * 7,
      reactions: 96 + roomId * 11,
      averageListenSeconds: 780 + roomId * 60,
    );
  }

  List<AudienceMember> get audience => List.of(_audience);

  List<SpeakerRequest> get pendingRequests => List.of(_pendingRequests);

  /// Occasionally emits a speaker request from an audience member.
  SpeakerRequest? maybeCreateRequest() {
    if (!_isLive || _rng.nextInt(2) != 0) return null;
    return createRequestForRandomMember();
  }

  /// Creates a request from a random audience member not already on stage,
  /// muted, or waiting in the queue.
  SpeakerRequest? createRequestForRandomMember() {
    if (!_isLive) return null;
    final candidates = _audience.where(
      (m) =>
          !m.onStage &&
          !m.muted &&
          !_pendingRequests.any((r) => r.userId == m.id),
    );
    final list = candidates.toList(growable: false);
    if (list.isEmpty) return null;
    return createRequestForMember(list[_rng.nextInt(list.length)]);
  }

  /// Builds + records a pending request for [member].
  SpeakerRequest createRequestForMember(
    AudienceMember member, {
    DateTime? timestamp,
  }) {
    final request = SpeakerRequest(
      id: 'req-${_requestSeq++}',
      userId: member.id,
      name: member.name,
      avatar: member.avatar,
      timestamp: timestamp ?? DateTime.now(),
      isVerified: member.isVerified,
      isCreator: member.isCreator,
    );
    _pendingRequests.add(request);
    // Keep the sim queue in sync with the provider's display cap (8) so a
    // re-listen replay never resurrects requests the host already saw drop.
    if (_pendingRequests.length > 8) {
      _pendingRequests.removeRange(0, _pendingRequests.length - 8);
    }
    return request;
  }

  void startLive() => _isLive = true;
  void endLive() => _isLive = false;
  void setMicMuted(bool muted) => _micMuted = muted;
  void setRecording(bool recording) {
    if (recording && !_isRecording) {
      _recordingStartedAt = DateTime.now();
    } else if (!recording) {
      _recordingStartedAt = null;
    }
    _isRecording = recording;
  }

  void setRoomLocked(bool locked) => _locked = locked;
  void setRoomTitle(String title) => _title = title;
  void setRoomCategory(String category) => _category = category;
  void setGiftsEnabled(bool enabled) => _giftsEnabled = enabled;
  void setStageRequestsEnabled(bool enabled) => _stageRequestsEnabled = enabled;
  void setGreetingMessage(String message) => _greetingMessage = message.trim();

  /// Public member-replace used by the mock's role management.
  void replaceMember(AudienceMember member) => _replaceMember(member);

  void inviteSpeaker(String userId) {
    final member = _findMember(userId);
    if (member == null) return;
    _stage.add(
      LiveSpeaker(
        id: member.id,
        name: member.name,
        avatar: member.avatar,
        isHost: false,
        speaking: false,
      ),
    );
    _replaceMember(member.copyWith(onStage: true));
  }

  void removeSpeaker(String userId) {
    _stage.removeWhere((s) => s.id == userId);
    final member = _findMember(userId);
    if (member != null) _replaceMember(member.copyWith(onStage: false));
  }

  void approveRequest(String requestId) {
    final request = _pendingRequests
        .where((r) => r.id == requestId)
        .firstOrNull;
    if (request == null) return;
    _pendingRequests.remove(request);
    inviteSpeaker(request.userId);
  }

  void rejectRequest(String requestId) {
    _pendingRequests.removeWhere((r) => r.id == requestId);
  }

  void muteMember(String userId, bool muted) {
    final member = _findMember(userId);
    if (member != null) _replaceMember(member.copyWith(muted: muted));
  }

  void removeMember(String userId) {
    _audience.removeWhere((m) => m.id == userId);
    _stage.removeWhere((s) => s.id == userId);
    _pendingRequests.removeWhere((r) => r.userId == userId);
  }

  void blockMember(String userId) => removeMember(userId);

  AudienceMember? _findMember(String userId) {
    for (final m in _audience) {
      if (m.id == userId) return m;
    }
    return null;
  }

  void _replaceMember(AudienceMember member) {
    final index = _audience.indexWhere((m) => m.id == member.id);
    if (index >= 0) _audience[index] = member;
  }
}

// ── Supabase implementation ────────────────────────────────────────────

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
  /// (raise hand → pending, cancel/leave → listener) the moment the RPC
  /// succeeds, instead of waiting for a realtime round-trip.
  final Map<int, StreamController<LiveStageStatus>> _stageControllers = {};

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

  Future<LiveHostState> _fetchHostState(int roomId, String uuid) async {
    final room = await _client
        .from('live_audio_rooms')
        .select(
          '"Status","Title","Category","HostMicMuted","IsRecording","IsLocked","GiftsEnabled","StageRequestsEnabled","MaxSpeakers","GreetingMessage"',
        )
        .eq('"Id"', uuid)
        .maybeSingle();
    if (room == null) {
      throw StateError('Live room $roomId not found.');
    }

    final members = await _client
        .from('live_room_members')
        .select('"UserId","Role","IsMuted"')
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
      // Host first, then co-hosts, then speakers — matching the panel order.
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

  // ── Create room ─────────────────────────────────────────────────────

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
      final ext = (coverImageExt ?? 'jpg').toLowerCase();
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
        // Banner upload is best-effort: a failed image must never block
        // going live. The room is created without a cover instead.
        coverUrl = null;
      }
    }

    // Delegate to the start_live_room RPC which creates the room, inserts
    // the host member row, and seeds the analytics — a direct INSERT skips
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

    final profile = await _client
        .from('profiles')
        .select('display_name,avatar_url')
        .eq('id', user.id)
        .maybeSingle();
    return LiveRoom(
      id: publicId,
      title: title,
      host: Creator(
        id: 0,
        name: profile?['display_name'] as String? ?? user.email ?? 'Host',
        handle: '@host',
        avatar: photoIdFromUrl(profile?['avatar_url'] as String? ?? ''),
        followers: '',
        category: category,
        verified: false,
        podcasts: 0,
      ),
      category: category,
      listeners: '1',
      pinnedMessage: 'Welcome to $title — say hi in the chat!',
    );
  }

  // ── Realtime streams ─────────────────────────────────────────────────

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
        // Rejected or approved requests change status → remove from queue.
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
        // Cancelled/withdrawn requests delete the row → remove from queue.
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
    // `profiles` is public-read; `users` (which holds `role`) is owner-only,
    // so the creator flag degrades to false for cross-user requests.
    final profile = await _client
        .from('profiles')
        .select('display_name,avatar_url')
        .eq('id', userId)
        .maybeSingle();
    controller.add(
      SpeakerRequest(
        id: record['id'] as String? ?? '',
        userId: userId,
        name: profile?['display_name'] as String? ?? 'Listener',
        avatar: photoIdFromUrl(profile?['avatar_url'] as String? ?? ''),
        timestamp: dbDateTime(record['created_at']) ?? DateTime.now(),
        isVerified: false,
        isCreator: false,
      ),
    );
  }

  // ── Audience + analytics ─────────────────────────────────────────────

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

    final userIds = rows.map((r) => r['UserId'] as String).toList();
    // `profiles` is public-read; `users` RLS is owner-only.
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,avatar_url')
        .inFilter('id', userIds);
    final byId = {for (final u in profileRows) u['id'] as String: u};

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
      return AudienceMember(
        id: uid,
        name: user?['display_name'] as String? ?? 'Listener',
        avatar: photoIdFromUrl(user?['avatar_url'] as String? ?? ''),
        role: role,
        onStage: role == 'host' || role == 'co_host' || role == 'speaker',
        muted: row['IsMuted'] as bool? ?? false,
        following: followers.contains(uid),
        isVerified: false,
        // `role` lives on the owner-only `users` table — degrades to false.
        isCreator: false,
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

  // ── Host controls ────────────────────────────────────────────────────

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
    // and verifies host authorization — a direct UPDATE skips all of that.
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
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> removeSpeaker(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    // Use set_member_role which decrements SpeakerCount — a direct UPDATE
    // on the member row would leave the room's SpeakerCount stale.
    await _client.rpc(
      'set_member_role',
      params: {'p_room_id': uuid, 'p_user_id': userId, 'p_role': 'listener'},
    );
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> approveSpeakerRequest(
    int roomId,
    String requestId,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    await _client.rpc(
      'approve_speaker_request',
      params: {'p_room_id': uuid, 'p_request_id': requestId},
    );
    return _fetchHostState(roomId, uuid);
  }

  @override
  Future<LiveHostState> rejectSpeakerRequest(
    int roomId,
    String requestId,
  ) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    await _client.rpc(
      'reject_speaker_request',
      params: {'p_room_id': uuid, 'p_request_id': requestId},
    );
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

  /// Stream of the current user's stage state, rebuilt from their membership
  /// role and pending speaker request, kept live via Realtime on
  /// `live_room_members` + `live_speaker_requests`.
  @override
  Stream<LiveStageStatus> stageStatusStream(int roomId) {
    final controller = _stageControllers.putIfAbsent(
      roomId,
      () => StreamController<LiveStageStatus>.broadcast(),
    );
    _setupStageStatusChannel(roomId, controller);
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
        controller.add(LiveStageStatus(StageStatus.speaker, isMuted: member?['IsMuted'] as bool? ?? false));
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
      controller.add(
        pending == null
            ? const LiveStageStatus(StageStatus.listener)
            : const LiveStageStatus(StageStatus.pending),
      );
    }

    await emitCurrent();
    if (controller.isClosed) return;

    void onMemberChange(Map<String, dynamic> record) {
      if (record['UserId'] == userId) emitCurrent();
    }

    void onRequestChange(Map<String, dynamic> record) {
      if (record['user_id'] != userId) return;
      switch (record['status'] as String?) {
        case 'approved':
          controller.add(LiveStageStatus(StageStatus.speaker));
        case 'rejected':
          controller.add(const LiveStageStatus(StageStatus.rejected));
        case 'pending':
          controller.add(const LiveStageStatus(StageStatus.pending));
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
          // Cancelled / withdrawn requests delete the row → back to listener.
          callback: (payload) {
            if (payload.oldRecord['user_id'] == userId) {
              controller.add(const LiveStageStatus(StageStatus.listener));
            }
          },
        )
        .subscribe();
    controller.onCancel = () {
      _client.removeChannel(channel);
    };
  }

  @override
  Future<LiveHostState> muteAudienceMember(int roomId, String userId) =>
      _patchMember(roomId, userId, {'IsMuted': true});

  @override
  Future<LiveHostState> unmuteAudienceMember(int roomId, String userId) =>
      _patchMember(roomId, userId, {'IsMuted': false});

  @override
  Future<LiveHostState> removeAudienceMember(int roomId, String userId) async {
    final uuid = await _roomUuidByPublicId(roomId);
    if (uuid == null) throw StateError('Live room $roomId not found.');
    await _client
        .from('live_room_members')
        .delete()
        .eq('RoomId', uuid)
        .eq('UserId', userId);
    return _fetchHostState(roomId, uuid);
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

// ── Riverpod providers ────────────────────────────────────────────────

final liveHostRepositoryProvider = Provider<LiveHostRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseLiveHostRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    // Development / demo mode — use the mock.
    final repo = MockLiveHostRepository();
    ref.onDispose(repo.dispose);
    return repo;
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
