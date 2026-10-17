import 'package:ecocast/repositories/live_presence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 10, 18, 12);

  test('presence freshness excludes offline and expired rows', () {
    final users = activePresenceUserIds([
      {
        'UserId': 'recent',
        'Status': 'online',
        'LastSeen': now.subtract(const Duration(seconds: 30)).toIso8601String(),
      },
      {
        'UserId': 'stale',
        'Status': 'online',
        'LastSeen': now.subtract(const Duration(seconds: 91)).toIso8601String(),
      },
      {
        'UserId': 'offline',
        'Status': 'offline',
        'LastSeen': now.toIso8601String(),
      },
    ], now: now);

    expect(users, {'recent'});
  });

  test('connected listener count deduplicates and excludes host and stage', () {
    final presence = [
      for (final id in ['listener', 'listener', 'speaker', 'host', 'stale'])
        {
          'UserId': id,
          'Role': 'listener',
          'Status': 'online',
          'LastSeen':
              (id == 'stale' ? now.subtract(const Duration(minutes: 2)) : now)
                  .toIso8601String(),
        },
    ];
    final members = [
      {'UserId': 'speaker', 'Role': 'speaker', 'LeftAt': null},
      {'UserId': 'former-speaker', 'Role': 'speaker', 'LeftAt': now},
    ];

    expect(
      connectedListenerIds(
        presence: presence,
        members: members,
        hostId: 'host',
        now: now,
      ),
      {'listener'},
    );
  });

  test(
    'empty fresh presence remains zero instead of falling back to stale counts',
    () {
      expect(
        connectedListenerIds(
          presence: const [],
          members: const [],
          hostId: 'host',
          now: now,
        ),
        isEmpty,
      );
    },
  );
}
