import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/home/widgets/mini_player.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _samplePodcast = Podcast(
  id: 12,
  title: 'A sample episode',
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
  @override
  PlayerState build() => const PlayerState(podcast: _samplePodcast);

  @override
  void stop() => state = const PlayerState();
}

void main() {
  testWidgets('X closes mini player without opening full player', (tester) async {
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
    expect(find.byKey(const Key('mini_player_close_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mini_player_close_button')));
    await tester.pump();

    expect(opened, isFalse);
    expect(find.byKey(const Key('mini_player_close_button')), findsNothing);
  });
}
