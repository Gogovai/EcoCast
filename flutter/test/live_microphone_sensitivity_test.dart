import 'package:ecocast/features/live/live_voice_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('distant-voice reduction is opt-in and safe without a published mic', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(liveVoiceProvider.notifier);
    expect(notifier.reduceDistantVoices, isFalse);
    await notifier.setReduceDistantVoices(true);
    expect(notifier.reduceDistantVoices, isTrue);
    expect(container.read(liveVoiceProvider).micEnabled, isFalse);
    await notifier.setReduceDistantVoices(false);
    expect(notifier.reduceDistantVoices, isFalse);
    expect(container.read(liveVoiceProvider).micEnabled, isFalse);
  });
}
