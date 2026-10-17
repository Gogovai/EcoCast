import 'package:ecocast/features/live/live_background_audio_publisher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unavailable local publisher does not report silent success', () async {
    final publisher = LocalBackgroundAudioPublisher();
    final result = await publisher.startPlaying(
      'https://example.invalid/audio.mp3',
    );

    expect(result, isFalse);
    expect(publisher.isPlaying, isFalse);
    publisher.dispose();
  });
}
