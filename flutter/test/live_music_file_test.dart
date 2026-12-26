import 'package:ecocast/features/live/live_music_file.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bounded live track parts include the 78 MB and 500 MB cases', () {
    expect(musicPartCount(78 * 1024 * 1024), 16);
    expect(musicPartCount(liveMusicMaxBytes), 100);
    expect(() => musicPartCount(liveMusicMaxBytes + 1), throwsFormatException);
    expect(() => musicPartCount(0), throwsFormatException);
  });

  test('uploaded music retains its local name only for the matching URL', () {
    const track = 'https://example.org/a/bg-music/1234.mp3';
    expect(liveMusicDisplayName(track), 'Uploaded background track');
    rememberLiveMusicName(track, 'Prayer 1.mp3');
    expect(liveMusicDisplayName(track), 'Prayer 1.mp3');
    expect(
      liveMusicDisplayName('https://example.org/a/bg-music/9876.mp3'),
      'Uploaded background track',
    );
    expect(
      liveMusicDisplayName('https://example.org/100%25%20music.mp3'),
      '100% music.mp3',
    );
    expect(liveMusicDisplayName(null), isNull);
  });
}
