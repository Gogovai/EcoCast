import 'package:ecocast/features/creator/live_recording_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const owner = '12345678-1234-1234-1234-123456789abc';

  test('Draft locator returns an owner-only path', () {
    expect(
      privateRecordingPath('recording-drafts/$owner/recording.mp3', owner),
      '$owner/recording.mp3',
    );
  });

  test('Published public audio needs no promotion', () {
    expect(
      privateRecordingPath('https://example.test/storage/v1/object/public/audio/$owner/recording.mp3', owner),
      isNull,
    );
  });

  test('Cross-owner draft paths are rejected', () {
    expect(
      () => privateRecordingPath('recording-drafts/another-user/recording.mp3', owner),
      throwsStateError,
    );
  });

  test('Draft traversal and invalid paths are rejected', () {
    for (final path in [
      'recording-drafts/$owner/..',
      'recording-drafts/$owner/a/b.mp3',
      'recording-drafts/$owner/recording%2F.mp3',
      'recording-drafts/$owner/rec?token=secret',
    ]) {
      expect(() => privateRecordingPath(path, owner), throwsStateError);
    }
  });
  test('Legacy draft URLs are migratable only from the owner public folder', () {
    const url =
        'https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/$owner/live.mp3';
    expect(legacyPublicRecordingPath(url, owner), '$owner/live.mp3');
    expect(
      legacyPublicRecordingPath(
        'https://evil.example/storage/v1/object/public/audio/$owner/live.mp3',
        owner,
      ),
      isNull,
    );
    expect(
      legacyPublicRecordingPath('$url?token=secret', owner),
      isNull,
    );
    expect(
      () => legacyPublicRecordingPath(url, 'another-owner'),
      throwsStateError,
    );
  });

}
