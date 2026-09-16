import 'package:ecocast/features/live/live_recorder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The recorder is a process-wide singleton; these tests only exercise the
  // pure bookkeeping (cap math, markers, idle state) so they stay
  // order-independent.
  final recorder = LiveRecorder.instance;

  group('session cap', () {
    test('caps a session at two hours', () {
      expect(LiveRecorder.maxDuration, const Duration(hours: 2));
    });

    test('warns five minutes before the cap', () {
      expect(LiveRecorder.warningWindow, const Duration(minutes: 5));
    });

    test('reports the full cap as remaining before recording starts', () {
      expect(recorder.remaining, LiveRecorder.maxDuration);
      expect(recorder.elapsed, Duration.zero);
      expect(recorder.isRecording, isFalse);
    });
  });

  group('moment markers', () {
    test('flags the current position with a label', () {
      final marker = recorder.addMarker('Guest joined');
      expect(marker.label, 'Guest joined');
      // Not recording in this test → the marker lands at the session start.
      expect(marker.offset, Duration.zero);
      expect(recorder.markers, contains(marker));
    });

    test('keeps markers in the order they were dropped', () {
      final before = recorder.markers.length;
      recorder.addMarker('first');
      recorder.addMarker('second');
      final added = recorder.markers.skip(before).toList();
      expect(added.map((m) => m.label).toList(), ['first', 'second']);
    });

    test('serialises for the recording finalizer', () {
      final marker = recorder.addMarker('Chapter');
      expect(marker.toJson(), {
        'offset_seconds': marker.offset.inSeconds,
        'label': 'Chapter',
      });
    });

    test('markers are read-only from the outside', () {
      expect(
        () => recorder.markers.add(
          const RecordingMarker(offset: Duration.zero, label: 'nope'),
        ),
        throwsUnsupportedError,
      );
    });
  });
}
