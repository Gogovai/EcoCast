import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../features/home/widgets/mini_player.dart';
import '../features/player/player_provider.dart';
import '../responsive/responsive.dart';
import '../widgets/bottom_nav_bar.dart';
import 'charts_screen.dart';
import 'discover_screen.dart';
import 'feed_screen.dart';
import 'library_screen.dart';

/// Tab index provider for the MainShell IndexedStack.
/// Callers switch tabs by updating this provider instead of using GoRouter.
class _MainShellTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void switchTo(int index) => state = index;
}

final mainShellTabProvider =
    NotifierProvider<_MainShellTabNotifier, int>(_MainShellTabNotifier.new);

/// Root shell for the five primary destinations with persistent playback.
///
/// Bottom nav items:
///   0 = Discover, 1 = Charts, 2 = Go Live (navigates to route), 3 = Feed, 4 = My Library
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  /// Only the tabs that live inside the IndexedStack.
  /// Go Live (nav index 2) navigates to /live instead.
  late final List<Widget> _pages = [
    const DiscoverScreen(),
    const ChartsScreen(),
    const FeedScreen(),
    const LibraryScreen(),
  ];

  /// Maps a nav-bar index to the _pages index.
  /// Returns -1 for tabs that navigate instead of showing a page.
  int _navToPage(int navIndex) {
    if (navIndex < 2) return navIndex; // 0→0, 1→1
    if (navIndex == 2) return -1; // Go Live → route
    return navIndex - 1; // 3→2, 4→3
  }

  @override
  Widget build(BuildContext context) {
    final tabIndex = ref.watch(mainShellTabProvider);
    final player = ref.watch(playerProvider);
    final showMiniPlayer = player.episode != null;
    final pageIndex = _navToPage(tabIndex);

    return Scaffold(
      body: ResponsiveFrame(
        child: Stack(
          fit: StackFit.expand,
          children: [
            IndexedStack(
              index: pageIndex >= 0 ? pageIndex : 0,
              children: _pages,
            ),
            if (showMiniPlayer)
              Positioned(
                left: 0,
                right: 0,
                bottom: 4,
                child: Align(
                  alignment: Alignment.center,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppResponsive.maxMiniPlayerWidth,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: MiniPlayer(
                        onOpen: () => context.push(AppRoutes.player),
                        onClose: () =>
                            ref.read(playerProvider.notifier).stop(),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: tabIndex,
        onSelect: (i) {
          if (tabIndex == i) return;
          if (_navToPage(i) == -1) {
            context.push(AppRoutes.live);
            return;
          }
          ref.read(mainShellTabProvider.notifier).switchTo(i);
        },
      ),
    );
  }
}
