import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ecocast/repositories/moderation_repository.dart';
import 'package:ecocast/repositories/creator_application_repository.dart';

void main() {
  const applicationId = 'aaaaaaaa-0000-0000-0000-000000000001';

  test('approves creator applications through the gated admin RPC', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        requests.add(request);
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
    );

    expect(result.status, ApplicationStatus.approved);
    final request = requests.single;
    expect(request.url.path, '/rest/v1/rpc/admin_review_creator_application');
    expect(request.method, 'POST');
    expect(jsonDecode(request.body), {
      'p_application_id': applicationId,
      'p_status': 'approved',
      'p_rejection_reason': null,
    });
  });

  test('sends required-changes reason through the gated admin RPC', () async {
    http.Request? capturedRequest;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-anon-key',
      httpClient: MockClient((request) async {
        capturedRequest = request;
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

    expect(
      capturedRequest?.url.path,
      '/rest/v1/rpc/admin_review_creator_application',
    );
    expect(jsonDecode(capturedRequest!.body), {
      'p_application_id': applicationId,
      'p_status': 'requires_changes',
      'p_rejection_reason': 'Please update the application details.',
    });
  });

  test('reviews creator verification through the gated admin RPC', () async {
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
    expect(
      capturedRequest?.url.path,
      '/rest/v1/rpc/admin_review_creator_verification',
    );
    expect(capturedRequest?.method, 'POST');
    expect(jsonDecode(capturedRequest!.body), {
      'p_application_id': applicationId,
      'p_status': 'rejected',
      'p_notes': 'The document is unreadable.',
    });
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
