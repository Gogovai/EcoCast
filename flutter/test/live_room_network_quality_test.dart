import 'package:flutter_test/flutter_test.dart';

import '../lib/features/live/live_data.dart';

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
}
