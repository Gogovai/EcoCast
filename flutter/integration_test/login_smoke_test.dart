// Minimal integration smoke test: boots the real app in a browser (demo
// mode), signs in through the Google button (mock auth in demo mode) and
// asserts the home feed appears. Used to validate the e2e harness; the full
// walk lives in app_walk_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:ecocast/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('demo login lands on home', (tester) async {
    app.main();

    // Boot is async (Hive, audio engine, providers) — poll for the auth
    // screen instead of assuming the first frame is ready.
    var signedIn = false;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (find.text('Continue with Google').evaluate().isNotEmpty) break;
      if (find.textContaining('Demo Creator').evaluate().isNotEmpty) {
        signedIn = true;
        break;
      }
    }
    if (signedIn) {
      // A previous run restored a session — home already visible.
      expect(find.text('Home'), findsOneWidget);
      return;
    }

    // Demo mode: Google sign-in completes instantly (mock repository).
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (find.textContaining('Demo Creator').evaluate().isNotEmpty) break;
    }

    // Home feed for the demo creator.
    expect(find.textContaining('Demo Creator'), findsWidgets);
    expect(find.text('Home'), findsOneWidget);
  });
}
