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
  }) => LiveRoomTelemetryState(
    stats: stats ?? this.stats,
    listeners: listeners ?? this.listeners,
    viewerEvents: viewerEvents ?? this.viewerEvents,
  );
}

class LiveRoomTelemetryNotifier extends Notifier<LiveRoomTelemetryState> {
  StreamSubscription<LiveRoomStats>? _statsSub;
  StreamSubscription<LiveViewerEvent>? _eventsSub;
  int _roomId = 0;
  int _generation = 0;
  Object? _lease;

  @override
  LiveRoomTelemetryState build() {
    ref.onDispose(() {
      _generation++;
      _statsSub?.cancel();
      _eventsSub?.cancel();
      _statsSub = null;
      _eventsSub = null;
    });
    return const LiveRoomTelemetryState();
  }

  void startListening(int roomId, {Object? lease}) {
    if (_statsSub != null && _roomId == roomId) {
      _lease = lease;
      return;
    }
    stopListening();
    _roomId = roomId;
    _lease = lease;
    final generation = _generation;
    final repo = ref.read(liveRepositoryProvider);
    _statsSub = repo.liveStatsStream(roomId).listen((stats) {
      if (ref.mounted && generation == _generation)
        state = state.copyWith(stats: stats);
    });
    _eventsSub = repo.liveViewerEvents(roomId).listen((event) {
      if (ref.mounted && generation == _generation) _onViewerEvent(event);
    });
  }

  void stopListening({int? expectedRoomId, Object? expectedLease}) {
    if ((expectedRoomId != null && expectedRoomId != _roomId) ||
        (expectedLease != null && !identical(expectedLease, _lease)))
      return;
    _generation++;
    _lease = null;
    _statsSub?.cancel();
    _statsSub = null;
    _eventsSub?.cancel();
    _eventsSub = null;
    _roomId = 0;
    try {
      state = const LiveRoomTelemetryState();
    } catch (_) {}
  }

  void _onViewerEvent(LiveViewerEvent event) {
    final current = List<ListenerViewer>.from(state.listeners);
    if (event.joined) {
      current.removeWhere((v) => v.id == event.id);
      current.add(
        ListenerViewer(id: event.id, name: event.name, avatar: event.avatar),
      );
      if (current.length > 6) current.removeAt(0);
    } else {
      current.removeWhere((v) => v.id == event.id);
    }
    final events = [...state.viewerEvents, event];
    state = state.copyWith(
      viewerEvents: events.length > 40
          ? events.sublist(events.length - 40)
          : events,
      listeners: current,
    );
  }
}

final liveRoomTelemetryProvider =
    NotifierProvider<LiveRoomTelemetryNotifier, LiveRoomTelemetryState>(
      LiveRoomTelemetryNotifier.new,
    );
