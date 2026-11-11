import 'package:ecocast/repositories/background_audio_confirmation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('only a structured worker-startup 503 permits status polling', () {
    final correct = FunctionsHttpException(status: 503, details: {
      'code': 'audio_agent_not_ready',
      'retryable': true,
      'command_id': 'agent-command-1',
    });
    expect(pendingBackgroundAudioCommandId(correct), 'agent-command-1');
    expect(pendingBackgroundAudioCommandId(FunctionsHttpException(
      status: 503,
      details: '{"code":"audio_agent_not_ready","retryable":true,"command_id":"abc"}',
    )), 'abc');
    expect(pendingBackgroundAudioCommandId(FunctionsHttpException(
      status: 401,
      details: {'code': 'audio_agent_not_ready', 'command_id': 'x'},
    )), isNull);
    expect(pendingBackgroundAudioCommandId(FunctionsHttpException(
      status: 503,
      details: {'error': 'Server audio integration is not configured.'},
    )), isNull);
    expect(pendingBackgroundAudioCommandId(FunctionsHttpException(
      status: 503, details: 'invalid json',
    )), isNull);
  });

  test('decoder errors and expired sessions show actionable messages', () {
    expect(
      backgroundAudioFailureMessage(FunctionsHttpException(
        status: 422,
        details: {
          'code': 'audio_worker_failed',
          'error': 'The selected audio file could not be played.',
        },
      )),
      contains('could not be played'),
    );
    expect(
      backgroundAudioFailureMessage(FunctionsHttpException(status: 401)),
      contains('Sign in'),
    );
  });

  test('polling recovers a delayed worker without redispatch', () async {
    var checks = 0;
    await waitForBackgroundAudioConfirmation(
      maxAttempts: 3,
      interval: Duration.zero,
      check: () async {
        checks++;
        return {'ok': true, 'ready': checks == 2};
      },
    );
    expect(checks, 2);
  });

  test('worker playback failure stops polling immediately', () async {
    var checks = 0;
    await expectLater(
      waitForBackgroundAudioConfirmation(
        maxAttempts: 3,
        interval: Duration.zero,
        check: () async {
          checks++;
          return {'ok': false, 'ready': false, 'error': 'Decoder failed'};
        },
      ),
      throwsA(isA<StateError>()),
    );
    expect(checks, 1);
  });

  test('permanently unavailable worker times out instead of faking playback',
      () async {
    var checks = 0;
    await expectLater(
      waitForBackgroundAudioConfirmation(
        maxAttempts: 2,
        interval: Duration.zero,
        check: () async {
          checks++;
          return {'ok': true, 'ready': false};
        },
      ),
      throwsA(isA<StateError>()),
    );
    expect(checks, 2);
  });
}
