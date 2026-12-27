@TestOn('browser')
library;

import 'package:ecocast/core/router/pending_live_link_web.dart' as pending;
import 'package:flutter_test/flutter_test.dart';

void main() {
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
