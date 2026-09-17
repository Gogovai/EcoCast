import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/live_repository.dart';
import 'live_data.dart';

class LiveRoomTelemetryState {
  const LiveRoomTelemetryState({
    this.stats,
    this.listeners = const [],
    this.viewerEvents = const [],
  });

  final LiveRoomStats? stats;
  final List<ListenerViewer> listeners;
  final List<LiveViewerEvent> viewerEvents;

  LiveRoomTelemetryState copyWith({
    LiveRoomStats? stats,
    List<ListenerViewer>? listeners,
    List<LiveViewerEvent>? viewerEvents,
  }) {
    return LiveRoomTelemetryState(
      stats: stats ?? this.stats,
      listeners: listeners ?? this.listeners,
      viewerEvents: viewerEvents ?? this.viewerEvents,
    );
  }
}

/// Owns the realtime room telemetry subscriptions.
///
/// The host is always injected into the stage snapshot from the authoritative
/// room profile. This prevents the host tile from disappearing simply because
/// the analytics query only returns guest speaker members.
class LiveRoomTelemetryNotifier extends Notifier<LiveRoomTelemetryState> {
  StreamSubscription<LiveRoomStats>? _statsSub;
  StreamSubscription<LiveViewerEvent>? _eventsSub;
  int _roomId = 0;
  LiveSpeaker? _hostSpeaker;

  @override
  LiveRoomTelemetryState build() {
    ref.onDispose(() {
      _statsSub?.cancel();
      _eventsSub?.cancel();
      _statsSub = null;
      _eventsSub = null;
    });
    return const LiveRoomTelemetryState();
  }

  void startListening(int roomId) {
    if (_statsSub != null && _roomId == roomId) return;
    stopListening();
    _roomId = roomId;
    final repo = ref.read(liveRepositoryProvider);

    // Resolve the authoritative host profile once per room. No placeholder
    // identity is used when the real profile is available.
    repo.getLiveRoom(roomId).then((room) {
      if (_roomId != roomId || !ref.mounted) return;
      _hostSpeaker = LiveSpeaker(
        id: 'host:$roomId',
        name: room.host.name,
        avatar: room.host.avatar,
        isHost: true,
      );
      final current = state.stats;
      if (current != null) {
        state = state.copyWith(stats: _ensureHost(current));
      }
    }).catchError((_) {
      // The realtime stats stream remains authoritative; do not fabricate a
      // host profile if the room profile cannot be resolved.
    });

    final statsStream = repo.liveStatsStream(roomId);
    final eventsStream = repo.liveViewerEvents(roomId);
    _statsSub = statsStream.listen((stats) {
      state = state.copyWith(stats: _ensureHost(stats));
    });
    _eventsSub = eventsStream.listen(_onViewerEvent);
  }

  LiveRoomStats _ensureHost(LiveRoomStats stats) {
    final host = _hostSpeaker;
    if (host == null) return stats;
    final hasHost = stats.speakers.any((speaker) => speaker.isHost);
    if (hasHost) return stats;
    return LiveRoomStats(
      listeners: stats.listeners,
      peakListeners: stats.peakListeners,
      online: stats.online,
      startedAt: stats.startedAt,
      network: stats.network,
      hostSpeaking: stats.hostSpeaking,
      speakers: [host, ...stats.speakers],
    );
  }

  void stopListening() {
    _statsSub?.cancel();
    _statsSub = null;
    _eventsSub?.cancel();
    _eventsSub = null;
    _hostSpeaker = null;
    _roomId = 0;
    try {
      if (state.stats != null || state.listeners.isNotEmpty) {
        state = const LiveRoomTelemetryState();
      }
    } catch (_) {}
  }

  void _onViewerEvent(LiveViewerEvent event) {
    final current = List<ListenerViewer>.from(state.listeners);
    if (event.joined) {
      current.add(ListenerViewer(
        id: event.id,
        name: event.name,
        avatar: event.avatar,
      ));
      if (current.length > 6) current.removeAt(0);
    } else {
      current.removeWhere((v) => v.id == event.id);
    }

    final events = [...state.viewerEvents, event];
    state = state.copyWith(
      viewerEvents: events.length > 40 ? events.sublist(events.length - 40) : events,
      listeners: current,
    );
  }
}

final liveRoomTelemetryProvider =
    NotifierProvider<LiveRoomTelemetryNotifier, LiveRoomTelemetryState>(
      LiveRoomTelemetryNotifier.new,
    );
