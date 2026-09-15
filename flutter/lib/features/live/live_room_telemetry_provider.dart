import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/live_repository.dart';
import 'live_data.dart';

/// State holder for the live-room telemetry of the currently joined room.
///
/// Subscribes to the repository's stats + viewer streams and derives the
/// compact [listeners] avatar list (capped) for the audience HUD.
class LiveRoomTelemetryState {
  const LiveRoomTelemetryState({
    this.stats,
    this.listeners = const [],
    this.viewerEvents = const [],
  });

  /// Latest telemetry snapshot (null until the first event arrives).
  final LiveRoomStats? stats;

  /// Current viewers in the room (newest last, capped at 6 for the HUD row).
  final List<ListenerViewer> listeners;

  /// Recent join/leave events (newest last, capped for memory).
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

/// Notifier that owns the telemetry subscriptions for one room at a time.
class LiveRoomTelemetryNotifier extends Notifier<LiveRoomTelemetryState> {
  StreamSubscription<LiveRoomStats>? _statsSub;
  StreamSubscription<LiveViewerEvent>? _eventsSub;
  int _roomId = 0;

  @override
  LiveRoomTelemetryState build() {
    // Riverpod 3 Notifiers have no dispose hook — guarantee subscription
    // cleanup if this notifier is ever recreated/invalidated.
    ref.onDispose(() {
      _statsSub?.cancel();
      _eventsSub?.cancel();
      _statsSub = null;
      _eventsSub = null;
    });
    return const LiveRoomTelemetryState();
  }

  /// Subscribe to telemetry for [roomId] (re-subscribes if the room changed).
  void startListening(int roomId) {
    if (_statsSub != null && _roomId == roomId) return;
    stopListening();
    _roomId = roomId;
    final repo = ref.read(liveRepositoryProvider);
    // Grab both streams before listening so both controllers exist when the
    // first onListen fires (the mock seeds events on listen).
    final statsStream = repo.liveStatsStream(roomId);
    final eventsStream = repo.liveViewerEvents(roomId);
    _statsSub = statsStream.listen(
      (stats) => state = state.copyWith(stats: stats),
    );
    _eventsSub = eventsStream.listen(_onViewerEvent);
  }

  /// Cancel subscriptions and reset state (e.g. when leaving the room).
  void stopListening() {
    _statsSub?.cancel();
    _statsSub = null;
    _eventsSub?.cancel();
    _eventsSub = null;
    try {
      if (state.stats != null || state.listeners.isNotEmpty) {
        state = const LiveRoomTelemetryState();
      }
    } catch (_) {
      // Provider already disposed — subscriptions are cancelled, nothing to do.
    }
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
      viewerEvents:
          events.length > 40 ? events.sublist(events.length - 40) : events,
      listeners: current,
    );
  }

}

/// Telemetry for the currently joined live room.
final liveRoomTelemetryProvider =
    NotifierProvider<LiveRoomTelemetryNotifier, LiveRoomTelemetryState>(
      LiveRoomTelemetryNotifier.new,
    );
