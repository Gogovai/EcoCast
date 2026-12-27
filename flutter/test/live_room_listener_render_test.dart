import 'package:go_router/go_router.dart';
import 'package:ecocast/core/router/app_transitions.dart';
import 'package:ecocast/features/live/creator/creator_live_room_layout.dart';
import 'package:ecocast/features/live/bible/scripture_broadcast_provider.dart';
import 'package:ecocast/features/live/widgets/floating_reactions_layer.dart';
import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:ecocast/core/widgets/platform_icon.dart';
import 'package:ecocast/core/widgets/creator_check.dart';
import 'package:flutter/services.dart';

import 'dart:async';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/core/widgets/avatar.dart';
import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';
import 'package:ecocast/features/live/live_data.dart';
import 'package:ecocast/features/live/live_host_data.dart';
import 'package:ecocast/features/live/live_reaction.dart';
import 'package:ecocast/features/live/live_room_screen.dart';
import 'package:ecocast/features/live/live_voice_service.dart';
import 'package:ecocast/repositories/authentication_repository.dart';
import 'package:ecocast/repositories/gift_repository.dart';
import 'package:ecocast/repositories/live_host_repository.dart';
import 'package:ecocast/repositories/live_repository.dart';
import 'package:ecocast/repositories/reaction_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

/// Live repository double. [ownerError] reproduces a failed ownership lookup;
/// [ownerId] lets a test assert the non-owner path.
class _FakeLiveRepository implements LiveRepository {
  _FakeLiveRepository({
    this.status,
    this.ownerError = true,
    this.ownerId,
    this.authorizationError,
    this.stats,
  });
  final Stream<String?>? status;
  final bool ownerError;
  final String? ownerId;
  final Object? authorizationError;
  final LiveRoomStats? stats;

  @override
  Future<String?> authorizeRoomEntry(int roomId) async {
    if (authorizationError != null) throw authorizationError!;
    return ownerError ? null : ownerId;
  }

  @override
  Future<void> joinRoom(int roomId) async {}

  @override
  Future<void> heartbeatRoom(int roomId) async {}

  @override
  Future<void> leaveRoom(int roomId) async {}

  @override
  Future<String?> roomUuid(int publicId) async => null;

  @override
  Future<LiveRoom> getLiveRoom(int id) async =>
      throw StateError('Live room $id not found.');

  @override
  Future<LiveRoom?> getActiveHostedRoom() async => null;

  @override
  Stream<LiveRoomStats> liveStatsStream(int roomId) {
    final roomStats = stats;
    return roomStats == null
        ? const Stream<LiveRoomStats>.empty()
        : Stream.value(roomStats);
  }

  @override
  Stream<LiveViewerEvent> liveViewerEvents(int roomId) =>
      const Stream<LiveViewerEvent>.empty();

  @override
  Stream<String?> roomStatusStream(int roomId) => status ?? const Stream<String?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Live repository double that stalls joinRoom until [completeJoin] is called,
/// reproducing the pending-membership window the room must survive.
class _PendingJoinLiveRepository implements LiveRepository {
  final Completer<void> _joinCompleter = Completer<void>();

  /// Resumes the stalled joinRoom so the room finishes entering.
  Future<void> completeJoin() async => _joinCompleter.complete();

  @override
  Future<String?> authorizeRoomEntry(int roomId) async => 'someone-else';

  @override
  Future<void> joinRoom(int roomId) async => _joinCompleter.future;

  @override
  Future<void> leaveRoom(int roomId) async {}

  @override
  Future<String?> roomUuid(int publicId) async => null;

  @override
  Future<LiveRoom> getLiveRoom(int id) async =>
      throw StateError('Live room $id not found.');

  @override
  Future<LiveRoom?> getActiveHostedRoom() async => null;

  @override
  Stream<LiveRoomStats> liveStatsStream(int roomId) =>
      const Stream<LiveRoomStats>.empty();

  @override
  Stream<LiveViewerEvent> liveViewerEvents(int roomId) =>
      const Stream<LiveViewerEvent>.empty();

  @override
  Stream<String?> roomStatusStream(int roomId) => const Stream<String?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Live repository double whose joinRoom fails, reproducing a recoverable
/// membership error that must not blank the room.
class _FailedJoinLiveRepository implements LiveRepository {
  bool failJoin = true;
  int joinAttempts = 0;

  @override
  Future<String?> authorizeRoomEntry(int roomId) async => 'someone-else';

  @override
  Future<void> joinRoom(int roomId) async {
    joinAttempts++;
    if (failJoin) throw StateError('membership rejected');
  }

  @override
  Future<void> leaveRoom(int roomId) async {}

  @override
  Future<String?> roomUuid(int publicId) async => null;

  @override
  Future<LiveRoom> getLiveRoom(int id) async =>
      throw StateError('Live room $id not found.');

  @override
  Future<LiveRoom?> getActiveHostedRoom() async => null;

  @override
  Stream<LiveRoomStats> liveStatsStream(int roomId) =>
      const Stream<LiveRoomStats>.empty();

  @override
  Stream<LiveViewerEvent> liveViewerEvents(int roomId) =>
      const Stream<LiveViewerEvent>.empty();

  @override
  Stream<String?> roomStatusStream(int roomId) => const Stream<String?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Host repository double: the room screen only needs the realtime streams
/// to open; every write path fails loud if a test ever reaches it.
class _StubLiveHostRepository implements LiveHostRepository {
  _StubLiveHostRepository({this.stage = const Stream.empty()});
  final Stream<LiveStageStatus> stage;
  int ends = 0;

  @override
  Future<void> confirmRoomEnd(int roomId) async {
    ends++;
  }

  @override
  Stream<LiveHostState> hostStateStream(int roomId) =>
      const Stream<LiveHostState>.empty();

  @override
  Stream<SpeakerRequest> speakerRequestStream(int roomId) =>
      const Stream<SpeakerRequest>.empty();

  @override
  Stream<LiveStageStatus> stageStatusStream(int roomId) =>
      stage;

  @override
  Future<List<AudienceMember>> getAudience(int roomId) async => const [];

  @override
  Future<void> cancelRequestToSpeak(int roomId) async {}

  @override
  Future<LiveRoomAnalytics> getAnalytics(int roomId) async =>
      const LiveRoomAnalytics(
        peakListeners: 0,
        totalListeners: 0,
        chatMessages: 0,
        reactions: 0,
        averageListenSeconds: 0,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The room header and stage read the room gift totals stream; with no client
/// configured the real provider throws, so the room would surface a provider
/// error rather than rendering. Stub the stream instead.
class _StubGiftRepository implements GiftRepository {
  @override
  Stream<List<GiftEvent>> giftStream(int roomId) =>
      const Stream<List<GiftEvent>>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubReactionRepository implements ReactionRepository {
  @override
  List<ReactionType> getReactionTypes() => const [];

  @override
  Stream<List<LiveReaction>> reactionStream(int roomId) =>
      const Stream<List<LiveReaction>>.empty();

  @override
  Future<void> sendReaction(int roomId, ReactionType type) async {}
}

class _FailedLiveVoiceNotifier extends LiveVoiceNotifier {
  @override
  LiveVoiceState build() =>
      const LiveVoiceState(status: LiveVoiceStatus.connected);

  @override
  Future<void> connect(
    int roomId, {
    required bool canPublish,
    bool forceReconnect = false,
    required AppUser user,
  }) async {
    throw StateError('LiveKit connection failed');
  }
}

class _InterruptedLiveVoiceNotifier extends LiveVoiceNotifier {
  bool interrupted = false;
  bool? lastPublish;
  int connectAttempts = 0;

  @override
  LiveVoiceState build() => const LiveVoiceState();

  void interrupt() {
    interrupted = true;
    state = const LiveVoiceState(
      status: LiveVoiceStatus.error,
      error: 'Offline',
    );
  }

  @override
  bool listenerTransportInterrupted(int roomId) => interrupted;

  @override
  Future<void> connect(
    int roomId, {
    required bool canPublish,
    required AppUser user,
    bool forceReconnect = false,
  }) async {
    lastPublish = canPublish;
    connectAttempts++;
    state = const LiveVoiceState(status: LiveVoiceStatus.connecting);
    await Future<void>.value();
    if (connectAttempts == 2) {
      interrupt();
      return;
    }
    interrupted = false;
    state = const LiveVoiceState(status: LiveVoiceStatus.connected);
  }
}

LiveRoom _room() => LiveRoom(
  id: 4242,
  title: 'Sunset Bible Study',
  host: Creator(
    id: 0,
    name: 'Aya Nakamura',
    handle: '@aya',
    avatar: '',
    followers: '',
    category: 'Faith',
    verified: true,
    podcasts: 3,
  ),
  category: 'Faith',
  listeners: '12',
  pinnedMessage: '',
);

Future<void> _pumpRoom(
  WidgetTester tester, {
  required LiveRepository repo,
  int? roomId,
  LiveRoom? room,
  Size viewport = const Size(390, 844),
  LiveVoiceNotifier? voice,
  GoRouter? router,
  Stream<LiveStageStatus> stage = const Stream.empty(),
  String? goldId,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final comments = MockLiveCommentRepository();
  final container = ProviderContainer(
    overrides: [
      if (goldId != null) ...[
        goldCreatorsProvider.overrideWith((ref) async => {goldId}),
        liveVerifiedProvider(goldId).overrideWith((ref) async => true),
      ],
      liveRepositoryProvider.overrideWithValue(repo),
      liveHostRepositoryProvider.overrideWithValue(_StubLiveHostRepository(stage: stage)),
      liveCommentRepositoryProvider.overrideWithValue(comments),
      reactionRepositoryProvider.overrideWithValue(_StubReactionRepository()),
      giftRepositoryProvider.overrideWithValue(_StubGiftRepository()),
      if (voice != null) liveVoiceProvider.overrideWith(() => voice),
      currentUserProvider.overrideWithValue(
        const AppUser(
          id: 'user-1',
          email: 'listener@ecocast.app',
          fullName: 'Listener One',
        ),
      ),
    ],
  );
  addTearDown(() {
    comments.dispose();
    container.dispose();
  });

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: router != null ? MaterialApp.router(routerConfig: router) : MaterialApp(
        home: roomId == null
            ? LiveRoomScreen(room: room ?? _room())
            : LiveRoomScreen(roomId: roomId),
      ),
    ),
  );
  // Let post-frame entry + realtime wiring settle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

/// Unmounts the room and flushes the autoDispose teardown timers so the test
/// ends without pending timers.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 60));
}

void main() {
  testWidgets(
    'listener tap requests haptics and launches local hearts above the button',
    (tester) async {
      final pulses = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') pulses.add(call.arguments);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _pumpRoom(
        tester,
        repo: _FakeLiveRepository(ownerError: false, ownerId: 'host-id'),
      );
      final hearts = find.descendant(
        of: find.byType(FloatingReactionsLayer),
        matching: find.byType(PlatformIcon),
      );
      expect(hearts, findsNothing);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const ValueKey('live-reaction-fab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(
        pulses.where((v) => v == 'HapticFeedbackType.lightImpact'),
        hasLength(3),
      );
      expect(hearts, findsNWidgets(3));
      await _unmount(tester);
    },
  );
  for (final creator in [false, true]) {
    for (final viewport in const [
      Size(320, 568),
      Size(390, 844),
      Size(740, 360),
      Size(768, 1024),
      Size(1280, 720),
    ]) {
      testWidgets(
        '${creator ? 'creator' : 'listener'} keeps chat visible at $viewport',
        (tester) async {
          await _pumpRoom(
            tester,
            repo: _FakeLiveRepository(
              ownerError: false,
              ownerId: creator ? 'user-1' : 'host-id',
            ),
            viewport: viewport,
          );
          final composer = find.text('Say something...');
          expect(composer, findsOneWidget);
          final surface = find.byKey(const ValueKey('live-comment-surface'));
          final idleSize = tester.getSize(surface);
          expect(idleSize.height, lessThanOrEqualTo(40));
          expect(idleSize.width, lessThanOrEqualTo(560));
          if (creator) {
            expect(find.text('Bible'), findsOneWidget);
            expect(find.text('Record'), findsOneWidget);
            expect(find.text('End'), findsOneWidget);
            final fans = tester.getRect(find.text('Top Fans'));
            final count = tester.getRect(find.byIcon(Icons.people));
            final time = tester.getRect(
              find.byKey(const ValueKey('live-elapsed-time')),
            );
            expect(count.left - fans.right, lessThan(32));
            expect(time.left, greaterThan(count.right));
            expect(time.right, greaterThan(tester.getRect(surface).right));
            final bible = tester.getRect(find.byTooltip('Bible'));
            final record = tester.getRect(find.byTooltip('Record'));
            expect(bible.size, const Size(44, 44));
            expect(bible.center.dy, closeTo(tester.getCenter(surface).dy, 1));
            expect(record.left - bible.right, 2);
            expect(
              tester.getRect(find.byTooltip('End live room')).right,
              lessThanOrEqualTo(viewport.width),
            );
          } else {
            expect(find.text('Share'), findsOneWidget);
            expect(find.text('Gift'), findsOneWidget);
            final share = find.byTooltip('Share live room');
            final gift = find.byTooltip('Send a gift');
            final shareRect = tester.getRect(share);
            final giftRect = tester.getRect(gift);
            expect(shareRect.size, const Size(44, 44));
            expect(
              shareRect.center.dy,
              closeTo(tester.getCenter(surface).dy, 1),
            );
            expect(giftRect.center.dy, shareRect.center.dy);
            expect(giftRect.left - shareRect.right, 2);
          }
          final rect = tester.getRect(composer);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(viewport.width));
          expect(rect.bottom, lessThanOrEqualTo(viewport.height));
          await tester.tap(find.byType(TextField));
          await tester.pump();
          final send = find.byKey(const ValueKey('composer-send'));
          if (creator) {
            expect(
              find.byTooltip('Bible'),
              viewport.width >= 900 ? findsOneWidget : findsNothing,
            );
            if (viewport.width >= 900) {
              expect(
                tester.getCenter(find.byTooltip('Bible')).dy,
                tester.getCenter(send).dy,
              );
            }
          }
          expect(tester.getSize(send), const Size(44, 44));
          expect(
            tester.getRect(send).left,
            greaterThan(tester.getRect(surface).right),
          );
          expect(tester.getSize(surface).height, lessThanOrEqualTo(40));
          await _unmount(tester);
        },
      );
    }
  }

  const staleAvatar = 'stale-google-avatar';
  const profileAvatar = 'current-ecocast-avatar';
  Finder avatar(String id) => find.byWidgetPredicate(
    (widget) => widget is Avatar && widget.photoId == id,
  );
  LiveRoomStats stageWithHost(String avatarUrl) => LiveRoomStats(
    listeners: 1,
    peakListeners: 1,
    online: 2,
    startedAt: DateTime.utc(2026),
    network: NetworkQuality.good,
    hostSpeaking: false,
    speakers: [
      LiveSpeaker(id: 'host-id', name: 'Aya', avatar: avatarUrl, isHost: true),
    ],
  );

  for (final host in [false, true]) {
    testWidgets('gold speaker on stage in host view = $host', (tester) async {
      final stats = stageWithHost(profileAvatar);
      stats.speakers.add(
        const LiveSpeaker(
          id: 'guest-id',
          name: 'Apostle Kobby Chris',
          avatar: '',
          isHost: false,
        ),
      );
      await _pumpRoom(
        tester,
        repo: _FakeLiveRepository(
          ownerError: false,
          ownerId: host ? 'user-1' : 'host-id',
          stats: stats,
        ),
        goldId: 'guest-id',
        viewport: const Size(320, 568),
      );
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (w) => w is CreatorCheck && w.userId == 'guest-id',
        ),
        findsWidgets,
      );
      final container = ProviderScope.containerOf(tester.element(find.byType(LiveRoomScreen)), listen: false);
      container.read(scriptureBroadcastProvider.notifier).applySharedPayload({
        'book': 'Matthew', 'chapter': 3, 'verseStart': 4, 'verseEnd': 4,
        'version': 'KJV', 'fullText': 'Shared stage verse',
      });
      await tester.pump();
      final verse = find.textContaining('Shared stage verse');
      expect(verse.hitTestable(), findsOneWidget);
      final badge = find.byWidgetPredicate((w) => w is CreatorCheck && w.userId == 'guest-id');
      expect(tester.getTopLeft(verse).dy, greaterThan(tester.getTopLeft(badge.first).dy));
      tester.view.physicalSize = const Size(1240, 535);
      await tester.pump();
      await tester.pump();
      expect(verse.hitTestable(), findsOneWidget);
      expect(badge.hitTestable(), findsWidgets);
      expect(tester.getTopLeft(verse).dy, greaterThan(tester.getBottomLeft(badge.first).dy));
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    });
  }
  for (final (backgrounded, hostSession) in [
    (false, false), (true, false),
    (false, true), (true, true),
  ]) {
    testWidgets('remote end returns desktop session (host: $hostSession) to Live exactly once (hidden: $backgrounded)', (tester) async {
      final status = StreamController<String?>.broadcast();
      addTearDown(status.close);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('Live feed'))),
        GoRoute(path: '/room', pageBuilder: (_, s) =>
            instantPage(LiveRoomScreen(room: _room()), s.uri.toString())),
      ]);
      addTearDown(router.dispose);
      await _pumpRoom(tester, viewport: const Size(1366, 624), router: router,
          repo: _FakeLiveRepository(status: status.stream, ownerError: false, ownerId: hostSession ? 'user-1' : 'host'));
      unawaited(router.push<void>('/room'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(LiveRoomScreen), findsOneWidget);
      expect(find.byType(CreatorLiveRoomLayout), hostSession ? findsOneWidget : findsNothing);
      status.add('ended');
      status.add('ended_by_host');
      await tester.idle();
      if (backgrounded) {
        // Chrome can suspend frames while timers and room events still run.
        await tester.pump(const Duration(seconds: 5));
      }
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      expect(find.text('Live feed'), findsOneWidget);
      expect(find.text('Live ended'), backgrounded ? findsNothing : findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.text('Live ended'), findsNothing);
      await _unmount(tester);
    });
  }

  testWidgets('host ends once before a pending recording finishes', (tester) async {
    await _pumpRoom(tester, repo: _FakeLiveRepository(
      ownerError: false, ownerId: 'user-1', stats: stageWithHost(profileAvatar),
    ));
    final target = find.byType(CreatorLiveRoomLayout);
    final host = tester.widget<CreatorLiveRoomLayout>(target);
    final container = ProviderScope.containerOf(tester.element(target), listen: false);
    final repo = container.read(liveHostRepositoryProvider) as _StubLiveHostRepository;
    final pending = Completer<void>();
    host.onRecordingOperation!(pending.future);
    final end = host.onEndRequest();
    await host.onEndRequest();
    await tester.pump();
    await tester.pump();
    expect(repo.ends, 1);
    expect(find.text('Live ended'), findsOneWidget);
    expect(find.text('Retry audio'), findsNothing);
    pending.complete();
    await end;
    await _unmount(tester);
  });

  testWidgets('host header and stage refresh a stale room photo', (
    tester,
  ) async {
    await _pumpRoom(
      tester,
      repo: _FakeLiveRepository(
        ownerError: false,
        ownerId: 'user-1',
        stats: stageWithHost(profileAvatar),
      ),
      room: _room().copyWith(hostAvatar: staleAvatar),
    );
    expect(avatar(staleAvatar), findsNothing);
    expect(avatar(profileAvatar), findsAtLeastNWidgets(2));
    await _unmount(tester);
  });

  testWidgets('listener header and stage use the latest host photo', (
    tester,
  ) async {
    await _pumpRoom(
      tester,
      room: _room().copyWith(hostAvatar: staleAvatar),
      repo: _FakeLiveRepository(
        ownerError: false,
        ownerId: 'host-id',
        stats: stageWithHost(profileAvatar),
      ),
    );
    expect(avatar(staleAvatar), findsNothing);
    expect(avatar(profileAvatar), findsAtLeastNWidgets(2));
    await _unmount(tester);
  });

  testWidgets('listener room keeps controls visible in a short viewport', (
    tester,
  ) async {
    await _pumpRoom(
      tester,
      repo: _FakeLiveRepository(ownerError: false, ownerId: 'someone-else'),
      viewport: const Size(824, 402),
    );

    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(find.text('Live chat'), findsOneWidget);
    expect(find.text('Say something...'), findsOneWidget);
    expect(
      tester.getRect(find.text('Sunset Bible Study')).width,
      greaterThan(0),
    );
    expect(
      tester.getRect(find.text('Say something...')).bottom,
      lessThanOrEqualTo(402),
      reason: 'The composer must remain inside the short viewport.',
    );
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('listener room renders when the ownership lookup throws', (
    tester,
  ) async {
    await _pumpRoom(tester, repo: _FakeLiveRepository(ownerError: true));

    // The defect: this error state used to replace the whole room.
    expect(find.text('Could not join this live room'), findsNothing);
    // The room itself is on screen.
    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(find.text('Stage details are unavailable.'), findsWidgets);
    expect(find.text('Live chat'), findsOneWidget);
    expect(find.text('Say something...'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('listener room renders when the viewer is not the owner', (
    tester,
  ) async {
    await _pumpRoom(
      tester,
      repo: _FakeLiveRepository(ownerError: false, ownerId: 'someone-else'),
    );

    expect(find.text('Could not join this live room'), findsNothing);
    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('listener room renders while membership is pending', (
    tester,
  ) async {
    // A repo whose joinRoom deliberately stalls so we can assert the room
    // is visible during the pending window.
    final repo = _PendingJoinLiveRepository();

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final comments = MockLiveCommentRepository();
    final container = ProviderContainer(
      overrides: [
        liveRepositoryProvider.overrideWithValue(repo),
        liveHostRepositoryProvider.overrideWithValue(_StubLiveHostRepository()),
        liveCommentRepositoryProvider.overrideWithValue(comments),
        reactionRepositoryProvider.overrideWithValue(_StubReactionRepository()),
        giftRepositoryProvider.overrideWithValue(_StubGiftRepository()),
        currentUserProvider.overrideWithValue(
          const AppUser(
            id: 'user-1',
            email: 'listener@ecocast.app',
            fullName: 'Listener One',
          ),
        ),
      ],
    );
    addTearDown(() {
      comments.dispose();
      container.dispose();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: LiveRoomScreen(room: _room())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Room content is visible immediately, before membership completes.
    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(find.text('Live chat'), findsOneWidget);
    expect(find.text('Say something...'), findsOneWidget);
    expect(find.text('Joining the live room…'), findsOneWidget);
    expect(find.text('Could not join this live room'), findsNothing);
    expect(tester.takeException(), isNull);

    // Let membership finish.
    await repo.completeJoin();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // The joining overlay clears; the room is still visible.
    expect(find.text('Joining the live room…'), findsNothing);
    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(find.text('Live chat'), findsOneWidget);
    expect(find.text('Say something...'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('listener room stays visible when membership fails', (
    tester,
  ) async {
    final repo = _FailedJoinLiveRepository();
    await _pumpRoom(tester, repo: repo);

    // The room is visible despite the membership failure.
    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(find.text('Live chat'), findsOneWidget);
    expect(find.text('Say something...'), findsOneWidget);
    // The join failure is actionable without replacing the visible room.
    expect(
      find.text(
        'You could not join this live room. Check your access and connection, then retry.',
      ),
      findsOneWidget,
    );
    expect(find.text('Could not join this live room'), findsNothing);
    expect(repo.joinAttempts, 1);
    expect(tester.takeException(), isNull);

    repo.failJoin = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(repo.joinAttempts, 2);
    expect(
      find.text(
        'You could not join this live room. Check your access and connection, then retry.',
      ),
      findsNothing,
    );
    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('promoted speaker retries with publish after transport loss', (tester) async {
    final stage = StreamController<LiveStageStatus>();
    addTearDown(stage.close);
    final voice = _InterruptedLiveVoiceNotifier();
    await _pumpRoom(tester, repo: _FakeLiveRepository(), voice: voice, stage: stage.stream);
    stage.add(const LiveStageStatus(StageStatus.speaker));
    await tester.pump();
    await tester.pump();
    voice.interrupt();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(voice.lastPublish, isTrue);
    expect(voice.interrupted, isFalse);
    await _unmount(tester);
  });

  testWidgets('listener retries again after the first recovery fails', (
    tester,
  ) async {
    final voice = _InterruptedLiveVoiceNotifier();
    await _pumpRoom(tester, repo: _FakeLiveRepository(), voice: voice);
    expect(voice.connectAttempts, 1);

    voice.interrupt();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(voice.connectAttempts, 2);
    expect(find.text('Sunset Bible Study'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(voice.connectAttempts, 3);
    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(find.text('Retry audio'), findsNothing);
    await tester.pump(const Duration(seconds: 8));
    expect(voice.connectAttempts, 3);
    await _unmount(tester);
  });

  testWidgets('desktop room reports when live audio cannot connect', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final comments = MockLiveCommentRepository();
    final container = ProviderContainer(
      overrides: [
        liveRepositoryProvider.overrideWithValue(
          _FakeLiveRepository(ownerError: false, ownerId: 'someone-else'),
        ),
        liveHostRepositoryProvider.overrideWithValue(_StubLiveHostRepository()),
        liveCommentRepositoryProvider.overrideWithValue(comments),
        reactionRepositoryProvider.overrideWithValue(_StubReactionRepository()),
        giftRepositoryProvider.overrideWithValue(_StubGiftRepository()),
        liveVoiceProvider.overrideWith(_FailedLiveVoiceNotifier.new),
        currentUserProvider.overrideWithValue(
          const AppUser(
            id: 'user-1',
            email: 'listener@ecocast.app',
            fullName: 'Listener One',
          ),
        ),
      ],
    );
    addTearDown(() {
      comments.dispose();
      container.dispose();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: LiveRoomScreen(room: _room())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Sunset Bible Study'), findsOneWidget);
    expect(find.text('Live chat'), findsOneWidget);
    expect(find.text('Say something...'), findsOneWidget);
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Retry audio'), findsOneWidget);
    expect(find.text('Connection interrupted'), findsOneWidget);
    expect(find.text('Audio connected'), findsNothing);
    expect(find.text('Could not join this live room'), findsNothing);
    expect(tester.takeException(), isNull);

    // A shared verse must be visible without scrolling past the stage.
    tester.view.physicalSize = const Size(1240, 536);
    container.read(scriptureBroadcastProvider.notifier).applySharedPayload({
      'book': 'Matthew', 'chapter': 3, 'verseStart': 4, 'verseEnd': 4,
      'version': 'KJV', 'fullText': 'Desktop shared verse',
    });
    await tester.pump();
    expect(find.text('Desktop shared verse').hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Desktop shared verse')).dy,
        lessThan(tester.getTopLeft(find.text('Live chat')).dy));
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('an unresolvable deep link shows an actionable error state', (
    tester,
  ) async {
    // roomId route: getLiveRoom throws -> nothing to render.
    await _pumpRoom(tester, repo: _FakeLiveRepository(), roomId: 999);

    expect(find.text('Could not join this live room'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('an unauthorized listener never sees room content', (
    tester,
  ) async {
    final repo = _FakeLiveRepository(
      ownerError: false,
      authorizationError: const LiveRoomAccessException(
        'You do not have access to this live room.',
      ),
    );
    await _pumpRoom(tester, repo: repo);

    expect(find.text('Sunset Bible Study'), findsNothing);
    expect(find.text('Could not join this live room'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });
}
