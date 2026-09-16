import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/live_host_repository.dart';
import 'live_host_data.dart';

/// State holder for the creator live control panel.
class LiveHostPanelState {
  const LiveHostPanelState({
    this.host,
    this.requests = const [],
    this.audience = const [],
    this.analytics,
    this.busy = false,
  });

  /// Latest host state snapshot (null until the first event arrives).
  final LiveHostState? host;

  /// Pending speaker requests (newest last, capped).
  final List<SpeakerRequest> requests;

  /// Audience roster for moderation.
  final List<AudienceMember> audience;

  /// Audience analytics for the current session.
  final LiveRoomAnalytics? analytics;

  /// True while a control action is in flight.
  final bool busy;

  /// Recording duration from the host state (zero if not recording or no host).
  Duration get recordingDuration => host?.recordingDuration ?? Duration.zero;

  LiveHostPanelState copyWith({
    LiveHostState? host,
    List<SpeakerRequest>? requests,
    List<AudienceMember>? audience,
    LiveRoomAnalytics? analytics,
    bool? busy,
  }) {
    return LiveHostPanelState(
      host: host ?? this.host,
      requests: requests ?? this.requests,
      audience: audience ?? this.audience,
      analytics: analytics ?? this.analytics,
      busy: busy ?? this.busy,
    );
  }
}

/// Notifier that owns the host-control subscriptions for the joined room.
class LiveHostNotifier extends Notifier<LiveHostPanelState> {
  StreamSubscription<LiveHostState>? _stateSub;
  StreamSubscription<SpeakerRequest>? _requestSub;
  int _roomId = 0;
  bool _disposed = false;

  @override
  LiveHostPanelState build() {
    // Riverpod 3 Notifiers have no dispose hook — guarantee cleanup if this
    // notifier is ever recreated/invalidated.
    ref.onDispose(() {
      _disposed = true;
      _stateSub?.cancel();
      _requestSub?.cancel();
    });
    return const LiveHostPanelState();
  }

  /// Subscribe to host controls for [roomId] (re-subscribes on room change).
  void startListening(int roomId) {
    if (_stateSub != null && _roomId == roomId) return;
    stopListening();
    _roomId = roomId;
    final repo = ref.read(liveHostRepositoryProvider);
    final stateStream = repo.hostStateStream(roomId);
    final requestStream = repo.speakerRequestStream(roomId);
    _stateSub = stateStream.listen(
      (host) {
        if (_disposed) return;
        state = state.copyWith(host: host);
      },
    );
    _requestSub = requestStream.listen((request) {
      if (_disposed) return;
      // Sentinel for approved/rejected/cancelled requests — remove from queue.
      if (request.userId.isEmpty) {
        final updated = state.requests.where((r) => r.id != request.id).toList();
        if (updated.length != state.requests.length) {
          state = state.copyWith(requests: updated);
        }
        return;
      }
      // The mock replays pending requests on (re-)listen — dedupe by id so
      // re-opening the panel never queues the same request twice.
      if (state.requests.any((r) => r.id == request.id)) return;
      final requests = [...state.requests, request];
      state = state.copyWith(
        requests:
            requests.length > 8 ? requests.sublist(requests.length - 8) : requests,
      );
    });
    _loadAudience();
    _loadAnalytics();
  }

  /// Cancel subscriptions and reset state (e.g. when leaving the room).
  void stopListening() {
    _stateSub?.cancel();
    _stateSub = null;
    _requestSub?.cancel();
    _requestSub = null;
    try {
      if (state.host != null ||
          state.requests.isNotEmpty ||
          state.audience.isNotEmpty) {
        state = const LiveHostPanelState();
      }
    } catch (_) {
      // Provider already disposed — subscriptions are cancelled, nothing to do.
    }
  }

  Future<void> _loadAudience() async {
    final roomId = _roomId;
    final audience =
        await ref.read(liveHostRepositoryProvider).getAudience(roomId);
    if (_disposed || _roomId != roomId) return;
    state = state.copyWith(audience: audience);
  }

  Future<void> _loadAnalytics() async {
    final roomId = _roomId;
    final analytics =
        await ref.read(liveHostRepositoryProvider).getAnalytics(roomId);
    if (_disposed || _roomId != roomId) return;
    state = state.copyWith(analytics: analytics);
  }

  Future<void> _apply(Future<LiveHostState> Function() operation) async {
    if (_disposed) return;
    final roomId = _roomId;
    state = state.copyWith(busy: true);
    final host = await operation();
    if (_disposed || _roomId != roomId) return;
    final audience =
        await ref.read(liveHostRepositoryProvider).getAudience(roomId);
    if (_disposed || _roomId != roomId) return;
    state = state.copyWith(host: host, audience: audience, busy: false);
  }

  // ── Host actions ────────────────────────────────────────────────────

  Future<void> startLive() =>
      _apply(() => ref.read(liveHostRepositoryProvider).startLive(_roomId));

  Future<void> endLive() =>
      _apply(() => ref.read(liveHostRepositoryProvider).endLive(_roomId));

  Future<void> setMicMuted(bool muted) => _apply(
        () => ref.read(liveHostRepositoryProvider).setMicMuted(_roomId, muted),
      );

  Future<void> setRecording(bool recording) => _apply(
        () =>
            ref.read(liveHostRepositoryProvider).setRecording(_roomId, recording),
      );

  Future<void> setRoomLocked(bool locked) => _apply(
        () => ref
            .read(liveHostRepositoryProvider)
            .setRoomLocked(_roomId, locked),
      );

  Future<void> setRoomTitle(String title) => _apply(
        () =>
            ref.read(liveHostRepositoryProvider).setRoomTitle(_roomId, title),
      );

  Future<void> setRoomCategory(String category) => _apply(
        () => ref
            .read(liveHostRepositoryProvider)
            .setRoomCategory(_roomId, category),
      );

  Future<void> setGiftsEnabled(bool enabled) => _apply(
        () => ref
            .read(liveHostRepositoryProvider)
            .setGiftsEnabled(_roomId, enabled),
      );

  Future<void> setStageRequestsEnabled(bool enabled) => _apply(
        () => ref
            .read(liveHostRepositoryProvider)
            .setStageRequestsEnabled(_roomId, enabled),
      );

  Future<void> setMemberRole(String userId, String role) => _apply(
        () => ref
            .read(liveHostRepositoryProvider)
            .setMemberRole(_roomId, userId, role),
      );

  Future<void> inviteSpeaker(String userId) => _apply(
        () =>
            ref.read(liveHostRepositoryProvider).inviteSpeaker(_roomId, userId),
      );

  Future<void> removeSpeaker(String userId) => _apply(
        () =>
            ref.read(liveHostRepositoryProvider).removeSpeaker(_roomId, userId),
      );

  Future<void> approveSpeakerRequest(String requestId) async {
    if (_disposed) return;
    state = state.copyWith(
      requests:
          state.requests.where((r) => r.id != requestId).toList(growable: false),
    );
    await _apply(
      () => ref
          .read(liveHostRepositoryProvider)
          .approveSpeakerRequest(_roomId, requestId),
    );
  }

  Future<void> rejectSpeakerRequest(String requestId) async {
    if (_disposed) return;
    state = state.copyWith(
      requests:
          state.requests.where((r) => r.id != requestId).toList(growable: false),
    );
    await _apply(
      () => ref
          .read(liveHostRepositoryProvider)
          .rejectSpeakerRequest(_roomId, requestId),
    );
  }

  Future<void> muteAudienceMember(String userId) => _apply(
        () => ref
            .read(liveHostRepositoryProvider)
            .muteAudienceMember(_roomId, userId),
      );

  Future<void> unmuteAudienceMember(String userId) => _apply(
        () => ref
            .read(liveHostRepositoryProvider)
            .unmuteAudienceMember(_roomId, userId),
      );

  Future<void> removeAudienceMember(String userId) => _apply(
        () => ref
            .read(liveHostRepositoryProvider)
            .removeAudienceMember(_roomId, userId),
      );

  Future<void> blockUser(String userId) => _apply(
        () => ref.read(liveHostRepositoryProvider).blockUser(_roomId, userId),
      );
}

/// Host controls for the currently joined live room.
final liveHostProvider =
    NotifierProvider<LiveHostNotifier, LiveHostPanelState>(
      LiveHostNotifier.new,
    );
