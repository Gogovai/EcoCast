import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ecocast.dart';
import '../features/player/player_provider.dart';
import '../responsive/responsive.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/mini_player.dart';
import 'discover_screen.dart';
import 'library_screen.dart';
import 'live_discovery_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';

/// Root shell: hosts the five main tabs, the bottom navigation and the
/// floating mini player that sits directly above it. The mini player mirrors
/// the shared playback provider (hidden while nothing is loaded).
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _index = 0;

  late final List<Widget> _tabs = [
    const DiscoverScreen(),
    const LiveDiscoveryScreen(),
    const SearchScreen(),
    const LibraryScreen(),
    ProfileScreen(onBackToHome: () => setState(() => _index = 0)),
  ];

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final showMiniPlayer = player.episode != null;

    return Scaffold(
      body: ResponsiveFrame(
        child: Stack(
          children: [
            IndexedStack(index: _index, children: _tabs),
            if (showMiniPlayer)
              Positioned(
                left: 0,
                right: 0,
                bottom: 12,
                child: Align(
                  alignment: Alignment.center,
                  heightFactor: 1.0,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppResponsive.maxMiniPlayerWidth,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: MiniPlayer(
                        title: player.episode!.title,
                        subtitle: player.podcast?.title ?? 'EcoCast',
                        artworkUrl: artworkUrl(
                          player.podcast?.cover ?? '',
                          width: 100,
                        ),
                        progress: player.progress,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: _index,
        onSelect: (i) => setState(() => _index = i),
      ),
    );
  }
}
