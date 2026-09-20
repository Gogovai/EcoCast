import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;

import '../../core/config/supabase_config.dart';

/// Batches engagement events and flushes them to Supabase in the background.
///
/// Events are buffered in memory and written to `engagement_events` every
/// [flushInterval] or when the buffer exceeds [maxBatchSize], whichever
/// comes first. A flush is also triggered on `pause` and `complete` events
/// so creators see timely data for the most analytically interesting moments.
class EngagementTracker {
  EngagementTracker._();

  static final EngagementTracker instance = EngagementTracker._();

  static const Duration flushInterval = Duration(seconds: 30);
  static const int maxBatchSize = 50;

  Timer? _flushTimer;
  final List<_EngagementEvent> _buffer = [];
  bool _flushing = false;

  /// Starts the periodic flush timer. Safe to call multiple times.
  void start() {
    _flushTimer?.cancel();
    _flushTimer = Timer.periodic(flushInterval, (_) => flush());
  }

  /// Starts the flush timer on demand (idempotent). The tracker only arms its
  /// timer once a real, authenticated event arrives, so an idle player — or a
  /// demo/test session with no Supabase client — never leaves a live timer
  /// behind.
  void _ensureStarted() {
    _flushTimer ??= Timer.periodic(flushInterval, (_) => flush());
  }

  /// Stops the periodic timer and flushes any remaining events.
  void stop() {
    _flushTimer?.cancel();
    _flushTimer = null;
    flush();
  }

  /// Records a single engagement event.
  ///
  /// [eventType] must be one of: play, pause, seek_forward, seek_backward,
  /// skip, complete, speed_change.
  /// [episodeId] is the UUID of the episode being engaged with.
  /// [positionSeconds] is the playback position when the event occurred.
  void record({
    required String eventType,
    required String episodeId,
    required double positionSeconds,
  }) {
    final client = SupabaseConfig.tryResolveClient();
    final userId = client?.auth.currentUser?.id;
    if (userId == null) return;

    _ensureStarted();

    _buffer.add(_EngagementEvent(
      userId: userId,
      episodeId: episodeId,
      eventType: eventType,
      positionSeconds: positionSeconds,
      createdAt: DateTime.now().toUtc(),
    ));

    // Flush immediately on high-value events.
    if (eventType == 'pause' || eventType == 'complete') {
      flush();
    } else if (_buffer.length >= maxBatchSize) {
      flush();
    }
  }

  /// Sends buffered events to Supabase and clears the buffer.
  Future<void> flush() async {
    if (_buffer.isEmpty || _flushing) return;
    _flushing = true;

    final client = SupabaseConfig.tryResolveClient();
    if (client == null) {
      _buffer.clear();
      _flushing = false;
      return;
    }

    final batch = _buffer.toList();
    _buffer.clear();

    try {
      await client.from('engagement_events').insert(batch.map((e) => {
            'user_id': e.userId,
            'episode_id': e.episodeId,
            'event_type': e.eventType,
            'position_seconds': e.positionSeconds,
            'created_at': e.createdAt.toIso8601String(),
          }).toList());
    } catch (e) {
      debugPrint('[engagement] flush failed: $e');
      // Re-enqueue so events aren't lost on transient failures.
      _buffer.insertAll(0, batch);
    } finally {
      _flushing = false;
    }
  }

  /// Dispose resources — call on app shutdown.
  void dispose() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _buffer.clear();
  }
}

class _EngagementEvent {
  const _EngagementEvent({
    required this.userId,
    required this.episodeId,
    required this.eventType,
    required this.positionSeconds,
    required this.createdAt,
  });

  final String userId;
  final String episodeId;
  final String eventType;
  final double positionSeconds;
  final DateTime createdAt;
}
