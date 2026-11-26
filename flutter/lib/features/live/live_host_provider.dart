import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
import '../../repositories/live_host_repository.dart';
import 'live_host_data.dart';

class LiveHostPanelState {
  const LiveHostPanelState({
    this.host,
    this.requests = const [],
    this.audience = const [],
    this.analytics,
    this.busy = false,
    this.error,
  });

  final LiveHostState? host;
  final List<SpeakerRequest> requests;
  final List<AudienceMember> audience;
  final LiveRoomAnalytics? analytics;
  final bool busy;
  final String? error;

  Duration get recordingDuration => host?.recordingDuration ?? Duration.zero;

  LiveHostPanelState copyWith({
    LiveHostState? host,
    List<SpeakerRequest>? requests,
    List<AudienceMember>? audience,
    LiveRoomAnalytics? analytics,
    bool? busy,
    String? error,
  }) {
    return LiveHostPanelState(
      host: host ?? this.host,
      requests: requests ?? this.requests,
      audience: audience ?? this.audience,
      analytics: analytics ?? this.analytics,
      busy: busy ?? this.busy,
      error: error,
    );
  }
}

class LiveHostNotifier extends Notifier<LiveHostPanelState> {
  StreamSubscription<LiveHostState>? _stateSub;
  StreamSubscription<SpeakerRequest>? _requestSub;
  int _roomId = 0;
  int _session = 0;
  bool _disposed = false;

  @override
  LiveHostPanelState build() {
    ref.onDispose(() {
      _disposed = true;
      _stateSub?.cancel();
      _requestSub?.cancel();
    });
    return const LiveHostPanelState();
  }

  void startListening(int roomId) {
    if (_stateSub != null && _roomId == roomId) return;
    stopListening();
    _roomId = roomId;
    final session = _session;
    final repo = ref.read(liveHostRepositoryProvider);

    try {
      _stateSub = repo
          .hostStateStream(roomId)
          .listen(
            (host) {
              if (!_isCurrent(session)) return;
              state = state.copyWith(host: host, error: state.error);
              // The host stream emits when live_room_members changes, but the
              // audience roster is loaded separately. Refresh it on each roster
              // update so newly joined listeners immediately appear in Invite to
              // Stage instead of waiting for a host action or reopening the panel.
              unawaited(_loadAudience());
            },
            onError: (Object error, StackTrace stack) {
              if (!_isCurrent(session)) return;
              state = state.copyWith(error: _friendlyError(error));
            },
          );
      _requestSub = repo
          .speakerRequestStream(roomId)
          .listen(
            (request) {
              if (!_isCurrent(session)) return;
              if (request.userId.isEmpty) {
                final updated = state.requests
                    .where((r) => r.id != request.id)
                    .toList();
                if (updated.length != state.requests.length) {
                  state = state.copyWith(requests: updated);
                }
                return;
              }
              if (state.requests.any((r) => r.id == request.id)) return;
              final requests = [...state.requests, request];
              state = state.copyWith(
                requests: requests.length > 8
                    ? requests.sublist(requests.length - 8)
                    : requests,
              );
            },
            onError: (Object error, StackTrace stack) {
              if (!_isCurrent(session)) return;
              state = state.copyWith(error: _friendlyError(error));
            },
          );
    } catch (error) {
      state = state.copyWith(error: _friendlyError(error));
    }

    _loadAudience();
    _loadAnalytics();
  }

  String _friendlyError(Object error) {
    final raw = error.toString();
    if (raw.startsWith('Bad state: ')) return raw.substring(11);

    // A music file may upload successfully while the separate LiveKit audio
    // worker fails to join or acknowledge playback. Do not hide that failure
    // behind the generic live-controls message.
    final normalized = raw.toLowerCase();
    if (normalized.contains('background audio') ||
        normalized.contains('livekit-background-audio') ||
        normalized.contains('status: 503')) {
      return 'The music file may have uploaded, but LiveKit did not confirm playback. The background-audio worker needs attention; try again after it is available.';
    }
    return 'Live controls could not be updated. Please try again.';
  }

  void stopListening({int? roomId}) {
    if (roomId != null && roomId != _roomId) return;
    _session++;
    _roomId = 0;
    _stateSub?.cancel();
    _stateSub = null;
    _requestSub?.cancel();
    _requestSub = null;
    if (_disposed) return;
    state = const LiveHostPanelState();
  }

  bool _isCurrent(int session) => !_disposed && session == _session;

  Future<void> _loadAudience() async {
    final roomId = _roomId;
    final session = _session;
    try {
      final audience = await ref
          .read(liveHostRepositoryProvider)
          .getAudience(roomId);
      if (!_isCurrent(session)) return;
      state = state.copyWith(audience: audience, error: state.error);
    } catch (error) {
      // A roster refresh must not turn an acknowledged host action into
      // a reported failure. Realtime will retry on the next roster change.
    }
  }

  Future<void> _loadAnalytics() async {
    final roomId = _roomId;
    final session = _session;
    try {
      final analytics = await ref
          .read(liveHostRepositoryProvider)
          .getAnalytics(roomId);
      if (!_isCurrent(session)) return;
      state = state.copyWith(analytics: analytics, error: state.error);
    } catch (error) {
      // Analytics are independent of host actions.
    }
  }

  Future<void> _apply(Future<LiveHostState> Function() operation) async {
    if (_disposed || _roomId == 0 || state.busy) return;
    final session = _session;
    state = state.copyWith(busy: true, error: null);
    try {
      final host = await operation();
      if (!_isCurrent(session)) return;
      state = state.copyWith(host: host, busy: false, error: null);
      unawaited(_loadAudience());
    } catch (error) {
      if (!_isCurrent(session)) return;
      state = state.copyWith(busy: false, error: _friendlyError(error));
    }
  }

  Future<void> startLive() =>
      _apply(() => ref.read(liveHostRepositoryProvider).startLive(_roomId));

  Future<void> endLive() async {
    final session = _session;
    // Other host-control calls use a single-flight guard. Wait for that
    // operation to settle rather than silently skipping the critical end-live
    // mutation when the creator taps End during a pending control update.
    while (_isCurrent(session) && state.busy) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!_isCurrent(session)) return;
    await _apply(() => ref.read(liveHostRepositoryProvider).endLive(_roomId));
  }

  Future<void> setMicMuted(bool muted) => _apply(
    () => ref.read(liveHostRepositoryProvider).setMicMuted(_roomId, muted),
  );

  Future<void> setRecording(bool recording) => _apply(
    () => ref.read(liveHostRepositoryProvider).setRecording(_roomId, recording),
  );

  Future<void> setRoomLocked(bool locked) => _apply(
    () => ref.read(liveHostRepositoryProvider).setRoomLocked(_roomId, locked),
  );

  Future<void> setRoomTitle(String title) => _apply(
    () => ref.read(liveHostRepositoryProvider).setRoomTitle(_roomId, title),
  );

  Future<void> setRoomCategory(String category) => _apply(
    () =>
        ref.read(liveHostRepositoryProvider).setRoomCategory(_roomId, category),
  );

  Future<void> setGreetingMessage(String message) => _apply(
    () => ref
        .read(liveHostRepositoryProvider)
        .setGreetingMessage(_roomId, message),
  );

  Future<void> setGiftsEnabled(bool enabled) => _apply(
    () =>
        ref.read(liveHostRepositoryProvider).setGiftsEnabled(_roomId, enabled),
  );

  Future<void> setStageRequestsEnabled(bool enabled) => _apply(
    () => ref
        .read(liveHostRepositoryProvider)
        .setStageRequestsEnabled(_roomId, enabled),
  );

  Future<void> setRoomCover(List<int> imageBytes, String extension) => _apply(
    () => ref
        .read(liveHostRepositoryProvider)
        .setRoomCover(_roomId, Uint8List.fromList(imageBytes), extension),
  );

  Future<void> removeRoomCover() => _apply(
    () => ref.read(liveHostRepositoryProvider).removeRoomCover(_roomId),
  );

  Future<void> setBackgroundAudio({
    required String? url,
    required double volume,
    required bool isPlaying,
  }) => _apply(
    () => ref
        .read(liveHostRepositoryProvider)
        .setBackgroundAudio(
          _roomId,
          url: url,
          volume: volume,
          isPlaying: isPlaying,
        ),
  );

  Future<void> setMemberRole(String userId, String role) => _apply(
    () => ref
        .read(liveHostRepositoryProvider)
        .setMemberRole(_roomId, userId, role),
  );

  Future<void> inviteSpeaker(String userId) async {
    await _apply(
      () => ref.read(liveHostRepositoryProvider).inviteSpeaker(_roomId, userId),
    );
    // Only notify after the invitation RPC is confirmed. An application-level
    // error is captured by _apply() in state.error rather than thrown here.
    if (_disposed || state.error != null) return;
    final client = SupabaseConfig.tryResolveClient();
    if (client != null) {
      try {
        client
            .channel('invites:$_roomId')
            .sendBroadcastMessage(
              event: 'stage_invite',
              payload: {
                'userId': userId,
                'hostName': state.host?.title ?? 'The host',
              },
            );
      } catch (_) {}
    }
  }

  Future<void> removeSpeaker(String userId) => _apply(
    () => ref.read(liveHostRepositoryProvider).removeSpeaker(_roomId, userId),
  );

  Future<void> approveSpeakerRequest(String requestId) async {
    if (_disposed) return;
    state = state.copyWith(busy: true, error: null);
    try {
      await ref
          .read(liveHostRepositoryProvider)
          .approveSpeakerRequest(_roomId, requestId);
    } catch (error) {
      if (!_disposed) {
        state = state.copyWith(busy: false, error: _friendlyError(error));
      }
      return;
    }
    if (_disposed) return;
    try {
      final audience = await ref
          .read(liveHostRepositoryProvider)
          .getAudience(_roomId);
      if (!_disposed) {
        state = state.copyWith(audience: audience, busy: false, error: null);
      }
    } catch (_) {
      if (!_disposed) state = state.copyWith(busy: false);
    }
    if (!_disposed && state.error == null) {
      state = state.copyWith(
        requests: state.requests.where((r) => r.id != requestId).toList(),
      );
    }
  }

  Future<void> rejectSpeakerRequest(String requestId) async {
    if (_disposed) return;
    state = state.copyWith(busy: true, error: null);
    try {
      await ref
          .read(liveHostRepositoryProvider)
          .rejectSpeakerRequest(_roomId, requestId);
    } catch (error) {
      if (!_disposed) {
        state = state.copyWith(busy: false, error: _friendlyError(error));
      }
      return;
    }
    if (_disposed) return;
    try {
      final audience = await ref
          .read(liveHostRepositoryProvider)
          .getAudience(_roomId);
      if (!_disposed) {
        state = state.copyWith(audience: audience, busy: false, error: null);
      }
    } catch (_) {
      if (!_disposed) state = state.copyWith(busy: false);
    }
    if (!_disposed && state.error == null) {
      state = state.copyWith(
        requests: state.requests.where((r) => r.id != requestId).toList(),
      );
    }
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

  Future<void> forceMuteAudienceMember(String userId) => _apply(
    () => ref
        .read(liveHostRepositoryProvider)
        .forceMuteAudienceMember(_roomId, userId),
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

final liveHostProvider = NotifierProvider<LiveHostNotifier, LiveHostPanelState>(
  LiveHostNotifier.new,
);
