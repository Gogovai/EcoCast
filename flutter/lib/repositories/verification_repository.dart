import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/db_parse.dart';

import '../core/config/supabase_config.dart';

/// Lifecycle of a creator verification submission.
enum VerificationStatus { none, pending, submitted, approved, rejected }

/// One uploaded verification document.
class VerificationDocument {
  const VerificationDocument({
    required this.id,
    required this.documentType,
    required this.fileName,
    required this.status,
    required this.uploadedAt,
  });

  final String id;
  final String documentType;
  final String fileName;
  final String status; // pending | approved | rejected
  final DateTime uploadedAt;

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
}

/// The caller's verification submission + documents.
class VerificationSubmission {
  const VerificationSubmission({
    required this.status,
    required this.documents,
    this.submittedAt,
    this.reviewNote,
  });

  final VerificationStatus status;
  final List<VerificationDocument> documents;
  final DateTime? submittedAt;
  final String? reviewNote;

  bool get hasDocuments => documents.isNotEmpty;

  /// Whether a document of the given type has been uploaded (and is not
  /// rejected).
  bool hasDocument(String documentType) => documents.any(
        (d) => d.documentType == documentType && d.status != 'rejected',
      );

  /// Whether a document of the given type has been approved by review.
  bool isDocumentApproved(String documentType) =>
      documents.any((d) => d.documentType == documentType && d.isApproved);
}

/// Abstract interface for the creator verification workflow.
abstract class VerificationRepository {
  /// The signed-in creator's submission (status + documents).
  Future<VerificationSubmission> getSubmission();

  /// Uploads a verification document (image/PDF) to the private
  /// `verification` bucket and records it against the submission.
  Future<void> uploadDocument({
    required String documentType,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  });

  /// Submits the verification for human review.
  Future<void> submit();
}

// ── Mock implementation (demo mode / widget tests) ──────────────────────

/// In-memory implementation seeded from the demo fixtures so the Creator
/// Verification screen works end-to-end before Supabase is connected.
class MockVerificationRepository implements VerificationRepository {
  MockVerificationRepository() {
    _documents.add(
      VerificationDocument(
        id: 'doc-1',
        documentType: 'government_id',
        fileName: 'passport.jpg',
        status: 'approved',
        uploadedAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
    );
  }

  final List<VerificationDocument> _documents = [];
  VerificationStatus _status = VerificationStatus.pending;
  DateTime? _submittedAt;

  @override
  Future<VerificationSubmission> getSubmission() async {
    await Future.delayed(const Duration(milliseconds: 30));
    return VerificationSubmission(
      status: _status,
      documents: [..._documents],
      submittedAt: _submittedAt,
    );
  }

  @override
  Future<void> uploadDocument({
    required String documentType,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    _documents.removeWhere((d) => d.documentType == documentType);
    _documents.add(
      VerificationDocument(
        id: 'doc-${_documents.length + 1}',
        documentType: documentType,
        fileName: fileName,
        status: 'pending',
        uploadedAt: DateTime.now(),
      ),
    );
    if (_status == VerificationStatus.none) {
      _status = VerificationStatus.pending;
    }
  }

  @override
  Future<void> submit() async {
    await Future.delayed(const Duration(milliseconds: 150));
    _status = VerificationStatus.submitted;
    _submittedAt = DateTime.now();
  }
}

// ── Supabase implementation ─────────────────────────────────────────────

/// Supabase-backed implementation over
/// `creator_verification_submissions` / `verification_documents` and the
/// private `verification` storage bucket
/// (see `20260805020000_add_creator_verification.sql`).
class SupabaseVerificationRepository implements VerificationRepository {
  SupabaseVerificationRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _bucket = 'verification';

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('VerificationRepository requires a signed-in user.');
    }
    return user.id;
  }

  VerificationStatus _statusFrom(String? value) => switch (value) {
        'submitted' => VerificationStatus.submitted,
        'approved' => VerificationStatus.approved,
        'rejected' => VerificationStatus.rejected,
        _ => VerificationStatus.pending,
      };

  @override
  Future<VerificationSubmission> getSubmission() async {
    final uid = _userId;
    final submission = await _client
        .from('creator_verification_submissions')
        .select('status,submitted_at,review_note')
        .eq('user_id', uid)
        .maybeSingle();

    final documentRows = await _client
        .from('verification_documents')
        .select('id,document_type,file_name,status,uploaded_at')
        .eq('user_id', uid)
        .order('uploaded_at', ascending: false);

    return VerificationSubmission(
      status: _statusFrom(submission?['status'] as String?),
      submittedAt: dbDateTime(submission?['submitted_at']),
      reviewNote: submission?['review_note'] as String?,
      documents: [
        for (final row in documentRows)
          VerificationDocument(
            id: row['id'] as String,
            documentType: row['document_type'] as String? ?? '',
            fileName: row['file_name'] as String? ?? '',
            status: row['status'] as String? ?? 'pending',
            uploadedAt: dbDateTime(row['uploaded_at']) ?? DateTime.now(),
          ),
      ],
    );
  }

  @override
  Future<void> uploadDocument({
    required String documentType,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final uid = _userId;
    final safeName = fileName.replaceAll(RegExp(r'[^\w.\-]+'), '_');
    final path = '$uid/${documentType}_${DateTime.now().millisecondsSinceEpoch}_$safeName';

    // 1. Upload to the private bucket (owner-folder policy).
    await _client.storage.from(_bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );

    // 2. Ensure a submission row exists for the caller.
    await _client.from('creator_verification_submissions').upsert(
      {
        'user_id': uid,
        'status': 'pending',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id',
    );

    // 3. Record the document against the submission.
    final submission = await _client
        .from('creator_verification_submissions')
        .select('id')
        .eq('user_id', uid)
        .maybeSingle();
    await _client.from('verification_documents').insert({
      'submission_id': submission?['id'],
      'user_id': uid,
      'document_type': documentType,
      'file_path': path,
      'file_name': fileName,
      'mime_type': mimeType,
      'status': 'pending',
    });
  }

  @override
  Future<void> submit() async {
    await _client.rpc('submit_verification');
  }
}

// ── Riverpod provider ───────────────────────────────────────────────────

final verificationRepositoryProvider = Provider<VerificationRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseVerificationRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockVerificationRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
