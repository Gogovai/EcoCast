import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

final AudioRecorder _recorder = AudioRecorder();
String? _path;

/// Records the native microphone. LiveKit and the recorder use the same OS
/// microphone permission, but recording is started separately so the saved
/// episode remains available after the LiveKit room closes.
Future<bool> startRecording(Room room) async {
  try {
    if (!await _recorder.hasPermission()) return false;
    final directory = await getTemporaryDirectory();
    _path = '${directory.path}/ecocast-live-${DateTime.now().microsecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: _path!,
    );
    return true;
  } catch (e) {
    debugPrint('[live_recorder_native] start error: $e');
    _path = null;
    return false;
  }
}

/// Pauses the native capture (audio recorded while paused is dropped).
Future<bool> pauseRecording() async {
  try {
    if (!await _recorder.isRecording()) return false;
    await _recorder.pause();
    return true;
  } catch (e) {
    debugPrint('[live_recorder_native] pause error: $e');
    return false;
  }
}

/// Resumes a paused native capture.
Future<bool> resumeRecording() async {
  try {
    if (!await _recorder.isRecording()) return false;
    await _recorder.resume();
    return true;
  } catch (e) {
    debugPrint('[live_recorder_native] resume error: $e');
    return false;
  }
}

Future<Map<String, dynamic>?> stopRecording() async {
  final path = _path;
  _path = null;
  if (path == null) return null;

  try {
    final recordedPath = await _recorder.stop() ?? path;
    final file = File(recordedPath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    await file.delete();
    if (bytes.isEmpty) return null;
    return {
      'bytes': bytes,
      'duration': 0,
      'mimeType': 'audio/mp4',
    };
  } catch (e) {
    debugPrint('[live_recorder_native] stop error: $e');
    return null;
  }
}