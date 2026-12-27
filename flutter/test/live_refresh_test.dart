import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/repositories/live_refresh.dart';

void main() {
  test('room counters cannot trigger a catalog fetch storm', () {
    final changes = RoomChanges.catalog();
    final room = <String, dynamic>{'Id': 'a', 'Status': 'live'};
    expect(changes.changed(room), isTrue);
    for (var n = 0; n < 2000; n++) {
      expect(
        changes.changed({...room, 'ReactionCount': n, 'LastHeartbeatAt': n}),
        isFalse,
      );
    }
    expect(changes.changed({...room, 'Id': 'b'}), isTrue);
    expect(changes.changed({...room, 'Status': 'ended'}), isTrue);
  });
  testWidgets('bursts coalesce and closing cancels pending reads', (
    tester,
  ) async {
    var reads = 0;
    final gate = Completer<void>();
    final refresh = RoomRefresh(() async {
      reads++;
      await gate.future;
    });
    final pending = refresh.run();
    for (var n = 0; n < 500; n++) {
      refresh.schedule();
    }
    await tester.pump(const Duration(seconds: 2));
    expect(reads, 1);
    gate.complete();
    await pending;
    await tester.pump(const Duration(milliseconds: 510));
    expect(reads, 2);
    refresh.schedule();
    refresh.dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(reads, 2);
  });
}
