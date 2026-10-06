import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/supabase_config.dart';

/// Repository for legal documents and user acceptance tracking
class LegalRepository {
  LegalRepository(this._client);
  final SupabaseClient _client;

  SupabaseClient get client => SupabaseConfig.tryResolveClient() ?? _client;

  /// Get active legal document by type (public)
  Future<LegalDocument?> getActiveDocument(LegalDocType type) async {
    final response = await client
        .from('legal_documents')
        .select()
        .eq('document_type', type.databaseValue)
        .eq('is_active', true)
        .order('effective_date', ascending: false)
        .limit(1)
        .maybeSingle();

    return response != null ? LegalDocument.fromJson(response) : null;
  }

  /// Get all active documents (for acceptance screen)
  Future<List<LegalDocument>> getActiveDocuments() async {
    final response = await client
        .from('legal_documents')
        .select()
        .eq('is_active', true)
        .eq('requires_acceptance', true)
        .order('effective_date', ascending: false);

    return (response as List).map((e) => LegalDocument.fromJson(e)).toList();
  }

  /// Admin: List all documents
  Future<List<LegalDocument>> listDocuments({
    LegalDocType? type,
    bool? isActive,
    int limit = 50,
    int offset = 0,
  }) async {
    var query = client.from('legal_documents').select();

    if (type != null) query = query.eq('document_type', type.databaseValue);
    if (isActive != null) query = query.eq('is_active', isActive);

    final response = await query
        .order('document_type', ascending: true)
        .order('version', ascending: false)
        .range(offset, offset + limit - 1);
    return (response as List).map((e) => LegalDocument.fromJson(e)).toList();
  }

  /// Admin: Create new document version
  Future<LegalDocument> createDocument({
    required LegalDocType type,
    required String version,
    required String title,
    required String contentMd,
    String? contentHtml,
    DateTime? effectiveDate,
    DateTime? expiryDate,
    bool requiresAcceptance = true,
  }) async {
    // Deactivate previous versions
    await client
        .from('legal_documents')
        .update({'is_active': false})
        .eq('document_type', type.databaseValue)
        .eq('is_active', true);

    final response = await client
        .from('legal_documents')
        .insert({
          'document_type': type.databaseValue,
          'version': version,
          'title': title,
          'content_md': contentMd,
          'content_html': contentHtml,
          'effective_date': (effectiveDate ?? DateTime.now()).toIso8601String(),
          'expiry_date': expiryDate?.toIso8601String(),
          'is_active': true,
          'requires_acceptance': requiresAcceptance,
        })
        .select()
        .single();

    return LegalDocument.fromJson(response);
  }

  /// Admin: Update document
  Future<LegalDocument> updateDocument({
    required String documentId,
    String? title,
    String? contentMd,
    String? contentHtml,
    DateTime? expiryDate,
    bool? isActive,
    bool? requiresAcceptance,
  }) async {
    final updates = <String, dynamic>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (title != null) updates['title'] = title;
    if (contentMd != null) updates['content_md'] = contentMd;
    if (contentHtml != null) updates['content_html'] = contentHtml;
    if (expiryDate != null)
      updates['expiry_date'] = expiryDate.toIso8601String();
    if (isActive != null) updates['is_active'] = isActive;
    if (requiresAcceptance != null)
      updates['requires_acceptance'] = requiresAcceptance;

    final response = await client
        .from('legal_documents')
        .update(updates)
        .eq('document_id', documentId)
        .select()
        .single();

    return LegalDocument.fromJson(response);
  }

  /// User: Accept a legal document
  Future<UserLegalAcceptance> acceptDocument(String documentId) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw StateError('User not authenticated');

    final response = await client
        .from('user_legal_acceptances')
        .upsert({
          'user_id': userId,
          'document_id': documentId,
          'accepted_at': DateTime.now().toIso8601String(),
        }, onConflict: 'user_id,document_id')
        .select()
        .single();

    return UserLegalAcceptance.fromJson(response);
  }

  /// User: Check if document is accepted
  Future<bool> hasAccepted(String documentId) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return false;

    final response = await client
        .from('user_legal_acceptances')
        .select('document_id')
        .eq('user_id', userId)
        .eq('document_id', documentId)
        .maybeSingle();

    return response != null;
  }

  /// User: Get all acceptances
  Future<List<UserLegalAcceptance>> getMyAcceptances() async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return [];

    final response = await client
        .from('user_legal_acceptances')
        .select('*, legal_documents(*)')
        .eq('user_id', userId)
        .order('accepted_at', ascending: false);

    return (response as List)
        .map((e) => UserLegalAcceptance.fromJson(e))
        .toList();
  }

  /// User: Get pending required acceptances
  Future<List<LegalDocument>> getPendingAcceptances() async {
    final activeDocs = await getActiveDocuments();
    final accepted = await getMyAcceptances();
    final acceptedIds = accepted.map((a) => a.documentId).toSet();

    return activeDocs
        .where(
          (doc) =>
              doc.requiresAcceptance && !acceptedIds.contains(doc.documentId),
        )
        .toList();
  }

  /// Admin: Get acceptance stats
  Future<Map<String, int>> getAcceptanceStats() async {
    final response = await client
        .from('user_legal_acceptances')
        .select('document_id, legal_documents(document_type, version)');

    final stats = <String, int>{};
    for (final item in (response as List)) {
      final doc = item['legal_documents'] as Map<String, dynamic>;
      final key = '${doc['document_type']}_v${doc['version']}';
      stats[key] = (stats[key] ?? 0) + 1;
    }
    return stats;
  }
}

/// Legal Document model
class LegalDocument {
  LegalDocument({
    required this.id,
    required this.documentId,
    required this.documentType,
    required this.version,
    required this.title,
    required this.contentMd,
    this.contentHtml,
    required this.effectiveDate,
    this.expiryDate,
    required this.isActive,
    required this.requiresAcceptance,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String documentId;
  final LegalDocType documentType;
  final String version;
  final String title;
  final String contentMd;
  final String? contentHtml;
  final DateTime effectiveDate;
  final DateTime? expiryDate;
  final bool isActive;
  final bool requiresAcceptance;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory LegalDocument.fromJson(Map<String, dynamic> json) => LegalDocument(
    id: json['id'] as int,
    documentId: json['document_id'] as String,
    documentType: LegalDocType.values.firstWhere(
      (e) => e.databaseValue == json['document_type'],
      orElse: () => LegalDocType.termsOfService,
    ),
    version: json['version'] as String,
    title: json['title'] as String,
    contentMd: json['content_md'] as String,
    contentHtml: json['content_html'] as String?,
    effectiveDate: DateTime.parse(json['effective_date'] as String),
    expiryDate: json['expiry_date'] != null
        ? DateTime.parse(json['expiry_date'] as String)
        : null,
    isActive: json['is_active'] as bool,
    requiresAcceptance: json['requires_acceptance'] as bool,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );
}

/// User Legal Acceptance model
class UserLegalAcceptance {
  UserLegalAcceptance({
    required this.id,
    required this.userId,
    required this.documentId,
    required this.acceptedAt,
    this.ipAddress,
    this.userAgent,
    this.document,
  });

  final int id;
  final String userId;
  final String documentId;
  final DateTime acceptedAt;
  final String? ipAddress;
  final String? userAgent;
  final LegalDocument? document;

  factory UserLegalAcceptance.fromJson(Map<String, dynamic> json) =>
      UserLegalAcceptance(
        id: json['id'] as int,
        userId: json['user_id'] as String,
        documentId: json['document_id'] as String,
        acceptedAt: DateTime.parse(json['accepted_at'] as String),
        ipAddress: json['ip_address'] as String?,
        userAgent: json['user_agent'] as String?,
        document: json['legal_documents'] != null
            ? LegalDocument.fromJson(
                json['legal_documents'] as Map<String, dynamic>,
              )
            : null,
      );
}

enum LegalDocType {
  creatorAgreement,
  termsOfService,
  privacyPolicy,
  communityGuidelines,
  dmcaPolicy,
  copyrightPolicy;

  String get databaseValue => switch (this) {
    LegalDocType.creatorAgreement => 'creator_agreement',
    LegalDocType.termsOfService => 'terms_of_service',
    LegalDocType.privacyPolicy => 'privacy_policy',
    LegalDocType.communityGuidelines => 'community_guidelines',
    LegalDocType.dmcaPolicy => 'dmca_policy',
    LegalDocType.copyrightPolicy => 'copyright_policy',
  };
}

final legalRepositoryProvider = Provider<LegalRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) return LegalRepository(client);
  throw StateError('Supabase not configured');
});
