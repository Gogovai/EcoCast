import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/features/ambient/ambient_data.dart';
import 'package:ecocast/features/ambient/ambient_provider.dart';
import 'package:flutter/material.dart';

void main() {
  test(
    'sound without a stream URL remains stopped and reports unavailable',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const sound = AmbientSound(
        id: 'test',
        name: 'Test ambience',
        category: AmbientCategory.nature,
        icon: Icons.nature,
        minutes: 10,
        streamUrl: null,
      );

      await container.read(ambientProvider.notifier).play(sound);

      final state = container.read(ambientProvider);
      expect(state.sound, sound);
      expect(state.isPlaying, isFalse);
      expect(state.position, Duration.zero);
      expect(state.error, 'Test ambience is not available to play yet.');
    },
  );
}
