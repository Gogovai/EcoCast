import 'package:livekit_client/livekit_client.dart';

/// Stub for non-web platforms. Always returns false/null.
Future<bool> startRecording(LocalParticipant local) async => false;
Future<Map<String, dynamic>?> stopRecording() async => null;
