import 'package:livekit_client/livekit_client.dart';

const supportsStageSpeech = false;
void stopStageSpeech() {}
Future<String?> startStageSpeech(
  Room room,
  void Function(String) onPhrase,
  void Function(String) onEnd,
) async => 'On-device stage recognition is unavailable.';
