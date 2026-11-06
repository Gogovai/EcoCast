import 'package:ecocast/widgets/bottom_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('bottom navigation exposes four accessible destinations',
      (tester) async {
    var selected = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: BottomNavBar(
            currentIndex: 1,
            onSelect: (index) => selected = index,
          ),
        ),
      ),
    );

    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.byType(InkWell), findsNWidgets(4));

    await tester.tap(find.text('Library'));
    expect(selected, 2);
  });

  testWidgets('bottom navigation fits narrow phone viewport',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: BottomNavBar(
            currentIndex: 0,
            onSelect: (_) {},
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Profile'), findsOneWidget);
  });
}
