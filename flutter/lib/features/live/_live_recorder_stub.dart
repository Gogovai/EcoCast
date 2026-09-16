import 'package:livekit_client/livekit_client.dart';

/// Stub for unsupported platforms. Always returns false/null.
Future<bool> startRecording(Room room) async => false;
Future<bool> pauseRecording() async => false;
Future<bool> resumeRecording() async => false;
Future<Map<String, dynamic>?> stopRecording() async => null;
