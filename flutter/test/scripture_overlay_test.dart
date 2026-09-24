// ═══════════════════════════════════════════════════════════════════
// Scripture overlay widget tests.
//
//   * the listener's "Tap to dismiss" hint actually dismisses (it was
//     previously a dead hint — no handler anywhere)
//   * _dismiss() with no callback never fades the card to opacity 0
//     while state still says it should be visible
// ═══════════════════════════════════════════════════════════════════
import 'package:ecocast/features/live/bible/bible_models.dart';
import 'package:ecocast/features/live/bible/scripture_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ScripturePassage passage() => const ScripturePassage(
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

Future<void> pumpOverlay(
  WidgetTester tester, {
  required bool isHost,
  VoidCallback? onDismiss,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            ScriptureOverlay(
              passage: passage(),
              isHost: isHost,
              onDismiss: onDismiss,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle(); // entrance animation
}

void main() {
  testWidgets('listener: tapping the hint runs onDismiss', (tester) async {
    var dismissed = false;
    await pumpOverlay(
      tester,
      isHost: false,
      onDismiss: () => dismissed = true,
    );

    expect(find.text('For God so loved the world.'), findsOneWidget);
    expect(find.text('Tap to dismiss'), findsOneWidget);

    await tester.tap(find.text('Tap to dismiss'));
    await tester.pumpAndSettle(); // fade-out then callback

    expect(dismissed, isTrue,
        reason: 'the hint must be wired to a dismiss action');
  });

  testWidgets('listener: verse text is rendered from the passage',
      (tester) async {
    await pumpOverlay(tester, isHost: false, onDismiss: () {});
    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.textContaining('For God so loved'), findsOneWidget);
  });

  testWidgets('host: _dismiss with no callback never hides the card',
      (tester) async {
    await pumpOverlay(tester, isHost: true, onDismiss: null);

    // Host header shows the close icon; tapping it must be a no-op when no
    // callback is attached (previously it faded the card to opacity 0 while
    // provider state still said the passage was on screen).
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.textContaining('For God so loved'), findsOneWidget,
        reason: 'card must remain fully visible');
    final overlay = tester.widget<FadeTransition>(
      find.ancestor(
        of: find.textContaining('For God so loved'),
        matching: find.byType(FadeTransition),
      ).first,
    );
    expect(overlay.opacity.value, 1.0);
  });
}
