import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/live_repository.dart';
import 'live_data.dart';
import 'live_voice_service.dart';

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

  @override
  LiveRoomTelemetryState build() {
    ref.listen(liveVoiceProvider, (previous, next) {
      final stats = state.stats;
      if (stats == null) return;
      final quality = next.connectionQuality ?? NetworkQuality.unknown;
      if (stats.network != quality) {
        state = state.copyWith(stats: stats.copyWith(network: quality));
      }
    });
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
    _statsSub = repo.liveStatsStream(roomId).listen((stats) {
      final quality = ref.read(liveVoiceProvider).connectionQuality ??
          NetworkQuality.unknown;
      state = state.copyWith(stats: stats.copyWith(network: quality));
    });
    _eventsSub = repo.liveViewerEvents(roomId).listen(_onViewerEvent);
  }

  void stopListening({int? roomId}) {
    if (roomId != null && roomId != _roomId) return;
    _statsSub?.cancel();
    _statsSub = null;
    _eventsSub?.cancel();
    _eventsSub = null;
    _roomId = 0;
    if (ref.mounted) state = const LiveRoomTelemetryState();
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
