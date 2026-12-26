import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/home/widgets/mini_player.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/screens/player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _samplePodcast = Podcast(
  id: 0,
  title: 'Standalone episode',
  creator: 'Creator',
  creatorAvatar: '',
  cover: '',
  duration: '3 min',
  category: 'Podcast',
  plays: '0',
  isLive: false,
  episodes: 1,
  description: '',
);

class _SamplePlayerNotifier extends PlayerNotifier {
  int nextCalls = 0;
  int seekCalls = 0;
  @override
  Future<void> nextEpisode() async {
    nextCalls++;
  }

  @override
  void skipForward() {
    seekCalls++;
  }

  @override
  PlayerState build() => const PlayerState(
    podcast: _samplePodcast,
    episode: Episode(
      number: 1,
      title: 'A sample episode',
      duration: '3 min',
      date: '',
      plays: '0',
      description: 'A description from the uploader.',
    ),
  );

  void changeNotes(String? notes) {
    state = PlayerState(
      podcast: _samplePodcast,
      episode: Episode(
        number: 2,
        title: 'Another episode',
        duration: '3 min',
        date: '',
        plays: '0',
        description: notes,
      ),
    );
  }

  @override
  void stop() => state = const PlayerState();
}

void main() {
  testWidgets('next taps advance and holds seek without opening the player', (
    tester,
  ) async {
    final notifier = _SamplePlayerNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playerProvider.overrideWith(() => notifier)],
        child: MaterialApp(
          home: Scaffold(
            body: MiniPlayer(
              onOpen: () => fail('opened'),
              onClose: () => fail('closed'),
            ),
          ),
        ),
      ),
    );
    final next = find.byIcon(Icons.skip_next_rounded);
    await tester.tap(next);
    expect(notifier.nextCalls, 1);
    expect(notifier.seekCalls, 0);
    await tester.longPress(next);
    expect(notifier.nextCalls, 1);
    expect(notifier.seekCalls, 1);
  });

  testWidgets('player orders episode title, description and creator', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playerProvider.overrideWith(_SamplePlayerNotifier.new)],
        child: const MaterialApp(home: PlayerScreen()),
      ),
    );
    final title = find.text('A sample episode');
    final notes = find.text('A description from the uploader.');
    final creator = find.text('Creator');
    expect(find.text('Standalone episode'), findsNothing);
    expect(tester.getTopLeft(title).dy, lessThan(tester.getTopLeft(notes).dy));
    expect(
      tester.getTopLeft(notes).dy,
      lessThan(tester.getTopLeft(creator).dy),
    );
  });

  testWidgets('long notes expand and missing notes leave no subtitle', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [playerProvider.overrideWith(_SamplePlayerNotifier.new)],
    );
    addTearDown(container.dispose);
    final notifier =
        container.read(playerProvider.notifier) as _SamplePlayerNotifier;
    const longNotes = 'First line\nSecond line\nThird line\nFourth line';
    notifier.changeNotes(longNotes);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: PlayerScreen()),
      ),
    );
    expect(tester.widget<Text>(find.text(longNotes)).maxLines, 3);
    await tester.ensureVisible(find.text('Read more'));
    await tester.tap(find.text('Read more'));
    await tester.pump();
    expect(tester.widget<Text>(find.text(longNotes)).maxLines, isNull);
    expect(find.text('Show less'), findsOneWidget);
    notifier.changeNotes(null);
    await tester.pump();
    expect(find.text('Standalone episode'), findsNothing);
    expect(find.text('Show less'), findsNothing);
    expect(find.text('Creator'), findsOneWidget);
  });

  testWidgets('X closes mini player without opening full player', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playerProvider.overrideWith(_SamplePlayerNotifier.new)],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => MiniPlayer(
                onOpen: () => opened = true,
                onClose: () => ref.read(playerProvider.notifier).stop(),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Standalone episode'), findsNothing);
    expect(find.text('A sample episode'), findsOneWidget);
    expect(find.byKey(const Key('mini_player_close_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mini_player_close_button')));
    await tester.pump();

    expect(opened, isFalse);
    expect(find.byKey(const Key('mini_player_close_button')), findsNothing);
  });
}
