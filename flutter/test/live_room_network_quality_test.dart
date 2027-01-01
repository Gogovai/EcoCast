import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/live/live_data.dart';

void main() {
  group('LiveRoomStats network quality', () {
    test('unknown is the default when no LiveKit measurement exists', () {
      final stats = LiveRoomStats(
        listeners: 0,
        peakListeners: 0,
        online: 1,
        startedAt: DateTime.utc(2027, 1, 1),
        network: NetworkQuality.unknown,
        hostSpeaking: false,
        speakers: [],
      );

      expect(stats.network, NetworkQuality.unknown);
    });

    test('copyWith updates the network measurement without changing counts', () {
      final stats = LiveRoomStats(
        listeners: 4,
        peakListeners: 8,
        online: 5,
        startedAt: DateTime.utc(2027, 1, 1),
        network: NetworkQuality.unknown,
        hostSpeaking: true,
        speakers: [],
      );

      final updated = stats.copyWith(network: NetworkQuality.poor);

      expect(updated.network, NetworkQuality.poor);
      expect(updated.listeners, 4);
      expect(updated.peakListeners, 8);
      expect(updated.online, 5);
      expect(updated.hostSpeaking, isTrue);
    });
  });

  group('Live participant presence freshness', () {
    test('only counts online members with a recent heartbeat', () {
      final now = DateTime.utc(2027, 1, 1, 12);
      final ids = freshLivePresenceIds(
        [
          {
            'UserId': 'fresh',
            'Status': 'online',
            'LastSeen': '2027-01-01T11:59:00Z',
          },
          {
            'UserId': 'stale',
            'Status': 'online',
            'LastSeen': '2027-01-01T11:57:00Z',
          },
          {
            'UserId': 'offline',
            'Status': 'offline',
            'LastSeen': '2027-01-01T11:59:30Z',
          },
          {
            'UserId': 'missing-time',
            'Status': 'online',
            'LastSeen': null,
          },
        ],
        now: now,
      );

      expect(ids, {'fresh'});
    });

    test('keeps a heartbeat exactly at the 150-second freshness boundary', () {
      final now = DateTime.utc(2027, 1, 1, 12);
      final ids = freshLivePresenceIds(
        [
          {
            'UserId': 'boundary',
            'Status': 'online',
            'LastSeen': '2027-01-01T11:57:30Z',
          },
        ],
        now: now,
      );

      expect(ids, {'boundary'});
    });
  });

}
