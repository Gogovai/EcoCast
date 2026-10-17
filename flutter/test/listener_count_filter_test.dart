import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/live/creator/listener_count_screen.dart';
import 'package:ecocast/features/live/live_data.dart';
import 'package:ecocast/features/live/live_host_data.dart';
import 'package:ecocast/features/live/live_host_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestLiveHostNotifier extends LiveHostNotifier {
  @override
  LiveHostPanelState build() => const LiveHostPanelState(
    audience: [
      AudienceMember(
        id: 'verified',
        name: 'Verified Listener',
        avatar: '',
        isVerified: true,
      ),
      AudienceMember(
        id: 'creator',
        name: 'Creator Listener',
        avatar: '',
        isCreator: true,
      ),
      AudienceMember(id: 'regular', name: 'Regular Listener', avatar: ''),
    ],
  );
}

const _room = LiveRoom(
  id: 42,
  title: 'A Quiet Place',
  host: Creator(
    id: 1,
    name: 'Host',
    handle: 'host',
    avatar: '',
    followers: '0',
    category: 'Faith',
    verified: false,
    podcasts: 0,
  ),
  category: 'Faith',
  listeners: '3',
  pinnedMessage: '',
);

void main() {
  testWidgets('audience roster provides a count while telemetry is unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [liveHostProvider.overrideWith(_TestLiveHostNotifier.new)],
        child: const MaterialApp(home: ListenerCountScreen(room: _room)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3 listening now'), findsOneWidget);
  });

  testWidgets('filter menu limits the roster to verified listeners', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [liveHostProvider.overrideWith(_TestLiveHostNotifier.new)],
        child: const MaterialApp(home: ListenerCountScreen(room: _room)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Verified Listener'), findsOneWidget);
    expect(find.text('Creator Listener'), findsOneWidget);
    expect(find.text('Regular Listener'), findsOneWidget);

    await tester.ensureVisible(find.text('Filter'));
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verified listeners'));
    await tester.pumpAndSettle();

    expect(find.text('Verified Listener'), findsOneWidget);
    expect(find.text('Creator Listener'), findsNothing);
    expect(find.text('Regular Listener'), findsNothing);
  });
}
