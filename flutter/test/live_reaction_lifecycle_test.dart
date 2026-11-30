import 'dart:async';

import 'package:ecocast/features/live/live_reaction.dart';
import 'package:ecocast/features/live/live_reaction_provider.dart';
import 'package:ecocast/repositories/reaction_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Reactions implements ReactionRepository {
  final sends = <Completer<void>>[];
  final rooms = <int>[];
  final streams = <int, StreamController<List<LiveReaction>>>{};
  @override
  List<ReactionType> getReactionTypes() => ReactionType.values;
  @override
  Stream<List<LiveReaction>> reactionStream(int roomId) =>
      streams.putIfAbsent(roomId, () => StreamController.broadcast()).stream;
  @override
  Future<void> sendReaction(int roomId, ReactionType type) {
    rooms.add(roomId);
    final result = Completer<void>();
    sends.add(result);
    return result.future;
  }

  Future<void> close() async {
    for (final send in sends) {
      if (!send.isCompleted) send.complete();
    }
    for (final stream in streams.values) {
      await stream.close();
    }
  }
}

void main() {
  late _Reactions repository;
  late ProviderContainer container;
  late LiveReactionNotifier notifier;
  setUp(() {
    repository = _Reactions();
    container = ProviderContainer(
      overrides: [reactionRepositoryProvider.overrideWithValue(repository)],
    );
    notifier = container.read(liveReactionProvider.notifier);
    notifier.startListening(1);
  });
  tearDown(() async {
    container.dispose();
    await repository.close();
  });

  test('late failure cannot decrement a new room reaction', () async {
    notifier.send(ReactionType.heart);
    notifier.startListening(2);
    notifier.send(ReactionType.heart);
    repository.sends.first.completeError(StateError('offline'));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(liveReactionProvider).total, 1);
  });

  test('late failure cannot affect a new visit to the same room', () async {
    notifier.send(ReactionType.heart);
    notifier.stopListening();
    notifier.startListening(1);
    notifier.send(ReactionType.heart);
    repository.sends.first.completeError(StateError('offline'));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(liveReactionProvider).total, 1);
  });

  test('leaving disables sends', () {
    notifier.stopListening();
    notifier.send(ReactionType.heart);
    expect(repository.rooms, isEmpty);
    expect(container.read(liveReactionProvider).total, 0);
  });

  test('failed reaction removes its optimistic pending animation', () async {
    notifier.send(ReactionType.heart);
    repository.sends.first.completeError(StateError('offline'));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(liveReactionProvider).total, 0);
    expect(container.read(liveReactionProvider).pending, isEmpty);
  });

  test('failure after provider disposal is handled', () async {
    notifier.send(ReactionType.heart);
    container.dispose();
    repository.sends.first.completeError(StateError('offline'));
    await Future<void>.delayed(Duration.zero);
  });

  test('stream errors are handled without losing later reactions', () async {
    repository.streams[1]!.addError(StateError('connection lost'));
    repository.streams[1]!.add([
      LiveReaction(id: 1, type: ReactionType.heart, timestamp: DateTime.now()),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(liveReactionProvider).total, 1);
    expect(container.read(liveReactionProvider).pending, isEmpty);
    notifier.send(ReactionType.heart);
    expect(container.read(liveReactionProvider).pending, hasLength(1));
  });
}
