import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/reaction_repository.dart';
import 'live_reaction.dart';

/// Reaction state for the currently featured / joined live room.
class LiveReactionState {
  const LiveReactionState({this.counts = const {}, this.pending = const []});

  /// Session reaction count per type (drives the tray badges).
  final Map<ReactionType, int> counts;

  /// Recently arrived reactions (newest last, capped). The floating layer
  /// consumes these by id — each entry becomes one animated bubble.
  final List<LiveReaction> pending;

  int get total => counts.values.fold(0, (sum, c) => sum + c);

  LiveReactionState copyWith({
    Map<ReactionType, int>? counts,
    List<LiveReaction>? pending,
  }) {
    return LiveReactionState(
      counts: counts ?? this.counts,
      pending: pending ?? this.pending,
    );
  }
}

/// Notifier that owns the reaction subscription for one room at a time.
///
/// All reactions — local taps and (later) remote ones from Supabase
/// Realtime — arrive through the repository's batched [reactionStream], so
/// the UI is a pure projection of that feed.
class LiveReactionNotifier extends Notifier<LiveReactionState> {
  StreamSubscription<List<LiveReaction>>? _sub;
  int _roomId = 0;
  int _generation = 0;
  Object? _lease;

  @override
  LiveReactionState build() {
    // Riverpod 3 Notifiers have no dispose hook — guarantee cleanup if this
    // notifier is ever recreated/invalidated.
    ref.onDispose(() {
      _generation++;
      _sub?.cancel();
      _sub = null;
    });
    return const LiveReactionState();
  }

  /// Subscribe to reactions for [roomId] (re-subscribes if the room changed).
  void startListening(int roomId, {Object? lease}) {
    if (_sub != null && _roomId == roomId) {
      _lease = lease;
      return;
    }
    stopListening();
    _roomId = roomId;
    _lease = lease;
    final generation = _generation;
    _sub = ref.read(reactionRepositoryProvider).reactionStream(roomId).listen((
      batch,
    ) {
      if (ref.mounted && generation == _generation) _onBatch(batch);
    });
  }

  /// Cancel the subscription and reset state (e.g. when leaving the room).
  void stopListening({int? expectedRoomId, Object? expectedLease}) {
    if ((expectedRoomId != null && expectedRoomId != _roomId) ||
        (expectedLease != null && !identical(expectedLease, _lease)))
      return;
    _generation++;
    _roomId = 0;
    _lease = null;
    _sub?.cancel();
    _sub = null;
    try {
      if (state.counts.isNotEmpty || state.pending.isNotEmpty) {
        state = const LiveReactionState();
      }
    } catch (_) {
      // Provider already disposed — subscription is cancelled, nothing to do.
    }
  }

  void _onBatch(List<LiveReaction> batch) {
    final counts = Map<ReactionType, int>.from(state.counts);
    for (final reaction in batch) {
      counts[reaction.type] = (counts[reaction.type] ?? 0) + 1;
    }
    final pending = [...state.pending, ...batch];
    state = state.copyWith(
      counts: counts,
      pending: pending.length > 40
          ? pending.sublist(pending.length - 40)
          : pending,
    );
  }

  /// Send one reaction of [type] (fires on the repository, returns via the
  /// stream — no optimistic UI state to desync).
  void send(ReactionType type) {
    if (_roomId == 0) return;
    final generation = _generation;
    final reaction = LiveReaction(
      id: DateTime.now().microsecondsSinceEpoch,
      type: type,
      timestamp: DateTime.now(),
    );
    final counts = Map<ReactionType, int>.from(state.counts);
    counts[type] = (counts[type] ?? 0) + 1;
    state = state.copyWith(
      counts: counts,
      pending: [...state.pending, reaction],
    );

    ref.read(reactionRepositoryProvider).sendReaction(_roomId, type).catchError(
      (Object error, StackTrace stack) {
        debugPrint('[live_reaction] send failed: $error\n$stack');
        if (!ref.mounted || generation != _generation) return;
        final updatedCounts = Map<ReactionType, int>.from(state.counts);
        final current = updatedCounts[type] ?? 0;
        if (current <= 1) {
          updatedCounts.remove(type);
        } else {
          updatedCounts[type] = current - 1;
        }
        state = state.copyWith(counts: updatedCounts);
      },
    );
  }
}

/// Reactions for the currently featured / joined live room.
final liveReactionProvider =
    NotifierProvider<LiveReactionNotifier, LiveReactionState>(
      LiveReactionNotifier.new,
    );
