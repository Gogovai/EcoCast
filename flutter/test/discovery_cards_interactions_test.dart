import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/discover/discovery_cards.dart';

void main() {
  testWidgets('a discovery card is one accessible, tappable action', (
    tester,
  ) async {
    var tapCount = 0;
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: DiscoveryCard(
                coverUrl: '',
                title: 'Episode title',
                subtitle: 'Creator name',
                showPlayButton: true,
                onTap: () => tapCount++,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(InkWell), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(DiscoveryCard)),
        matchesSemantics(
          label: 'Episode title\nCreator name',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          isImage: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
      );
      await tester.tap(find.text('Episode title'));
      await tester.pump();

      expect(tapCount, 1);
    } finally {
      semantics.dispose();
    }
  });
}
