import 'package:ecocast/core/widgets/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a failed cover stops animating even at a subpixel width', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 0.1,
            child: AppNetworkImage(url: 'https://example.invalid/cover.jpg'),
          ),
        ),
      ),
    );
    final element = tester.element(find.byType(Image));
    final image = element.widget as Image;
    expect((image.image as ResizeImage).width, 1);

    final fallback = image.errorBuilder!(element, StateError('offline'), null);
    await tester.pumpWidget(MaterialApp(home: fallback));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
