import 'dart:async';

import 'package:ecocast/features/live/live_room_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a delayed older route cannot reclaim its replacement room', () {
    final sessions = LiveRoomSessions();
    final oldLease = Object();
    final newLease = Object();
    sessions.register(oldLease);
    sessions.register(newLease);
    expect(sessions.claim(1, newLease), isTrue);
    expect(sessions.claim(1, oldLease), isFalse);
    expect(sessions.owns(1, newLease), isTrue);
  });

  test(
    'a replacement joins after the previous presence leave has settled',
    () async {
      final sessions = LiveRoomSessions();
      final oldLease = Object();
      final newLease = Object();
      final leaveGate = Completer<void>();
      final events = <String>[];
      sessions.claim(1, oldLease);
      final leave = sessions.writeMembership(1, oldLease, () async {
        events.add('leave started');
        await leaveGate.future;
        events.add('leave finished');
      });
      await Future<void>.delayed(Duration.zero);
      sessions.claim(1, newLease);
      final join = sessions.writeMembership(
        1,
        newLease,
        () async => events.add('new join'),
      );
      expect(events, ['leave started']);
      leaveGate.complete();
      await Future.wait([leave, join]);
      expect(events, ['leave started', 'leave finished', 'new join']);
    },
  );

  test('late leave and release cannot affect the replacement lease', () async {
    final sessions = LiveRoomSessions();
    final oldLease = Object();
    final newLease = Object();
    sessions.claim(1, oldLease);
    sessions.claim(1, newLease);
    var left = false;
    await sessions.writeMembership(1, oldLease, () async => left = true);
    sessions.release(1, oldLease);
    expect(left, isFalse);
    expect(sessions.owns(1, newLease), isTrue);
  });

  test(
    'a failed old operation does not block future presence writes',
    () async {
      final sessions = LiveRoomSessions();
      final lease = Object();
      sessions.claim(1, lease);
      await expectLater(
        sessions.writeMembership(
          1,
          lease,
          () async => throw StateError('offline'),
        ),
        throwsStateError,
      );
      var joined = false;
      await sessions.writeMembership(1, lease, () async => joined = true);
      expect(joined, isTrue);
    },
  );
}
