import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Only a specific worker-startup timeout is safe to poll. Other 503s may
/// mean missing service credentials or a broken Edge Function. They should
/// never be hidden as a delayed successful playback.
String? pendingBackgroundAudioCommandId(Object error) {
  if (error is! FunctionsHttpException || error.status != 503) return null;
  dynamic details = error.details;
  if (details is String) {
    try {
      details = jsonDecode(details);
    } catch (_) {
      return null;
    }
  }
  if (details is! Map ||
      details['code'] != 'audio_agent_not_ready' ||
      details['retryable'] != true) {
    return null;
  }
  final commandId = details['command_id'];
  return commandId is String &&
          commandId.isNotEmpty &&
          commandId.length <= 128
      ? commandId
      : null;
}

/// Maps verified LiveKit function failures to useful creator-facing errors.
String? backgroundAudioFailureMessage(Object error) {
  if (error is! FunctionsHttpException) return null;
  dynamic details = error.details;
  if (details is String) {
    try {
      details = jsonDecode(details);
    } catch (_) {
      details = null;
    }
  }
  if (error.status == 401) {
    return 'Your session may have expired. Sign in again, then retry the music.';
  }
  if (details is Map) {
    final code = details['code'];
    final message = details['error'];
    if (code == 'audio_worker_failed' && message is String) {
      return message;
    }
    if (error.status == 503 && message is String) {
      return message;
    }
  }
  return null;
}

/// Wait for an existing room-audio command to appear in the LiveKit room.
/// Read-only status checks must never start another worker or re-upload media.
/// Failure preserves the host repository's existing rollback semantics.
Future<void> waitForBackgroundAudioConfirmation({
  required Future<Map<String, dynamic>> Function() check,
  int maxAttempts = 20,
  Duration interval = const Duration(seconds: 2),
}) async {
  if (maxAttempts <= 0) throw ArgumentError.value(maxAttempts, 'maxAttempts');
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    await Future<void>.delayed(interval);
    final status = await check();
    if (status['ok'] == false) {
      throw StateError(
        status['error']?.toString() ??
            'LiveKit could not play this background audio file.',
      );
    }
    if (status['ok'] != true || status['ready'] is! bool) {
      throw StateError('The LiveKit audio status response was invalid.');
    }
    if (status['ready'] == true) return;
  }
  throw StateError(
    'The LiveKit background-audio worker did not confirm playback. '
    'The file is saved; check that the LiveKit agent is online and retry.',
  );
}
