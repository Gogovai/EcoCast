import 'dart:async';

import 'package:ecocast/features/live/live_recorder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';

class _Room extends Fake implements Room {}

void main() {
  // The recorder is a process-wide singleton; these tests only exercise the
  // pure bookkeeping (cap math, markers, idle state) so they stay
  // order-independent.
  final recorder = LiveRecorder.instance;

  group('capture ownership and pending lifecycle', () {
    test(
      'stop before native start cancels without acquiring capture',
      () async {
        final room = _Room();
        var starts = 0;
        var stops = 0;
        final recorder = LiveRecorder.testing(
          startCapture: (_) async {
            starts++;
            return true;
          },
          stopCapture: () async {
            stops++;
            return null;
          },
        );
        final pendingStart = recorder.start(room);
        final firstStop = recorder.stop(expectedRoom: room);
        final secondStop = recorder.stop(expectedRoom: room);
        expect(identical(firstStop, secondStop), isTrue);
        expect(await pendingStart, isFalse);
        expect(await firstStop, isNull);
        expect(starts, 0);
        expect(stops, 0);
        expect(recorder.recordingRoom, isNull);
      },
    );

    test(
      'stop cancels a pending start and releases the microphone once',
      () async {
        final started = Completer<bool>();
        final room = _Room();
        var starts = 0;
        var stops = 0;
        final recorder = LiveRecorder.testing(
          startCapture: (_) {
            starts++;
            return started.future;
          },
          stopCapture: () async {
            stops++;
            return {
              'bytes': [1],
              'mimeType': 'audio/mp4',
            };
          },
        );
        final pendingStart = recorder.start(room);
        await Future<void>.delayed(Duration.zero);
        expect(recorder.isStarting, isTrue);
        expect(await recorder.start(room), isFalse);
        final pendingStop = recorder.stop(expectedRoom: room);
        started.complete(true);
        expect(await pendingStart, isFalse);
        expect(await pendingStop, isNull);
        expect(starts, 1);
        expect(stops, 1);
        expect(recorder.isRecording, isFalse);
        expect(recorder.recordingRoom, isNull);
      },
    );

    test(
      'old room cannot stop a new room or overlap native finalization',
      () async {
        final a = _Room();
        final b = _Room();
        final stopped = Completer<Map<String, dynamic>?>();
        var stops = 0;
        final recorder = LiveRecorder.testing(
          startCapture: (_) async => true,
          stopCapture: () {
            stops++;
            return stopped.future;
          },
        );
        expect(await recorder.start(a), isTrue);
        final pendingStop = recorder.stop(expectedRoom: a);
        expect(await recorder.start(b), isFalse);
        stopped.complete({
          'bytes': [1, 2],
          'mimeType': 'audio/mp4',
        });
        final result = await pendingStop;
        expect(result?.bytes, [1, 2]);
        expect(await recorder.start(b), isTrue);
        expect(await recorder.stop(expectedRoom: a), isNull);
        expect(recorder.isRecording, isTrue);
        expect(identical(recorder.recordingRoom, b), isTrue);
        expect(stops, 1);
        await recorder.stop(expectedRoom: b);
      },
    );

    test(
      'late pause cannot change the state after stop was requested',
      () async {
        final room = _Room();
        final paused = Completer<bool>();
        final recorder = LiveRecorder.testing(
          startCapture: (_) async => true,
          pauseCapture: () => paused.future,
          stopCapture: () async => {
            'bytes': [1],
          },
        );
        await recorder.start(room);
        final pendingPause = recorder.pause();
        await Future<void>.delayed(Duration.zero);
        final pendingStop = recorder.stop(expectedRoom: room);
        paused.complete(true);
        expect(await pendingPause, isFalse);
        await pendingStop;
        expect(recorder.isPaused, isFalse);
        expect(recorder.isRecording, isFalse);
      },
    );
  });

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
