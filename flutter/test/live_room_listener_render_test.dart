// ═══════════════════════════════════════════════════════════════════
// Regression: a listener must see the live room even when the ownership
// lookup fails.
//
// `_resolveAndEnter` used to `await repo.hostUserId(roomId)` *before*
// rendering. Any error there (RLS denial, offline, transient server error)
// fell through to the outer catch and blanked the room into a bare
// "Go Back" screen — the listener live-room "not rendering" defect.
//
// The lookup now runs off the render path and a failure keeps the safe
// listener default, so the room (header, stage, chat composer) still paints.
// ═══════════════════════════════════════════════════════════════════
import 'dart:async';

import 'package:ecocast/core/services/app_user.dart';
import 'package:ecocast/features/home/home_data.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';
import 'package:ecocast/features/live/live_data.dart';
import 'package:ecocast/features/live/live_host_data.dart';
import 'package:ecocast/features/live/live_reaction.dart';
import 'package:ecocast/features/live/live_room_screen.dart';
import 'package:ecocast/features/live/live_voice_service.dart';
import 'package:ecocast/features/live/creator/creator_live_room_layout.dart';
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
    this.ownerError = true,
    this.ownerId,
    this.authorizationError,
  });
  final bool ownerError;
  final String? ownerId;
  final Object? authorizationError;

  @override
  Future<String?> hostUserId(int roomId) async {
    if (ownerError) {
      throw StateError('permission denied for table live_audio_rooms');
    }
    return ownerId;
  }

  @override
  Future<void> authorizeRoomEntry(int roomId) async {
    if (authorizationError != null) throw authorizationError!;
  }

  @override
  Future<void> joinRoom(int roomId) async {}

  @override
  Future<void> leaveRoom(int roomId) async {}

  @override
  Future<void> heartbeatRoom(int roomId) async {}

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

/// Live repository double that stalls joinRoom until [completeJoin] is called,
/// reproducing the pending-membership window the room must survive.
class _PendingJoinLiveRepository implements LiveRepository {
  final Completer<void> _joinCompleter = Completer<void>();

  /// Resumes the stalled joinRoom so the room finishes entering.
  Future<void> completeJoin() async => _joinCompleter.complete();

  @override
  Future<String?> hostUserId(int roomId) async => 'someone-else';

  @override
  Future<void> authorizeRoomEntry(int roomId) async {}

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
  Future<String?> hostUserId(int roomId) async => 'someone-else';

  @override
  Future<void> authorizeRoomEntry(int roomId) async {}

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
  @override
  Stream<LiveHostState> hostStateStream(int roomId) =>
      const Stream<LiveHostState>.empty();

  @override
  Stream<SpeakerRequest> speakerRequestStream(int roomId) =>
      const Stream<SpeakerRequest>.empty();

  @override
  Stream<LiveStageStatus> stageStatusStream(int roomId) =>
      const Stream<LiveStageStatus>.empty();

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

class _PendingEndHostRepository extends _StubLiveHostRepository {
  final end = Completer<LiveHostState>();
  int endCalls = 0;

  @override
  Future<LiveHostState> endLive(int roomId) {
    endCalls++;
    return end.future;
  }
}

class _TrackingReactionRepository extends _StubReactionRepository {
  int subscriptions = 0;
  int cancellations = 0;

  @override
  Stream<List<LiveReaction>> reactionStream(int roomId) =>
      StreamController<List<LiveReaction>>(
        onListen: () => subscriptions++,
        onCancel: () => cancellations++,
      ).stream;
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
    Object? lease,
    required AppUser user,
  }) async {
    throw StateError('LiveKit connection failed');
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
  Size viewport = const Size(390, 844),
  LiveHostRepository? hostRepository,
  ReactionRepository? reactionRepository,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final comments = MockLiveCommentRepository();
  final container = ProviderContainer(
    overrides: [
      liveRepositoryProvider.overrideWithValue(repo),
      liveHostRepositoryProvider.overrideWithValue(
        hostRepository ?? _StubLiveHostRepository(),
      ),
      liveCommentRepositoryProvider.overrideWithValue(comments),
      reactionRepositoryProvider.overrideWithValue(
        reactionRepository ?? _StubReactionRepository(),
      ),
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
      child: MaterialApp(
        home: roomId == null
            ? LiveRoomScreen(room: _room())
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
  for (final viewport in [const Size(320, 480), const Size(844, 390)]) {
    testWidgets('creator controls remain accessible at $viewport', (
      tester,
    ) async {
      await _pumpRoom(
        tester,
        repo: _FakeLiveRepository(ownerError: false, ownerId: 'user-1'),
        viewport: viewport,
      );
      expect(find.byType(CreatorLiveRoomLayout), findsOneWidget);
      expect(find.text('End'), findsOneWidget);
      expect(
        tester.getRect(find.text('End')).bottom,
        lessThanOrEqualTo(viewport.height),
      );
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    });
  }

  testWidgets('creator composer stays above the keyboard in a short window', (
    tester,
  ) async {
    const viewport = Size(640, 390);
    await _pumpRoom(
      tester,
      repo: _FakeLiveRepository(ownerError: false, ownerId: 'user-1'),
      viewport: viewport,
    );
    await tester.tap(find.text('Comment'));
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.pump();
    final composer = find.byType(TextField).first;
    expect(
      tester.getRect(composer).bottom,
      lessThanOrEqualTo(viewport.height - 220),
    );
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets(
    'room disposal cancels subscriptions without a disposed WidgetRef',
    (tester) async {
      final reactions = _TrackingReactionRepository();
      await _pumpRoom(
        tester,
        repo: _FakeLiveRepository(ownerError: false, ownerId: 'someone-else'),
        reactionRepository: reactions,
      );
      expect(reactions.subscriptions, 1);
      await _unmount(tester);
      expect(reactions.cancellations, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'host ending is single-flight and a failed room close keeps the room usable',
    (tester) async {
      final host = _PendingEndHostRepository();
      await _pumpRoom(
        tester,
        repo: _FakeLiveRepository(ownerError: false, ownerId: 'user-1'),
        hostRepository: host,
      );
      final layout = tester.widget<CreatorLiveRoomLayout>(
        find.byType(CreatorLiveRoomLayout),
      );
      final firstEnd = layout.onEndRequest();
      final secondEnd = layout.onEndRequest();
      await tester.pump();
      expect(host.endCalls, 1);
      expect(
        find.text('Ending live room and saving recording…'),
        findsOneWidget,
      );
      host.end.completeError(StateError('offline'));
      await Future.wait([firstEnd, secondEnd]);
      await tester.pump();
      expect(find.text('Ending live room and saving recording…'), findsNothing);
      expect(find.byType(CreatorLiveRoomLayout), findsOneWidget);
      expect(
        find.text(
          'Could not confirm the room ended. Check your connection and retry.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    },
  );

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

  testWidgets('listener room stays visible when live audio cannot connect', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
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
      find.text('Live audio is unavailable. The room is still open.'),
      findsOneWidget,
    );
    expect(find.text('Retry audio'), findsOneWidget);
    expect(find.text('Could not join this live room'), findsNothing);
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
