import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ecocast/repositories/moderation_repository.dart';
import 'package:ecocast/repositories/creator_application_repository.dart';

void main() {
  const applicationId = 'aaaaaaaa-0000-0000-0000-000000000001';

  test('approves creator applications through the admin update path', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/rest/v1/rpc/become_creator') {
          return http.Response(
            jsonEncode({'code': 'PGRST202', 'message': 'function not found'}),
            404,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response(
          jsonEncode(_applicationJson(status: 'approved')),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);

    final result = await CreatorApplicationRepository(client).reviewApplication(
      applicationId: applicationId,
      status: ApplicationStatus.approved,
      reviewedBy: 'dddddddd-0000-0000-0000-000000000001',
    );

    expect(result.status, ApplicationStatus.approved);
    final patch = requests.firstWhere(
      (r) => r.url.path == '/rest/v1/creator_applications',
    );
    expect(patch.method, 'PATCH');
    expect(patch.url.query, contains('application_id=eq.$applicationId'));
    final body = jsonDecode(patch.body) as Map<String, dynamic>;
    expect(body['status'], 'approved');
    expect(body['reviewed_by'], 'dddddddd-0000-0000-0000-000000000001');
    expect(body.containsKey('rejection_reason'), isFalse);
    // A deployment without a targeted activation RPC must not fail the review.
    expect(
      requests.where((r) => r.url.path == '/rest/v1/rpc/become_creator').length,
      1,
    );
  });

  test('sends required-changes reason through the admin update', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode(
            _applicationJson(
              status: 'requires_changes',
              rejectionReason: 'Please update the application details.',
            ),
          ),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);

    await CreatorApplicationRepository(client).reviewApplication(
      applicationId: applicationId,
      status: ApplicationStatus.requiresChanges,
      rejectionReason: 'Please update the application details.',
    );

    final patch = requests.single;
    final body = jsonDecode(patch.body) as Map<String, dynamic>;
    expect(body['status'], 'requires_changes');
    expect(body['rejection_reason'], 'Please update the application details.');
  });

  test('reviews creator verification through the admin update', () async {
    http.Request? capturedRequest;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode(
            _applicationJson(
              status: 'approved',
              verificationStatus: 'rejected',
              verificationNotes: 'The document is unreadable.',
            ),
          ),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);

    final result = await CreatorApplicationRepository(client)
        .updateVerificationStatus(
          applicationId: applicationId,
          status: VerificationStatus.rejected,
          notes: 'The document is unreadable.',
        );

    expect(result.verificationStatus, VerificationStatus.rejected);
    expect(capturedRequest?.url.path, '/rest/v1/creator_applications');
    expect(capturedRequest?.method, 'PATCH');
    final body = jsonDecode(capturedRequest!.body) as Map<String, dynamic>;
    expect(body['verification_status'], 'rejected');
    expect(body['verification_notes'], 'The document is unreadable.');
  });

  test('decides moderation items through the admin decision RPC', () async {
    http.Request? capturedRequest;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode(_moderationItemJson()),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);

    final result = await ModerationRepository(client).decideItem(
      queueId: applicationId,
      decision: ModerationDecision.approve,
      reason: 'Approved by admin',
    );

    expect(result.status, ModerationStatus.approved);
    expect(
      capturedRequest?.url.path,
      '/rest/v1/rpc/admin_decide_moderation_item',
    );
    expect(jsonDecode(capturedRequest!.body), {
      'p_queue_id': applicationId,
      'p_decision': 'approve',
      'p_reason': 'Approved by admin',
      'p_notes': null,
    });
  });
}

Map<String, dynamic> _applicationJson({
  String status = 'submitted',
  String verificationStatus = 'pending',
  String? rejectionReason,
  String? verificationNotes,
}) => {
  'id': 1,
  'application_id': 'aaaaaaaa-0000-0000-0000-000000000001',
  'user_id': 'bbbbbbbb-0000-0000-0000-000000000001',
  'legal_name': 'Test Creator',
  'display_name': 'Creator',
  'category': 'Music',
  'social_links': <String, dynamic>{},
  'verification_status': verificationStatus,
  'verification_notes': verificationNotes,
  'creator_agreement_accepted': true,
  'creator_agreement_version': '1.0',
  'tos_accepted': true,
  'tos_version': '1.0',
  'privacy_policy_accepted': true,
  'privacy_policy_version': '1.0',
  'status': status,
  'rejection_reason': rejectionReason,
  'created_at': '2026-10-17T00:00:00Z',
  'updated_at': '2026-10-17T00:00:00Z',
};

Map<String, dynamic> _moderationItemJson() => {
  'id': 1,
  'queue_id': 'aaaaaaaa-0000-0000-0000-000000000001',
  'content_type': 'podcast',
  'content_id': 'bbbbbbbb-0000-0000-0000-000000000001',
  'creator_id': 'cccccccc-0000-0000-0000-000000000001',
  'submitted_at': '2026-10-17T00:00:00Z',
  'submission_data': <String, dynamic>{},
  'auto_screening_status': 'pending',
  'status': 'approved',
  'priority': 'normal',
  'assigned_to': 'dddddddd-0000-0000-0000-000000000001',
  'reviewed_by': 'dddddddd-0000-0000-0000-000000000001',
  'decision': 'approve',
  'decision_reason': 'Approved by admin',
  'created_at': '2026-10-17T00:00:00Z',
  'updated_at': '2026-10-17T00:00:00Z',
  'published_at': '2026-10-17T00:00:00Z',
};
