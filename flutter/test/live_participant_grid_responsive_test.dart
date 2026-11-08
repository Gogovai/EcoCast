import 'package:ecocast/features/live/widgets/live_participant_grid.dart';
import 'package:ecocast/features/live/live_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final viewportWidth in <double>[320, 375, 768]) {
    testWidgets('live stage seats fit a ${viewportWidth.toInt()}dp viewport', (
      tester,
    ) async {
      tester.view.physicalSize = Size(viewportWidth, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var invites = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveParticipantGrid(
              speakers: const [],
              maxSlots: 8,
              onTapEmptySlot: () => invites++,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Calling #1'), findsOneWidget);
      expect(find.text('Calling #4'), findsOneWidget);
      expect(find.text('Calling #8'), findsOneWidget);
      final first = tester.getTopLeft(find.text('Calling #1'));
      final fourth = tester.getTopLeft(find.text('Calling #4'));
      final fifth = tester.getTopLeft(find.text('Calling #5'));
      expect((first.dy - fourth.dy).abs(), lessThan(1));
      expect(fifth.dy, greaterThan(first.dy));

      await tester.tap(find.text('Calling #1'));
      await tester.pump();
      expect(invites, 1);
    });
  }
  testWidgets('silence does not mean a speaker microphone is muted', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LiveParticipantGrid(
            maxSlots: 1,
            speakers: [
              LiveSpeaker(
                id: 'speaker',
                name: 'Quiet speaker',
                avatar: '',
                isHost: false,
                speaking: false,
                isMuted: false,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    expect(find.byIcon(Icons.mic_off_rounded), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LiveParticipantGrid(
            maxSlots: 1,
            speakers: [
              LiveSpeaker(
                id: 'speaker',
                name: 'Muted speaker',
                avatar: '',
                isHost: false,
                speaking: false,
                isMuted: true,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.mic_off_rounded), findsOneWidget);
  });

}
