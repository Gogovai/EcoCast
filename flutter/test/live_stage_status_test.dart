import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/live/live_host_data.dart';
import 'package:ecocast/repositories/live_host_repository.dart';

void main() {
  group('resolveLiveStageStatus', () {
    test('stage roles are on stage', () {
      for (final role in ['host', 'co_host', 'speaker']) {
        final status = resolveLiveStageStatus(role: role);
        expect(status.status, StageStatus.speaker, reason: role);
      }
    });

    test('a muted stage member stays on stage but reports the mute', () {
      final status = resolveLiveStageStatus(role: 'speaker', isMuted: true);
      expect(status.status, StageStatus.speaker);
      expect(status.isMuted, isTrue);
    });

    test('a pending request is pending for a listener', () {
      final status = resolveLiveStageStatus(
        role: 'listener',
        requestStatus: 'pending',
      );
      expect(status.status, StageStatus.pending);
    });

    test('a rejected request is rejected for a listener', () {
      final status = resolveLiveStageStatus(
        role: 'listener',
        requestStatus: 'rejected',
      );
      expect(status.status, StageStatus.rejected);
    });

    test(
      'an approved request is history once the member is back to listener',
      () {
        // Regression: leave_stage / demotion sets Role = listener but leaves
        // the accepted request row as `approved`. Mapping that to speaker
        // resurrected the Leave Stage control on the next realtime event.
        final status = resolveLiveStageStatus(
          role: 'listener',
          requestStatus: 'approved',
        );
        expect(status.status, StageStatus.listener);
      },
    );

    test('a promoted member is on stage even before the request catches up', () {
      final status = resolveLiveStageStatus(
        role: 'speaker',
        requestStatus: 'pending',
      );
      expect(status.status, StageStatus.speaker);
    });

    test('no membership and no request is a listener', () {
      expect(
        resolveLiveStageStatus().status,
        StageStatus.listener,
      );
    });
  });
}
