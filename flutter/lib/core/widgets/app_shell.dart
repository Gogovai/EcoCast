import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../router/app_routes.dart';
import '../../features/player/player_provider.dart';
import '../../features/home/widgets/mini_player.dart';
import '../constants/app_constants.dart';
import 'floating_nav.dart';
import 'shell_scope.dart';

/// Hosts the five main tabs (Home, Discover, Live, Library, Profile).
///
/// Mirrors the React shell (`src/App.tsx`): the content fills the screen and
/// the liquid-glass [FloatingNav] floats above it at the bottom, letting
/// content scroll behind the blurred pill.
///
/// The Apple Music–style mini player also lives here (not per-tab): it docks
/// above the floating nav, persists across every tab, stays visible while
/// the in-place search surface is open, and hides only when nothing is
/// playing.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = navigationShell.currentIndex;
    final player = ref.watch(playerProvider);
    final showMiniPlayer = player.podcast != null;

    return Scaffold(
      body: ShellScope(
        currentIndex: index,
        child: FocusTraversalGroup(
          child: Stack(
            children: [
              // Tab content (kept alive per branch by the IndexedStack).
              Positioned.fill(child: navigationShell),

              // Audiomack-style full-width mini player bar — docked flush
              // above the flat nav, global across tabs and the in-place
              // search surface.
              if (showMiniPlayer)
                Positioned(
                  left: 0,
                  right: 0,
                  // Sits directly on top of the flat Audiomack bar (56px
                  // tall) with no gap, mirroring the app's static chrome.
                  bottom: MediaQuery.paddingOf(context).bottom + FloatingNav.barHeight,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppConstants.phoneShellMaxWidth,
                      ),
                      child: MiniPlayer(
                        onOpen: () => context.push(AppRoutes.player),
                        onClose: () =>
                            ref.read(playerProvider.notifier).stop(),
                      ),
                    ),
                  ),
                ),

              // Floating glass pill (React zIndex 50).
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: FloatingNav(
                  currentIndex: index,
                  onSelect: (i) => navigationShell.goBranch(
                    i,
                    initialLocation: i == index,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
