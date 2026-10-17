import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/live_repository.dart';
import 'live_data.dart';

class LiveRoomTelemetryState {
  const LiveRoomTelemetryState({
    this.stats,
    this.listeners = const [],
    this.viewerEvents = const [],
    this.currentListenerIds = const [],
  });
  final LiveRoomStats? stats;
  final List<ListenerViewer> listeners;
  final List<LiveViewerEvent> viewerEvents;
  final List<String> currentListenerIds;

  LiveRoomTelemetryState copyWith({
    LiveRoomStats? stats,
    List<ListenerViewer>? listeners,
    List<LiveViewerEvent>? viewerEvents,
    List<String>? currentListenerIds,
  }) =>
      LiveRoomTelemetryState(
        stats: stats ?? this.stats,
        listeners: listeners ?? this.listeners,
        viewerEvents: viewerEvents ?? this.viewerEvents,
        currentListenerIds: currentListenerIds ?? this.currentListenerIds,
      );
}

class LiveRoomTelemetryNotifier extends Notifier<LiveRoomTelemetryState> {
  StreamSubscription<LiveRoomStats>? _statsSub;
  StreamSubscription<LiveViewerEvent>? _eventsSub;
  int _roomId = 0;

  @override
  LiveRoomTelemetryState build() {
    ref.onDispose(() { _statsSub?.cancel(); _eventsSub?.cancel(); _statsSub = null; _eventsSub = null; });
    return const LiveRoomTelemetryState();
  }

  void startListening(int roomId) {
    if (_statsSub != null && _roomId == roomId) return;
    stopListening();
    _roomId = roomId;
    final repo = ref.read(liveRepositoryProvider);
    _statsSub = repo.liveStatsStream(roomId).listen((stats) {
      final ids = List<String>.from(stats.currentListenerIds ?? const []);
      final current = <ListenerViewer>[];
      for (final id in ids) {
        final existing = current.where((v) => v.id == id).firstOrNull;
        if (existing != null) {
          current.removeWhere((v) => v.id == id);
          current.add(existing);
        }
      }
      state = state.copyWith(
        stats: stats,
        currentListenerIds: ids,
        listeners: current,
      );
    });
    _eventsSub = repo.liveViewerEvents(roomId).listen(_onViewerEvent);
  }

  void stopListening() {
    _statsSub?.cancel(); _statsSub = null; _eventsSub?.cancel(); _eventsSub = null; _roomId = 0;
    try { state = const LiveRoomTelemetryState(); } catch (_) {}
  }

  void _onViewerEvent(LiveViewerEvent event) {
    final ids = List<String>.from(state.currentListenerIds);
    if (event.joined) {
      if (!ids.contains(event.id)) ids.add(event.id);
    } else {
      ids.removeWhere((id) => id == event.id);
    }
    final current = <ListenerViewer>[];
    for (final id in ids) {
      current.add(ListenerViewer(id: id, name: event.name, avatar: event.avatar));
    }
    final events = [...state.viewerEvents, event];
    state = state.copyWith(
      currentListenerIds: ids,
      listeners: current,
      viewerEvents: events.length > 40 ? events.sublist(events.length - 40) : events,
    );
  }
}

final liveRoomTelemetryProvider = NotifierProvider<LiveRoomTelemetryNotifier, LiveRoomTelemetryState>(LiveRoomTelemetryNotifier.new);
