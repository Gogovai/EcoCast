import 'package:ecocast/features/creator/podcast_upload_provider.dart';
import 'package:ecocast/features/creator/podcast_upload_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a finished draft releases the upload overlay without publishing', () {
    const pending = PodcastUploadState(progress: UploadProgress(
      status: UploadStatus.savingDraft, progress: 0.5,
    ));
    expect(pending.isSavingDraft, isTrue);
    for (final status in [UploadStatus.idle, UploadStatus.savingDraft]) {
      final saved = pending.copyWith(progress: UploadProgress(
        status: status, progress: 1,
      ));
      expect(saved.isSavingDraft, isFalse);
      expect(saved.isPublishing, isFalse);
      expect(saved.isSuccess, isFalse);
    }
  });
}
