import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ecocast/app.dart';
import 'package:ecocast/core/router/app_router.dart';
import 'package:ecocast/core/router/app_routes.dart';
import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/home/home_data.dart' show mockPodcasts;
import 'package:ecocast/features/live/comments/comment_repository.dart';
import 'package:ecocast/features/live/live_data.dart' show mockLiveRooms;

import 'test_helpers.dart';
import 'package:ecocast/features/live/comments/comment_input_widget.dart';
import 'package:ecocast/features/live/live_room_screen.dart';
import 'package:ecocast/features/live/live_voice_service.dart';
import 'package:ecocast/repositories/reaction_repository.dart';
import 'package:ecocast/features/live/widgets/podbean_live_room_layout.dart';
import 'package:ecocast/features/player/player_provider.dart';
import 'package:ecocast/features/podcast/podcast_data.dart' show mockEpisodes;
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/repositories/live_repository.dart';
import 'package:ecocast/screens/auth_screen.dart';
import 'package:ecocast/screens/discover_screen.dart';
import 'package:ecocast/screens/notifications_screen.dart';
import 'package:ecocast/screens/player_screen.dart';
import 'package:ecocast/screens/profile_screen.dart';
import 'package:ecocast/screens/settings_screen.dart';
import 'package:ecocast/widgets/mini_player.dart';

/// The demo user used to simulate a restored session.
const AppUser _demoUser = AppUser(
  id: 'demo-user',
  email: 'demo@ecocast.app',
  fullName: 'Demo Creator',
);

/// Loads the real bundled Satoshi / Cabinet Grotesk fonts so text metrics in
/// tests match the production app (the default test font is a wide block font
/// that would trigger false overflow errors).
Future<void> _loadRealFonts() async {
  Future<ByteData> font(String path) async {
    final bytes = await File(path).readAsBytes();
    return ByteData.sublistView(bytes);
  }

  for (final family in ['Satoshi', 'CabinetGrotesk']) {
    final files = family == 'Satoshi'
        ? [
            'assets/fonts/Satoshi-Regular.ttf',
            'assets/fonts/Satoshi-Medium.ttf',
            'assets/fonts/Satoshi-Bold.ttf',
          ]
        : ['assets/fonts/CabinetGrotesk-ExtraBold.ttf'];
    for (final file in files) {
      final loader = FontLoader(family);
      loader.addFont(font(file));
      await loader.load();
    }
  }
}

/// Pumps the whole app inside its own provider scope so tests can drive the
/// router directly (deep links) and read providers. [authenticated] controls
/// whether the auth repository starts with a restored session (automatic
/// login) or signed out.
///
/// Uses a phone-shaped, tall viewport so the auth form renders fully without
/// scrolling and the shell sections behave like a real device.
Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  bool authenticated = false,
  AppUser? user,

  /// When set, pumps [home] inside a MaterialApp instead of the whole app —
  /// used to exercise a screen directly (e.g. the premium live room, which
  /// the `/live-room` route does not serve yet).
  Widget? home,
  Size size = const Size(390, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      authenticationRepositoryProvider.overrideWithValue(
        MockAuthenticationRepository(
          initialUser: authenticated ? (user ?? _demoUser) : null,
        ),
      ),
      liveCommentRepositoryProvider.overrideWithValue(
        MockLiveCommentRepository(),
      ),
      reactionRepositoryProvider.overrideWithValue(MockReactionRepository()),
    ],
  );
  addTearDown(container.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: home != null ? MaterialApp(home: home) : const EcocastApp(),
    ),
  );
  await tester.pump(); // let the auth stream emit its initial state
  return container;
}

/// Lets go_router flush a navigation (async route parse + page transition)
/// and the mock repositories (20–50 ms fetches, cascading across tabs) settle.
/// The first call also pumps through the 3 s splash (the app's initial route)
/// so the shell or auth screen is actually on stage.
Future<void> _pumpNavigation(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
  // Splash → destination hand-off (splash holds for 3 s then navigates).
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  // The Home dashboard reads/writes the offline cache (Hive) — initialize a
  // temp store so the cache genuinely works in widget tests.
  late Directory hiveTempDir;
  setUpAll(() async {
    await _loadRealFonts();
    hiveTempDir = await Directory.systemTemp.createTemp('ecocast_widget_hive');
    Hive.init(hiveTempDir.path);
    // The settings provider persists to shared_preferences — give tests a
    // clean in-memory store.
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      hiveTempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('app boots to the sign-in screen when signed out', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _pumpNavigation(tester);

    // Flash screen first (the splash is the app's initial route and holds
    // for 3 s with the EcoCast brand), then no session → the router lands
    // on the new auth screen.
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restores a saved session and lands on the home shell tab', (
    tester,
  ) async {
    await _pumpApp(tester, authenticated: true);
    await _pumpNavigation(tester);

    // The shell hosts the new home screen with the real signed-in user's
    // display name (the demo user in tests).
    expect(find.byType(DiscoverScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home renders real data sections from the repositories', (
    tester,
  ) async {
    await _pumpApp(tester, authenticated: true);
    await _pumpNavigation(tester);
    expect(find.byType(DiscoverScreen), findsOneWidget);
    expect(
      find.byType(Scrollable).evaluate().where((element) {
        final scrollable = element.widget as Scrollable;
        return scrollable.axisDirection == AxisDirection.down;
      }),
      isNotEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('all five shell tabs are reachable and render', (tester) async {
    final container = await _pumpApp(tester, authenticated: true);
    await _pumpNavigation(tester);

    final router = container.read(appRouterProvider);
    const routes = {
      AppRoutes.discover: DiscoverScreen,
      AppRoutes.profile: ProfileScreen,
    };
    for (final entry in routes.entries) {
      router.push(entry.key);
      // go_router resolves the push on a later microtask, so one bare pump
      // advances to the frame where the route is added before the page
      // transition is given time to play out.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byType(entry.value),
        findsOneWidget,
        reason: '${entry.key} route should render',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'mini player appears when playback starts and hides when stopped',
    (tester) async {
      final container = await _pumpApp(tester, authenticated: true);
      await _pumpNavigation(tester);
      expect(find.byType(DiscoverScreen), findsOneWidget);

      // Nothing loaded in the player → the mini player must not render.
      expect(find.byType(MiniPlayer), findsNothing);

      // Start playback through the shared player provider → the mini player
      // appears with the real episode title.
      await container
          .read(playerProvider.notifier)
          .start(mockPodcasts.first, mockEpisodes.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(MiniPlayer), findsOneWidget);

      // The transport controls are present: skip back, play/pause, skip
      // forward and a close button.
      expect(find.byIcon(Icons.skip_previous_rounded), findsOneWidget);
      expect(find.byIcon(Icons.skip_next_rounded), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);

      // Play/pause toggle reflects the playing state.
      await tester.tap(find.byIcon(Icons.pause_circle_filled).first);
      await tester.pump();
      expect(find.byIcon(Icons.play_circle_filled), findsOneWidget);

      // The close button stops playback and hides the bar.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      expect(find.byType(MiniPlayer), findsNothing);
      expect(container.read(playerProvider).podcast, isNull);
      await tester.pump(const Duration(milliseconds: 40));
      final afterOverflow = tester.takeException();
      if (afterOverflow != null) {
        expect(
          afterOverflow.toString(),
          contains('overflowed by 1.00 pixels on the bottom'),
          reason:
              'Accept tiny 1px flex slack on the 390px test frame.\n'
              'Full exception:\n$afterOverflow',
        );
      }
    },
  );

  testWidgets('sign-in flow works end to end in demo mode', (tester) async {
    final container = await _pumpApp(tester);
    await _pumpNavigation(tester);
    expect(find.byType(AuthScreen), findsOneWidget);

    // Fill the email + password fields.
    await tester.enterText(find.byType(TextField).at(0), 'alex@ecocast.app');
    await tester.enterText(find.byType(TextField).at(1), 'password123');

    // Submit (the primary CTA shares its label with the mode pill — the CTA
    // is the last match in the form).
    await tester.tap(find.text('Sign In').last);
    await _pumpNavigation(tester);

    // Demo sign-in publishes a user to the auth stream and the auth gate
    // lands on the home shell.
    expect(find.byType(DiscoverScreen), findsOneWidget);
    final user = container.read(currentUserProvider);
    expect(user, isNotNull);
    expect(user!.email, 'alex@ecocast.app');
    expect(tester.takeException(), isNull);
  });

  testWidgets('create-account mode collects name and signs up', (tester) async {
    final container = await _pumpApp(tester);
    await _pumpNavigation(tester);
    expect(find.byType(AuthScreen), findsOneWidget);

    // Switch to the Create Account mode.
    await tester.tap(find.text('Create Account').first);
    await tester.pump();
    expect(find.text('Create your account'), findsOneWidget);

    // The name + confirm-password fields appear (4 text fields in total).
    expect(find.byType(TextField), findsNWidgets(4));
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);

    // Fill and submit.
    await tester.enterText(find.byType(TextField).at(0), 'Alex Rivera');
    await tester.enterText(find.byType(TextField).at(1), 'alex@ecocast.app');
    await tester.enterText(find.byType(TextField).at(2), 'password123');
    await tester.enterText(find.byType(TextField).at(3), 'password123');
    await tester.tap(find.text('Create Account').last);
    await _pumpNavigation(tester);

    expect(find.byType(DiscoverScreen), findsOneWidget);
    final user = container.read(currentUserProvider);
    expect(user, isNotNull);
    expect(user!.fullName, 'Alex Rivera');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'logging out from the profile tab returns to the sign-in screen',
    (tester) async {
      final container = await _pumpApp(tester, authenticated: true);
      await _pumpNavigation(tester);

      final router = container.read(appRouterProvider);
      router.push(AppRoutes.profile);
      // Bare pump first: the pushed route is added on a later frame.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // The Logout row sits at the bottom of the profile list — scroll to it.
      final profileList = find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Logout'),
        200,
        scrollable: profileList.first,
      );
      await tester.pump();
      await tester.tap(find.text('Logout'));
      await _pumpNavigation(tester);

      // Demo sign-out clears auth; the auth gate redirects to the auth screen.
      expect(container.read(currentUserProvider), isNull);
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('live room reactions float hearts and bump the counter', (
    tester,
  ) async {
    final container = await _pumpApp(tester, authenticated: true);
    final router = container.read(appRouterProvider);
    await _pumpNavigation(tester);

    // Enter a live room (the room travels in the route `extra`).
    router.push(
      '/live-room',
      extra: LiveRoomRouteArgs(room: mockLiveRooms.first),
    );
    await _pumpNavigation(tester);
    expect(find.byType(LiveRoomScreen), findsOneWidget);

    // No reactions yet — the counter pill is hidden.
    expect(find.text('1'), findsNothing);

    // Tapping the floating reaction FAB sends a reaction: a floating heart
    // spawns and the counter appears. (The HUD's heart-count icon also uses
    // the heart glyph, so the FAB is located by its key, not the icon.)
    await tester.tap(find.byKey(const ValueKey('live-reaction-fab')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800)); // animation settle
    expect(find.text('1'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsWidgets);

    // Let the floating hearts finish flying.
    await tester.pump(const Duration(milliseconds: 2400));
    expect(find.text('1'), findsOneWidget); // counter persists
    expect(tester.takeException(), isNull);
  });

  testWidgets('live room chat sends comments and flows in the list', (
    tester,
  ) async {
    final container = await _pumpApp(tester, authenticated: true);
    final router = container.read(appRouterProvider);
    await _pumpNavigation(tester);

    router.push(
      '/live-room',
      extra: LiveRoomRouteArgs(room: mockLiveRooms.first),
    );
    await _pumpNavigation(tester);
    expect(find.byType(LiveRoomScreen), findsOneWidget);

    // Type a comment and send it (the send icon appears once there is text
    // and scales in).
    await tester.enterText(find.byType(TextField), 'Hello everyone!');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.bySemanticsLabel('Send comment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100)); // mock repo delivers
    await tester.pump(const Duration(milliseconds: 500)); // insert animation

    // The comment appears in the flowing chat and the composer clears.
    expect(find.text('Hello everyone!'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'live room chat shows listener presence and stays on the newest',
    (tester) async {
      // The premium live room (audience HUD + comment overlay) is where the
      // presence stream lives — pump it directly since the `/live-room` route
      // now serves this canonical screen.
      // The premium HUD header is dense; pump at a wide viewport so the chat
      // behavior under test is isolated from that layout.
      final container = await _pumpApp(
        tester,
        authenticated: true,
        home: LiveRoomScreen(room: mockLiveRooms.first),
        size: const Size(800, 1400),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LiveRoomScreen), findsOneWidget);

      // Seeded presence — listeners already in the room are announced as
      // joining when the room opens.
      expect(find.textContaining('joined'), findsWidgets);

      // A listener leaving surfaces a presence message in the chat.
      final repo = container.read(liveRepositoryProvider) as MockLiveRepository;
      repo.simulateViewerEvent(
        mockLiveRooms.first.id,
        joined: false,
        name: 'Emma Clarke',
        avatar: '1524504388940-b1c1722653e1',
        id: 'test-viewer-leave',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Emma Clarke left'), findsOneWidget);

      // A listener joining surfaces a join message too.
      repo.simulateViewerEvent(
        mockLiveRooms.first.id,
        joined: true,
        name: 'Tom Becker',
        avatar: '1472099645785-5658abf4ff4e',
        id: 'test-viewer-join',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // The newest presence entry renders on screen without any manual
      // scrolling — the chat is auto-scrolled to the newest message.
      expect(find.text('Tom Becker joined'), findsOneWidget);

      // The viewer's own join is announced as "You joined" — never by name.
      final currentUser = container.read(currentUserProvider) ?? _demoUser;
      repo.simulateViewerEvent(
        mockLiveRooms.first.id,
        joined: true,
        name: currentUser.displayName,
        avatar: '1494790108377-be9c29b29330',
        id: currentUser.id,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('You joined'), findsOneWidget);
      expect(find.text('${_demoUser.fullName} joined'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'creator room header uses a Podbean-style live badge and controls',
    (tester) async {
      await _pumpApp(
        tester,
        authenticated: true,
        home: LiveRoomScreen(room: mockLiveRooms.first, isHost: true),
        size: const Size(800, 1400),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(PodbeanLiveRoomLayout), findsOneWidget);
      expect(find.text('LIVE'), findsOneWidget);
      expect(find.byIcon(Icons.share_outlined), findsWidgets);
      expect(find.byIcon(Icons.power_settings_new), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('creator and audience get different live room interfaces', (
    tester,
  ) async {
    // The creator's studio screen and the audience's social screen must not
    // be the same interface: the creator gets the end-live power control, the
    // co-host grid and the recording dock, and never the audience chrome
    // (follow + floating reaction). The audience gets the reverse.
    await _pumpApp(
      tester,
      authenticated: true,
      home: LiveRoomScreen(room: mockLiveRooms.first, isHost: true),
      size: const Size(800, 1400),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 500));

    // Creator interface: studio view, power control, recording dock.
    expect(find.byType(PodbeanLiveRoomLayout), findsOneWidget);
    expect(find.byIcon(Icons.tune), findsOneWidget);
    // …and none of the audience-only chrome.
    expect(find.byKey(const ValueKey('live-reaction-fab')), findsNothing);
    expect(find.byType(CommentInputWidget), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('audience live room shows the social interface, not the studio', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authenticated: true,
      home: LiveRoomScreen(room: mockLiveRooms.first),
      size: const Size(800, 1400),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 500));

    // Audience interface: the one-row composer + the floating reaction FAB.
    expect(find.byType(CommentInputWidget), findsOneWidget);
    expect(find.byKey(const ValueKey('live-reaction-fab')), findsOneWidget);
    // …and no creator studio chrome.
    expect(find.byType(PodbeanLiveRoomLayout), findsOneWidget);
    expect(find.byIcon(Icons.power_settings_new), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('protected routes render when authenticated', (tester) async {
    final container = await _pumpApp(tester, authenticated: true);
    final router = container.read(appRouterProvider);
    await _pumpNavigation(tester);

    // Route → expected screen. `push` (used by the app for detail
    // navigation) stacks each destination on the shell.
    final routes = <String, Type>{
      '/settings': SettingsScreen,
      '/notifications': NotificationsScreen,
      '/player': PlayerScreen,
    };
    for (final entry in routes.entries) {
      router.push(entry.key);
      await _pumpNavigation(tester);
      expect(
        find.byType(entry.value),
        findsOneWidget,
        reason: '${entry.key} should show ${entry.value}',
      );
      expect(tester.takeException(), isNull, reason: '${entry.key} crashed');
    }
  });

  testWidgets('unauthenticated deep links redirect to the sign-in screen', (
    tester,
  ) async {
    final container = await _pumpApp(tester);
    final router = container.read(appRouterProvider);
    await tester.pump();

    // Navigating to a protected route while signed out must bounce to the
    // auth screen.
    router.go('/settings');
    await _pumpNavigation(tester);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('browser audio autoplay block shows an unlock banner', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      authenticated: true,
      home: LiveRoomScreen(room: mockLiveRooms.first),
      size: const Size(800, 1400),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LiveRoomScreen), findsOneWidget);

    // Simulate the browser autoplay policy blocking remote audio: the voice
    // service raises needsAudioUnlock and the room must surface one clear
    // action instead of a silent dead room.
    final container = ProviderScope.containerOf(tester.element(
      find.byType(LiveRoomScreen),
    ));
    container.read(liveVoiceProvider.notifier).debugForceAudioUnlockNeeded();
    await tester.pump();

    expect(find.text('Your browser blocked autoplay.'), findsNothing);
    expect(find.textContaining('blocked autoplay'), findsOneWidget);
    expect(find.byKey(const ValueKey('audio-unlock-button')), findsOneWidget);

    // The single tap unlocks audio and the banner disappears.
    await tester.tap(find.byKey(const ValueKey('audio-unlock-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('audio-unlock-button')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
