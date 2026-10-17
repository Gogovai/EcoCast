import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ecocast/repositories/live_host_repository.dart';

SupabaseLiveHostRepository _repositoryForRpcResult({
  required String rpc,
  required Map<String, Object?> result,
  required List<http.Request> requests,
}) {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-anon-key',
    httpClient: MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/live_audio_rooms')) {
        return http.Response(
          jsonEncode({'Id': 'room-uuid'}),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      if (request.url.path.endsWith('/rpc/$rpc')) {
        return http.Response(
          jsonEncode(result),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      return http.Response(
        '{}',
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );
  addTearDown(client.dispose);
  return SupabaseLiveHostRepository(client: client);
}

void main() {
  test('failed stage invitation surfaces the server rejection', () async {
    final requests = <http.Request>[];
    final repository = _repositoryForRpcResult(
      rpc: 'invite_speaker',
      result: {'ok': false, 'reason': 'speaker_limit'},
      requests: requests,
    );

    await expectLater(
      repository.inviteSpeaker(7, 'listener-id'),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'The stage is full.',
        ),
      ),
    );
    expect(
      requests.any(
        (request) => request.url.path.endsWith('/rpc/invite_speaker'),
      ),
      isTrue,
    );
    expect(
      requests.any(
        (request) => request.url.path.endsWith(
          '/functions/v1/livekit-sync-participant-role',
        ),
      ),
      isFalse,
    );
  });

  test('failed speaker removal does not continue as a success', () async {
    final requests = <http.Request>[];
    final repository = _repositoryForRpcResult(
      rpc: 'set_member_role',
      result: {'ok': false, 'reason': 'not_authorized'},
      requests: requests,
    );

    await expectLater(
      repository.removeSpeaker(7, 'listener-id'),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'Could not remove this speaker from the stage.',
        ),
      ),
    );
    expect(
      requests.any(
        (request) => request.url.path.endsWith(
          '/functions/v1/livekit-sync-participant-role',
        ),
      ),
      isFalse,
    );
  });

  test(
    'failed stage leave does not report the listener state optimistically',
    () async {
      final requests = <http.Request>[];
      final repository = _repositoryForRpcResult(
        rpc: 'leave_stage',
        result: {'ok': false, 'reason': 'not_authenticated'},
        requests: requests,
      );

      await expectLater(
        repository.leaveStage(7),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Could not leave the stage.',
          ),
        ),
      );
      expect(
        requests.any(
          (request) => request.url.path.endsWith('/rpc/leave_stage'),
        ),
        isTrue,
      );
    },
  );
}
