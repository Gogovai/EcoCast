import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:ecocast/core/widgets/creator_check.dart';
import 'package:ecocast/features/discover/discovery_cards.dart' as cards;
import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/home/home_models.dart';
import 'package:ecocast/features/live/live_data.dart';
import 'package:ecocast/features/live/live_discovery_data.dart';
import 'package:ecocast/features/live/widgets/live_room_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _creator = Creator(
  id: 10,
  userId: 'host-id',
  name: 'Ama Creator',
  handle: '@amacreator',
  avatar: '',
  followers: '12',
  category: 'Faith',
  verified: false,
  podcasts: 2,
);

const _podcast = Podcast(
  id: 8,
  title: 'Morning Reflections',
  creatorId: 'host-id',
  creator: 'Ama Creator',
  creatorAvatar: '',
  cover: '',
  duration: '1h',
  category: 'Faith',
  plays: '15',
  isLive: false,
  episodes: 3,
  description: 'Daily thoughts on prayer and community life.',
);

Widget _wrap(Widget child) => ProviderScope(
  overrides: [
    liveVerifiedProvider('host-id').overrideWith((ref) async => true),
    goldCreatorsProvider.overrideWith((ref) async => {'host-id'}),
  ],
  child: MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(child: Center(child: child)),
    ),
  ),
);

void _expectTitleSummaryCreatorOrder(
  WidgetTester tester,
  String title,
  String summary,
  String creator,
) {
  final t = find.text(title);
  final d = find.text(summary);
  final c = find.text(creator);
  expect(t, findsOneWidget);
  expect(d, findsOneWidget);
  expect(c, findsOneWidget);
  expect(tester.getTopLeft(t).dy, lessThan(tester.getTopLeft(d).dy));
  expect(tester.getTopLeft(d).dy, lessThan(tester.getTopLeft(c).dy));
}

void main() {
  testWidgets('Live rail and grid keep the verified host inside the card', (
    tester,
  ) async {
    for (final width in [138.0, LiveRoomCardMetrics.width, 310.0]) {
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => SizedBox(
              width: width,
              height: LiveRoomCardMetrics.height(context, width),
              child: LiveRoomGridCard(
                onTap: () {},
                room: const DiscoveryRoom(
                  id: 1,
                  title: 'A long title for a live room with several lines',
                  description:
                      'An extended description that should wrap to two lines.',
                  host: _creator,
                  category: 'Technology',
                  listeners: 2,
                  duration: 'Live',
                  isVerified: true,
                  isTrending: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('A long title for a live room with several lines'), findsOneWidget);
      final card = tester.getRect(find.byType(LiveRoomCard));
      expect(
        card.contains(tester.getCenter(find.byType(CreatorCheck))),
        isTrue,
      );
      expect(
        tester.getBottomLeft(find.text('Ama Creator')).dy,
        lessThan(card.bottom),
      );
      expect(tester.takeException(), isNull);
    }
  });

  test('LiveRoom carries creator description across copies and navigation', () {
    const room = LiveRoom(
      id: 5,
      title: 'Live testimony',
      host: _creator,
      category: 'Faith',
      listeners: '12',
      pinnedMessage: '',
      description: 'A discussion on life and faith.',
    );
    expect(room.copyWith(title: 'Updated').description, room.description);

    const discover = DiscoveryRoom(
      id: 5,
      title: 'Live testimony',
      host: _creator,
      category: 'Faith',
      listeners: 12,
      duration: '5m',
      isVerified: false,
      description: 'A discussion on life and faith.',
    );
    expect(discover.toLiveRoom().description, room.description);
  });

  testWidgets('Podcast card shows real description before creator', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const cards.PodcastCard(podcast: _podcast, width: 190)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(CreatorCheck), findsOneWidget);
    _expectTitleSummaryCreatorOrder(
      tester,
      'Morning Reflections',
      'Daily thoughts on prayer and community life.',
      'Ama Creator',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Live Discover card shows room description before host', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const cards.LiveRoomCard(
          width: 190,
          room: HomeLiveRoom(
            id: 5,
            title: 'Live testimony',
            description: 'A discussion on life and faith.',
            hostId: 'host-id',
            hostName: 'Ama Creator',
            hostAvatar: '',
            category: 'Faith',
            listeners: 12,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(CreatorCheck), findsOneWidget);
    _expectTitleSummaryCreatorOrder(
      tester,
      'Live testimony',
      'A discussion on life and faith.',
      'Ama Creator',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('New episode card shows show notes before podcast/creator', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const cards.DiscoveryCard(
          coverUrl: '',
          title: 'A new chapter',
          description: 'An episode about sharing experiences.',
          creatorId: 'host-id',
          subtitle: 'Ama Creator',
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(CreatorCheck), findsOneWidget);
    _expectTitleSummaryCreatorOrder(
      tester,
      'A new chapter',
      'An episode about sharing experiences.',
      'Ama Creator',
    );
    expect(tester.takeException(), isNull);
  });
}
