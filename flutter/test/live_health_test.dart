import 'package:ecocast/features/admin/live_health.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Missing samples never indicate a healthy connection', () {
    expect(RoomHealth({}).label, 'Awaiting host data');
    for (final field in ['weak', 'errors', 'mic_errors']) {
      expect(
        RoomHealth({'host_state': 'connected', field: 1}).label,
        'Check audio',
      );
    }
    expect(
      RoomHealth({'host_state': 'connected', 'heartbeat': 90}).label,
      'Host overdue',
    );
  });

  testWidgets('Room signals fit a small screen', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 300,
              child: LiveHealthRow(
                room: RoomHealth({
                  'title': 'Long room title ' * 10,
                  'samples': 10,
                  'connected': 9,
                  'host_state': 'connected',
                  'host_mic': 'publishing',
                  'mic_errors': 1,
                }),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('9/10 connected'), findsOneWidget);
    expect(find.text('Host mic · publishing'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
