import 'dart:async';

import 'package:ecocast/core/router/app_routes.dart';
import 'package:ecocast/data/ecocast.dart' show playEpisode;
import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:ecocast/features/podcast/podcast_data.dart';
import 'package:ecocast/screens/player_screen.dart' show PlayerRouteArgs;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _podcast = Podcast(
  id: 4, title: 'Conversations', creator: 'Host',
  creatorAvatar: '', cover: '', duration: '', category: 'Talk',
  plays: '0', isLive: false, episodes: 1, description: 'Stories',
);
const _episode = Episode(
  id: 18, number: 1, title: 'Our first episode',
  duration: '20 min', date: '', plays: '0',
  audioUrl: 'https://example.test/audio.mp3',
);

late Completer<void> _playbackReady;

class _SlowPlayerNotifier extends PlayerNotifier {
  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> start(Podcast podcast, Episode episode) async {
    state = PlayerState(podcast: podcast, episode: episode);
    await _playbackReady.future;
  }
}

void main() {
  testWidgets('episode tap opens full player before slow audio loads', (tester) async {
    _playbackReady = Completer<void>();
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Consumer(
          builder: (context, ref, _) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => playEpisode(context, ref, _podcast, _episode),
                child: const Text('Play episode'),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.player,
        builder: (context, state) {
          final args = state.extra as PlayerRouteArgs;
          return Scaffold(body: Center(
            child: Text('Full player: ${args.episode.title}'),
          ));
        },
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [playerProvider.overrideWith(_SlowPlayerNotifier.new)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.tap(find.text('Play episode'));
    await tester.pumpAndSettle();
    expect(find.text('Full player: Our first episode'), findsOneWidget);
    expect(_playbackReady.isCompleted, isFalse,
      reason: 'Player navigation must not wait for streaming/entitlements.');
    _playbackReady.complete();
    await tester.pump();
  });
}
