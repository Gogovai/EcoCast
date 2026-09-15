import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/live/live_room_role.dart';

void main() {
  test('room owner resolves to host', () {
    expect(
      resolveLiveRoomRole(
        currentUserId: 'user-a',
        hostUserId: 'user-a',
      ),
      LiveRoomRole.host,
    );
  });

  test('different authenticated user resolves to listener', () {
    expect(
      resolveLiveRoomRole(
        currentUserId: 'user-b',
        hostUserId: 'user-a',
      ),
      LiveRoomRole.listener,
    );
  });

  test('missing authentication resolves to listener', () {
    expect(
      resolveLiveRoomRole(currentUserId: null, hostUserId: 'user-a'),
      LiveRoomRole.listener,
    );
  });
}