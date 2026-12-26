import 'package:ecocast/screens/discover_screen.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final height in <double?>[null, 202]) {
    for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
      testWidgets('Discover keeps cards on one row ($height, $kind)', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 350,
                child: DiscoverShelf(
                  height: height,
                  children: [
                    for (var i = 0; i < 7; i++)
                      SizedBox(
                        width: 145,
                        height: 180,
                        child: ColoredBox(
                          color: Colors.green,
                          child: Text('Card $i'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        final first = tester.getTopLeft(find.text('Card 0'));
        expect(first.dx, 20);
        final third = find.text('Card 2');
        expect(tester.getTopLeft(third).dy, first.dy);
        expect(third.hitTestable(), findsNothing);
        await tester.dragFrom(
          const Offset(290, 90),
          const Offset(-205, 0),
          kind: kind,
        );
        await tester.pumpAndSettle();
        expect(third.hitTestable(), findsOneWidget);
        expect(tester.getTopLeft(third).dy, first.dy);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
