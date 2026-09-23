// ═══════════════════════════════════════════════════════════════════
// Widget tests: the primary bottom navigation.
//
// The shell exposes exactly four destinations, in this order:
//
//   0 Discover · 1 Live · 2 Library · 3 Profile
//
// These tests pin the contract the shell relies on — the label/order of the
// items and the index handed back on tap — so the nav order can never drift
// from `MainShell`'s page list without a failure here.
// ═══════════════════════════════════════════════════════════════════
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/widgets/bottom_nav_bar.dart';

const _expectedOrder = ['Discover', 'Live', 'Library', 'Profile'];

Future<void> _pumpNav(
  WidgetTester tester, {
  int currentIndex = 0,
  ValueChanged<int>? onSelect,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: const SizedBox.shrink(),
        bottomNavigationBar: BottomNavBar(
          currentIndex: currentIndex,
          onSelect: onSelect ?? (_) {},
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('Bottom navigation destinations', () {
    testWidgets('shows Discover, Live, Library and Profile in that order',
        (tester) async {
      await _pumpNav(tester);

      for (final label in _expectedOrder) {
        expect(find.text(label), findsOneWidget, reason: 'missing "$label"');
      }

      // Left-to-right order matches the shell's page indexes.
      final xs = _expectedOrder
          .map((l) => tester.getCenter(find.text(l)).dx)
          .toList();
      expect(xs, orderedEquals([...xs]..sort()));
    });

    testWidgets('Charts and Feed are no longer primary destinations',
        (tester) async {
      await _pumpNav(tester);

      expect(find.text('Charts'), findsNothing);
      expect(find.text('Feed'), findsNothing);
      expect(find.text('My Library'), findsNothing);
    });

    testWidgets('tapping a destination reports its shell index',
        (tester) async {
      final taps = <int>[];
      await _pumpNav(tester, onSelect: taps.add);

      for (var i = 0; i < _expectedOrder.length; i++) {
        await tester.tap(find.text(_expectedOrder[i]));
        await tester.pump();
      }

      expect(taps, [0, 1, 2, 3]);
    });

    testWidgets('the active destination is announced as selected',
        (tester) async {
      await _pumpNav(tester, currentIndex: 2);

      // `isSemantics` (not `matchesSemantics`): we only pin the properties
      // that matter here, so the assertion doesn't break when the framework
      // adds unrelated semantic flags.
      expect(
        tester.getSemantics(find.text('Library')),
        isSemantics(
          label: 'Library',
          isSelected: true,
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Profile')),
        isSemantics(
          label: 'Profile',
          isSelected: false,
          isButton: true,
          hasTapAction: true,
        ),
      );
    });
  });
}
