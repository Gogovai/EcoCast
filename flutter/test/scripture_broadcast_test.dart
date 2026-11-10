// ═══════════════════════════════════════════════════════════════════
// Scripture broadcast provider tests.
//
// Pins the hardening around the live-room Bible overlay:
//   * re-subscribing the same room must not wipe a visible passage
//   * a payload that parses to no verse text must never replace the
//     passage already on screen (the "empty card + label" regression)
//   * `fullText`-only payloads are recovered as a single verse
//   * listeners dismiss locally without broadcasting a room-wide clear
// ═══════════════════════════════════════════════════════════════════
import 'dart:async';

import 'package:ecocast/features/live/bible/bible_models.dart';
import 'package:ecocast/features/live/bible/scripture_broadcast_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ScripturePassage richPassage() => const ScripturePassage(
  version: 'KJV',
  book: 'John',
  chapter: 3,
  verseStart: 16,
  verseEnd: 16,
  verses: [
    BibleVerse(
      version: 'KJV',
      book: 'John',
      chapter: 3,
      verse: 16,
      text: 'For God so loved the world.',
    ),
  ],
);

Map<String, dynamic> richPayload() => {
  'version': 'KJV',
  'book': 'John',
  'chapter': 3,
  'verseStart': 16,
  'verseEnd': 16,
  'reference': 'John 3:16',
  'fullText': 'For God so loved the world.',
  'verses': [
    {
      'book': 'John',
      'chapter': 3,
      'verse': 16,
      'text': 'For God so loved the world.',
    },
  ],
};

void main() {
  late ProviderContainer container;
  ScriptureBroadcastNotifier notifier() =>
      container.read(scriptureBroadcastProvider.notifier);
  ScripturePassage? state() => container.read(scriptureBroadcastProvider);

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
  });

  test('broadcast() puts the passage on screen', () {
    notifier().broadcast(richPassage());
    expect(state()?.reference, 'John 3:16');
    expect(state()?.verses.single.text, isNotEmpty);
  });

  test('re-subscribing the same room does not wipe the passage', () {
    // No Supabase client in tests — subscribe still records the room.
    notifier().subscribe(7);
    notifier().broadcast(richPassage());
    notifier().subscribe(7); // overlay remount for the same room
    expect(
      state(),
      isNotNull,
      reason: 'a remount must not clear an on-screen passage',
    );
    expect(state()?.verses, isNotEmpty);
  });

  test('empty payload never replaces a passage that is on screen', () {
    final n = notifier();
    n.applySharedPayload(richPayload());
    expect(state()?.verses.single.text, 'For God so loved the world.');

    // A payload with no usable verse text (the "empty card + label"
    // regression) must be ignored while text is displayed.
    n.applySharedPayload({
      'version': 'KJV',
      'book': 'John',
      'chapter': 3,
      'verseStart': 16,
      'verseEnd': 16,
      'verses': <dynamic>[],
    });
    expect(
      state()?.verses.single.text,
      'For God so loved the world.',
      reason: 'empty payload must not blank the overlay',
    );
  });

  test('fullText-only payload is recovered as a verse', () {
    final n = notifier();
    n.applySharedPayload({
      'version': 'KJV',
      'book': 'John',
      'chapter': 3,
      'verseStart': 16,
      'verseEnd': 16,
      'fullText': 'For God so loved the world.',
      'verses': <dynamic>[],
    });
    expect(state(), isNotNull);
    expect(state()!.verses.single.text, 'For God so loved the world.');
    expect(state()!.reference, 'John 3:16');
  });

  test('rich payload round-trips through applySharedPayload', () {
    notifier().applySharedPayload(richPayload());
    expect(state()?.book, 'John');
    expect(state()?.chapter, 3);
    expect(state()?.verseStart, 16);
    expect(state()?.verses.single.text, 'For God so loved the world.');
  });

  test('dismissLocal clears only this device, clear() clears for all', () {
    final n = notifier();
    n.broadcast(richPassage());
    expect(state(), isNotNull);
    n.dismissLocal();
    expect(state(), isNull);

    n.broadcast(richPassage());
    expect(state(), isNotNull);
    n.clear(); // also nulls local state (the broadcast is a no-op in tests)
    expect(state(), isNull);
  });

  test('subscribing a different room resets state', () {
    final n = notifier();
    n.subscribe(7);
    n.broadcast(richPassage());
    expect(state(), isNotNull);
    n.subscribe(8); // room changed — old passage must not leak
    expect(state(), isNull);
  });

  test('late scripture cleanup preserves a replacement room lease', () {
    final n = notifier();
    final oldLease = Object();
    final newLease = Object();
    n.subscribe(7, lease: oldLease);
    n.broadcast(richPassage());
    n.subscribe(7, lease: newLease);
    n.unsubscribe(expectedRoomId: 7, expectedLease: oldLease);
    expect(state(), isNotNull);
    n.unsubscribe(expectedRoomId: 8, expectedLease: newLease);
    expect(state(), isNotNull);
    n.unsubscribe(expectedRoomId: 7, expectedLease: newLease);
    expect(state(), isNull);
  });

  test(
    'broadcast awaits the RPC and reports failure with the prior overlay',
    () async {
      final request = Completer<void>();
      container.dispose();
      container = ProviderContainer(
        overrides: [
          scriptureBroadcastProvider.overrideWith(
            () => ScriptureBroadcastNotifier(
              publishSource: (roomId, event, payload) {
                expect(roomId, 7);
                expect(event, 'scripture_shared');
                expect(payload['fullText'], isNotEmpty);
                return request.future;
              },
            ),
          ),
        ],
      );
      final n = notifier();
      n.subscribe(7);
      var completed = false;
      final result = n.broadcast(richPassage()).then((value) {
        completed = true;
        return value;
      });
      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);
      request.completeError(StateError('RPC denied'));
      expect(await result, isFalse);
      expect(state(), isNull);
    },
  );

  test(
    'a failed clear preserves the previously shared passage for retry',
    () async {
      var fail = false;
      container.dispose();
      container = ProviderContainer(
        overrides: [
          scriptureBroadcastProvider.overrideWith(
            () => ScriptureBroadcastNotifier(
              publishSource: (_, _, _) async {
                if (fail) throw StateError('offline');
              },
            ),
          ),
        ],
      );
      final n = notifier();
      n.subscribe(7);
      expect(await n.broadcast(richPassage()), isTrue);
      fail = true;
      expect(await n.clear(), isFalse);
      expect(state()?.reference, 'John 3:16');
    },
  );

  test('late RPC failure cannot restore a passage into another room', () async {
    final request = Completer<void>();
    container.dispose();
    container = ProviderContainer(
      overrides: [
        scriptureBroadcastProvider.overrideWith(
          () => ScriptureBroadcastNotifier(
            publishSource: (_, _, _) => request.future,
          ),
        ),
      ],
    );
    final n = notifier();
    n.subscribe(7);
    final oldSession = n.roomSession;
    final result = n.broadcast(richPassage());
    n.subscribe(8);
    request.completeError(StateError('old room rejected'));
    expect(await result, isFalse);
    expect(n.roomSession, isNot(oldSession));
    expect(state(), isNull);
  });

  test(
    'pending RPC failure cannot change a replacement lease in the same room',
    () async {
      final request = Completer<void>();
      container.dispose();
      container = ProviderContainer(
        overrides: [
          scriptureBroadcastProvider.overrideWith(
            () => ScriptureBroadcastNotifier(
              publishSource: (_, _, _) => request.future,
            ),
          ),
        ],
      );
      final n = notifier();
      n.subscribe(7, lease: Object());
      final oldSession = n.roomSession;
      final result = n.broadcast(richPassage());
      n.subscribe(7, lease: Object());
      expect(n.roomSession.generation, oldSession.generation);
      expect(n.roomSession, isNot(oldSession));
      final replacementPassage = state();
      request.completeError(StateError('old route rejected'));
      expect(await result, isFalse);
      expect(state(), same(replacementPassage));
    },
  );
}
