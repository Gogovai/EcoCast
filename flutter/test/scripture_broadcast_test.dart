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
    expect(state(), isNotNull,
        reason: 'a remount must not clear an on-screen passage');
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
    expect(state()?.verses.single.text, 'For God so loved the world.',
        reason: 'empty payload must not blank the overlay');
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
}
