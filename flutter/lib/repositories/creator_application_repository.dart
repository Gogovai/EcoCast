import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/supabase_config.dart';

/// Repository for creator application review queue
class CreatorApplicationRepository {
  CreatorApplicationRepository(this._client);
  final SupabaseClient _client;

  SupabaseClient get client => SupabaseConfig.tryResolveClient() ?? _client;

  /// Create or update a creator application (user-facing)
  Future<CreatorApplication> upsertApplication({
    required String legalName,
    required String displayName,
    required String category,
    String? bio,
    String? websiteUrl,
    Map<String, String>? socialLinks,
    bool? creatorAgreementAccepted,
    bool? tosAccepted,
    bool? privacyPolicyAccepted,
    String? agreementVersion,
    String? tosVersion,
    String? privacyVersion,
    ApplicationStatus? status,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw StateError('User not authenticated');

    final updates = <String, dynamic>{
      'user_id': userId,
      'legal_name': legalName,
      'display_name': displayName,
      'category': category,
      'bio': bio,
      'website_url': websiteUrl,
      'social_links': socialLinks ?? {},
      'updated_at': DateTime.now().toIso8601String(),
    };

    if (creatorAgreementAccepted != null) {
      updates['creator_agreement_accepted'] = creatorAgreementAccepted;
      updates['creator_agreement_version'] = agreementVersion ?? '1.0';
      updates['creator_agreement_accepted_at'] = DateTime.now()
          .toIso8601String();
    }
    if (tosAccepted != null) {
      updates['tos_accepted'] = tosAccepted;
      updates['tos_version'] = tosVersion ?? '1.0';
      updates['tos_accepted_at'] = DateTime.now().toIso8601String();
    }
    if (privacyPolicyAccepted != null) {
      updates['privacy_policy_accepted'] = privacyPolicyAccepted;
      updates['privacy_policy_version'] = privacyVersion ?? '1.0';
      updates['privacy_policy_accepted_at'] = DateTime.now().toIso8601String();
    }
    if (status != null) {
      updates['status'] = status.databaseValue;
    }

    // Upsert (insert or update on conflict)
    final response = await client
        .from('creator_applications')
        .upsert(updates, onConflict: 'user_id')
        .select()
        .single();

    return CreatorApplication.fromJson(response);
  }

  /// Get current user's application
  Future<CreatorApplication?> getMyApplication() async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return null;

    final response = await client
        .from('creator_applications')
        .select()
        .eq('user_id', userId)
        .maybeSingle();

    return response != null ? CreatorApplication.fromJson(response) : null;
  }

  /// Submit application for review (changes status from draft to submitted)
  Future<CreatorApplication> submitApplication() async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw StateError('User not authenticated');

    // Verify all required agreements accepted
    final app = await getMyApplication();
    if (app == null) throw StateError('No application found');
    if (!app.creatorAgreementAccepted ||
        !app.tosAccepted ||
        !app.privacyPolicyAccepted) {
      throw StateError('All agreements must be accepted before submission');
    }

    final response = await client.rpc('submit_creator_application');
    if (response is! Map<String, dynamic>) {
      throw StateError('The creator application could not be submitted.');
    }
    return CreatorApplication.fromJson(response);
  }

  /// Update verification document
  Future<CreatorApplication> updateVerification({
    required String documentType,
    required String documentUrl,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw StateError('User not authenticated');

    final response = await client
        .from('creator_applications')
        .update({
          'verification_document_type': documentType,
          'verification_document_url': documentUrl,
          'verification_status': 'submitted',
          'verification_submitted_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('user_id', userId)
        .select()
        .single();

    return CreatorApplication.fromJson(response);
  }

  /// Admin: List applications with filters
  Future<List<CreatorApplication>> listApplications({
    ApplicationStatus? status,
    VerificationStatus? verificationStatus,
    int limit = 50,
    int offset = 0,
  }) async {
    var query = client.from('creator_applications').select();

    if (status != null) query = query.eq('status', status.databaseValue);
    if (verificationStatus != null)
      query = query.eq('verification_status', verificationStatus.name);

    final response = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return (response as List)
        .map((e) => CreatorApplication.fromJson(e))
        .toList();
  }

  /// Admin: Get single application
  Future<CreatorApplication?> getApplication(String applicationId) async {
    final response = await client
        .from('creator_applications')
        .select()
        .eq('application_id', applicationId)
        .maybeSingle();

    return response != null ? CreatorApplication.fromJson(response) : null;
  }

  /// Admin: Review application (approve/reject/require_changes)
  Future<CreatorApplication> reviewApplication({
    required String applicationId,
    required ApplicationStatus status,
    String? rejectionReason,
    String? reviewedBy,
  }) async {
    final updates = <String, dynamic>{
      'status': status.databaseValue,
      'reviewed_at': DateTime.now().toIso8601String(),
      'reviewed_by': reviewedBy,
      'updated_at': DateTime.now().toIso8601String(),
    };

    if (rejectionReason != null) {
      updates['rejection_reason'] = rejectionReason;
    }

    final response = await client
        .from('creator_applications')
        .update(updates)
        .eq('application_id', applicationId)
        .select()
        .single();

    // If approved, activate creator role
    if (status == ApplicationStatus.approved) {
      final app = CreatorApplication.fromJson(response);
      await _activateCreator(app.userId);
    }

    return CreatorApplication.fromJson(response);
  }

  /// Admin: Update verification status
  Future<CreatorApplication> updateVerificationStatus({
    required String applicationId,
    required VerificationStatus status,
    String? notes,
    String? reviewedBy,
  }) async {
    final updates = <String, dynamic>{
      'verification_status': status.name,
      'verification_reviewed_at': DateTime.now().toIso8601String(),
      'verification_reviewed_by': reviewedBy,
      'verification_notes': notes,
      'updated_at': DateTime.now().toIso8601String(),
    };

    final response = await client
        .from('creator_applications')
        .update(updates)
        .eq('application_id', applicationId)
        .select()
        .single();

    return CreatorApplication.fromJson(response);
  }

  /// Internal: best-effort creator role activation after an approval. Older
  /// deployments activate the creator from their own session (`become_creator`
  /// ignores a target argument), so a failure here must not fail the review.
  Future<void> _activateCreator(String userId) async {
    try {
      await client.rpc('become_creator', params: {'target_user_id': userId});
    } catch (_) {}
  }

  /// Get application counts by status (admin dashboard)
  Future<Map<ApplicationStatus, int>> getApplicationCounts() async {
    final response = await client
        .from('creator_applications')
        .select('status')
        .then(
          (data) => (data as List).map((e) => e['status'] as String).toList(),
        );

    final counts = <ApplicationStatus, int>{};
    for (final status in ApplicationStatus.values) {
      counts[status] = response.where((s) => s == status.databaseValue).length;
    }
    return counts;
  }
}

/// Creator Application model
class CreatorApplication {
  CreatorApplication({
    required this.id,
    required this.applicationId,
    required this.userId,
    required this.legalName,
    required this.displayName,
    required this.category,
    this.bio,
    this.websiteUrl,
    required this.socialLinks,
    required this.verificationStatus,
    this.verificationDocumentType,
    this.verificationDocumentUrl,
    this.verificationSubmittedAt,
    this.verificationReviewedAt,
    this.verificationReviewedBy,
    this.verificationNotes,
    required this.creatorAgreementAccepted,
    required this.creatorAgreementVersion,
    this.creatorAgreementAcceptedAt,
    required this.tosAccepted,
    required this.tosVersion,
    this.tosAcceptedAt,
    required this.privacyPolicyAccepted,
    required this.privacyPolicyVersion,
    this.privacyPolicyAcceptedAt,
    required this.status,
    this.reviewedAt,
    this.reviewedBy,
    this.rejectionReason,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String applicationId;
  final String userId;
  final String legalName;
  final String displayName;
  final String category;
  final String? bio;
  final String? websiteUrl;
  final Map<String, dynamic> socialLinks;
  final VerificationStatus verificationStatus;
  final String? verificationDocumentType;
  final String? verificationDocumentUrl;
  final DateTime? verificationSubmittedAt;
  final DateTime? verificationReviewedAt;
  final String? verificationReviewedBy;
  final String? verificationNotes;
  final bool creatorAgreementAccepted;
  final String creatorAgreementVersion;
  final DateTime? creatorAgreementAcceptedAt;
  final bool tosAccepted;
  final String tosVersion;
  final DateTime? tosAcceptedAt;
  final bool privacyPolicyAccepted;
  final String privacyPolicyVersion;
  final DateTime? privacyPolicyAcceptedAt;
  final ApplicationStatus status;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String? rejectionReason;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory CreatorApplication.fromJson(
    Map<String, dynamic> json,
  ) => CreatorApplication(
    id: json['id'] as int,
    applicationId: json['application_id'] as String,
    userId: json['user_id'] as String,
    legalName: json['legal_name'] as String,
    displayName: json['display_name'] as String,
    category: json['category'] as String,
    bio: json['bio'] as String?,
    websiteUrl: json['website_url'] as String?,
    socialLinks: Map<String, dynamic>.from(json['social_links'] ?? {}),
    verificationStatus: VerificationStatus.values.firstWhere(
      (e) => e.name == json['verification_status'],
      orElse: () => VerificationStatus.pending,
    ),
    verificationDocumentType: json['verification_document_type'] as String?,
    verificationDocumentUrl: json['verification_document_url'] as String?,
    verificationSubmittedAt: json['verification_submitted_at'] != null
        ? DateTime.parse(json['verification_submitted_at'] as String)
        : null,
    verificationReviewedAt: json['verification_reviewed_at'] != null
        ? DateTime.parse(json['verification_reviewed_at'] as String)
        : null,
    verificationReviewedBy: json['verification_reviewed_by'] as String?,
    verificationNotes: json['verification_notes'] as String?,
    creatorAgreementAccepted:
        json['creator_agreement_accepted'] as bool? ?? false,
    creatorAgreementVersion:
        json['creator_agreement_version'] as String? ?? '1.0',
    creatorAgreementAcceptedAt: json['creator_agreement_accepted_at'] != null
        ? DateTime.parse(json['creator_agreement_accepted_at'] as String)
        : null,
    tosAccepted: json['tos_accepted'] as bool? ?? false,
    tosVersion: json['tos_version'] as String? ?? '1.0',
    tosAcceptedAt: json['tos_accepted_at'] != null
        ? DateTime.parse(json['tos_accepted_at'] as String)
        : null,
    privacyPolicyAccepted: json['privacy_policy_accepted'] as bool? ?? false,
    privacyPolicyVersion: json['privacy_policy_version'] as String? ?? '1.0',
    privacyPolicyAcceptedAt: json['privacy_policy_accepted_at'] != null
        ? DateTime.parse(json['privacy_policy_accepted_at'] as String)
        : null,
    status: ApplicationStatus.fromDatabaseValue(json['status'] as String?),
    reviewedAt: json['reviewed_at'] != null
        ? DateTime.parse(json['reviewed_at'] as String)
        : null,
    reviewedBy: json['reviewed_by'] as String?,
    rejectionReason: json['rejection_reason'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );

  /// Check if application is complete and ready for submission
  bool get isReadyForSubmission =>
      legalName.trim().isNotEmpty &&
      displayName.trim().isNotEmpty &&
      category.trim().isNotEmpty &&
      creatorAgreementAccepted &&
      tosAccepted &&
      privacyPolicyAccepted;

  /// Get display status for UI
  String get displayStatus {
    switch (status) {
      case ApplicationStatus.draft:
        return 'Draft';
      case ApplicationStatus.submitted:
        return 'Submitted';
      case ApplicationStatus.underReview:
        return 'Under Review';
      case ApplicationStatus.approved:
        return 'Approved';
      case ApplicationStatus.rejected:
        return 'Rejected';
      case ApplicationStatus.requiresChanges:
        return 'Changes Required';
    }
  }
}

enum ApplicationStatus {
  draft,
  submitted,
  underReview,
  approved,
  rejected,

  requiresChanges;

  String get databaseValue => switch (this) {
    ApplicationStatus.draft => 'draft',
    ApplicationStatus.submitted => 'submitted',
    ApplicationStatus.underReview => 'under_review',
    ApplicationStatus.approved => 'approved',
    ApplicationStatus.rejected => 'rejected',
    ApplicationStatus.requiresChanges => 'requires_changes',
  };

  static ApplicationStatus fromDatabaseValue(String? value) => switch (value) {
    'submitted' => ApplicationStatus.submitted,
    'under_review' => ApplicationStatus.underReview,
    'approved' => ApplicationStatus.approved,
    'rejected' => ApplicationStatus.rejected,
    'requires_changes' => ApplicationStatus.requiresChanges,
    _ => ApplicationStatus.draft,
  };
}

enum VerificationStatus { pending, submitted, approved, rejected, expired }

final creatorApplicationRepositoryProvider =
    Provider<CreatorApplicationRepository>((ref) {
      final client = SupabaseConfig.tryResolveClient();
      if (client != null) return CreatorApplicationRepository(client);
      throw StateError('Supabase not configured');
    });
