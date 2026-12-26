import '../repositories/authentication_repository.dart';
import '../core/services/android_updates.dart';
import 'discover_shortcut_stub.dart'
    if (dart.library.js_interop) 'discover_shortcut_web.dart';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/network/notification_router.dart';
import '../core/router/app_routes.dart';
import '../core/services/fcm_service.dart';
import '../core/theme/app_colors.dart';
import '../core/widgets/shell_scope.dart';
import '../features/home/widgets/mini_player.dart';
import '../features/live/live_page.dart';
import '../features/player/player_provider.dart';
import '../responsive/responsive.dart';
import '../widgets/bottom_nav_bar.dart';
import 'discover_screen.dart';
import 'library_screen.dart';
import 'profile_screen.dart';

/// Tab index provider for the MainShell IndexedStack.
/// Callers switch tabs by updating this provider instead of using GoRouter.
class _MainShellTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void switchTo(int index) => state = index;
}

final mainShellTabProvider =
    NotifierProvider<_MainShellTabNotifier, int>(_MainShellTabNotifier.new);

/// Root shell for the four primary destinations with persistent playback.
///
/// Bottom nav items (nav index == page index):
///   0 = Discover, 1 = Live, 2 = Library, 3 = Profile
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> with WidgetsBindingObserver {
  NotificationRouter? _notificationRouter;

  /// The four tabs, in nav order. Kept alive by the [IndexedStack] so scroll
  /// position, live-room state and playback survive tab switches.
  final _visitedTabs = <int>{};
  late final List<Widget> _pages = [
    const DiscoverScreen(),
    const LivePage(),
    const LibraryScreen(),
    // Profile lives in the shell now, so its header action returns to the
    // first tab instead of popping a route that isn't on the stack.
    ProfileScreen(
      onBackToHome: () => ref.read(mainShellTabProvider.notifier).switchTo(0),
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      checkAndroidUpdate(context);
      _initNotifications();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      checkAndroidUpdate(context);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _initNotifications() {
    // Wire foreground FCM messages to in-app SnackBars.
    final fcm = ref.read(fcmServiceProvider);
    fcm.onForegroundMessage = _showForegroundNotification;

    // Wire notification taps to GoRouter navigation.
    final router = GoRouter.of(context);
    _notificationRouter = ref.read(notificationRouterProvider(router));
  }

  void _showForegroundNotification(RemoteMessage msg) {
    if (!mounted) return;
    final notification = msg.notification;
    final title = notification?.title ?? msg.data['title'] as String? ?? '';
    final body = notification?.body ?? msg.data['body'] as String? ?? '';
    if (title.isEmpty && body.isEmpty) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surface,
        content: Row(
          children: [
            const Icon(Icons.notifications_active, color: AppColors.amber, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title.isNotEmpty)
                    Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                  if (body.isNotEmpty)
                    Text(body, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
        action: SnackBarAction(label: 'Open', textColor: AppColors.amber, onPressed: () {
          _notificationRouter?.onTap(msg);
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabIndex = ref.watch(mainShellTabProvider);
    _visitedTabs.add(tabIndex);
    final discoverVisible = tabIndex == 0 &&
        ModalRoute.isCurrentOf(context) == true &&
        ref.watch(currentUserProvider.select((user) => user != null));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setShortcutVisible(discoverVisible);
    });
    final player = ref.watch(playerProvider);
    // Keep the persistent player running, but never overlay text-entry UI.
    // Scaffold can consume MediaQuery keyboard insets after resizing, so use
    // the underlying FlutterView as well.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0 ||
        View.of(context).viewInsets.bottom > 0;
    final showMiniPlayer = player.episode != null && !keyboardOpen;

    return Scaffold(
      body: ShellScope(
        currentIndex: tabIndex,
        child: ResponsiveFrame(
          child: Stack(
            fit: StackFit.expand,
            children: [
              IndexedStack(index: tabIndex, children: [
                for (var i = 0; i < _pages.length; i++)
                  if (_visitedTabs.contains(i)) _pages[i] else const SizedBox.shrink(),
              ]),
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
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: tabIndex,
        onSelect: (i) {
          if (tabIndex == i) return;
          ref.read(mainShellTabProvider.notifier).switchTo(i);
        },
      ),
    );
  }
}
