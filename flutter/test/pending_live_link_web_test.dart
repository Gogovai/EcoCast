@TestOn('browser')
library;

import 'package:ecocast/core/router/pending_live_link_web.dart' as pending;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only a matching reload can resume a room, once', () {
    String? reload(String user) => pending.takeReload(user, wasReload: () => true);
    pending.enterRoom(42, 'a');
    expect(reload('b'), isNull);
    pending.enterRoom(42, 'a');
    expect(pending.takeReload('a', wasReload: () => false), isNull);
    pending.enterRoom(42, 'a');
    pending.leaveRoom(42);
    expect(reload('a'), isNull);
    pending.enterRoom(42, 'a');
    expect(reload('a'), '/live-room/42');
    expect(pending.consumeReload(42), isTrue);
    expect(pending.consumeReload(42), isFalse);
    expect(reload('a'), isNull);
  });

  test('compact room link survives a fresh sign-in and cannot replay', () {
    const room = '/live-room/s_JaYA_5DYTCu0AICAqx___w';
    pending.remember(room);
    expect(pending.take(), room);
    expect(pending.take(), isNull);
    pending.remember('$room?redirect=https://example.org');
    expect(pending.take(), isNull);
  });

  test('shared room survives redirect and is consumed once', () {
    pending.remember('/live-room/42');
    expect(pending.take(), '/live-room/42');
    expect(pending.take(), isNull);
  });

  test('other destinations clear an earlier pending room', () {
    for (final path in ['/settings', '//example.com', '/live-room/../admin']) {
      pending.remember('/live-room/42');
      pending.remember(path);
      expect(pending.take(), isNull);
    }
  });
}
