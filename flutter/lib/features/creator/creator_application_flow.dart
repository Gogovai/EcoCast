import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/detail_scaffold.dart';
import '../../core/widgets/surface_card.dart';
import '../../repositories/creator_application_repository.dart';
import '../../repositories/legal_repository.dart';

/// Multi-step Creator Application Flow with Legal Agreements
class CreatorApplicationFlow extends ConsumerStatefulWidget {
  const CreatorApplicationFlow({super.key});

  @override
  ConsumerState<CreatorApplicationFlow> createState() =>
      _CreatorApplicationFlowState();
}

class _CreatorApplicationFlowState
    extends ConsumerState<CreatorApplicationFlow> {
  int _currentStep = 0;
  final _formKey = GlobalKey<FormState>();

  // Step 1: Basic Info
  final _legalNameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _categoryController = TextEditingController();
  final _bioController = TextEditingController();
  final _websiteController = TextEditingController();

  // Step 2: Agreements
  bool _creatorAgreementAccepted = false;
  bool _tosAccepted = false;
  bool _privacyPolicyAccepted = false;
  final Set<String> _acceptedLegalDocumentIds = <String>{};

  // Step 3: Verification
  String? _verificationDocType;
  String? _verificationDocUrl;
  bool _uploadingVerificationDoc = false;

  final List<String> _categories = [
    'Technology',
    'Business',
    'Science',
    'Health',
    'Education',
    'Entertainment',
    'Sports',
    'Music',
    'Comedy',
    'News',
    'True Crime',
    'History',
    'Fiction',
    'Arts',
    'Other',
  ];

  final List<String> _docTypes = [
    'Government ID',
    'Passport',
    'Driver License',
    'Business Registration',
  ];

  @override
  void dispose() {
    _legalNameController.dispose();
    _displayNameController.dispose();
    _categoryController.dispose();
    _bioController.dispose();
    _websiteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final steps = [
      _StepData(title: 'Basic Info', icon: Icons.person_outline_rounded),
      _StepData(title: 'Agreements', icon: Icons.description_rounded),
      _StepData(title: 'Verification', icon: Icons.verified_user_rounded),
    ];

    return DetailScaffold(
      title: 'Creator Application',
      child: Column(
        children: [
          // Progress indicator
          _ProgressIndicator(
            steps: steps,
            currentStep: _currentStep,
            isDark: isDark,
          ),

          // Step content
          Expanded(
            child: PageView(
              physics: const NeverScrollableScrollPhysics(),
              controller: PageController(initialPage: _currentStep),
              onPageChanged: (index) => setState(() => _currentStep = index),
              children: [
                _buildStep1BasicInfo(isDark),
                _buildStep2Agreements(isDark),
                _buildStep3Verification(isDark),
              ],
            ),
          ),

          // Navigation buttons
          _buildNavigation(isDark),
        ],
      ),
    );
  }

  Widget _buildStep1BasicInfo(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tell us about yourself',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.titleS,
                fontWeight: FontWeight.w800,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'This information will be used for your creator profile and verification.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),

            // Legal Name
            TextFormField(
              controller: _legalNameController,
              decoration: _inputDecoration(
                'Legal Name',
                'Your full legal name',
              ),
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            const SizedBox(height: AppSpacing.m),

            // Display Name
            TextFormField(
              controller: _displayNameController,
              decoration: _inputDecoration(
                'Display Name',
                'How listeners will see you',
              ),
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            const SizedBox(height: AppSpacing.m),

            // Category
            DropdownButtonFormField<String>(
              initialValue: _categoryController.text.isNotEmpty
                  ? _categoryController.text
                  : null,
              decoration: _inputDecoration(
                'Category',
                'Select your content category',
              ),
              items: _categories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) =>
                  setState(() => _categoryController.text = v ?? ''),
              validator: (v) => v == null ? 'Required' : null,
            ),
            const SizedBox(height: AppSpacing.m),

            // Bio
            TextFormField(
              controller: _bioController,
              maxLines: 4,
              maxLength: 500,
              decoration: _inputDecoration(
                'Bio',
                'Tell listeners about you and your content',
              ),
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            const SizedBox(height: AppSpacing.m),

            // Website (optional)
            TextFormField(
              controller: _websiteController,
              decoration: _inputDecoration(
                'Website (Optional)',
                'https://yourwebsite.com',
              ),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep2Agreements(bool isDark) {
    return FutureBuilder<List<LegalDocument>>(
      future: ref.read(legalRepositoryProvider).getActiveDocuments(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final documents = snapshot.data ?? [];

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Legal Agreements',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.titleS,
                  fontWeight: FontWeight.w800,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Please read and accept all agreements to proceed.',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),

              for (final doc in documents)
                _AgreementCard(
                  document: doc,
                  isAccepted: _getAcceptance(doc),
                  onChanged: (v) => _setAcceptance(doc, v),
                  isDark: isDark,
                ),

              const SizedBox(height: AppSpacing.xl),
              Container(
                padding: const EdgeInsets.all(AppSpacing.m),
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  border: Border.all(
                    color: AppColors.info.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_rounded, color: AppColors.info, size: 20),
                    const SizedBox(width: AppSpacing.s),
                    Expanded(
                      child: Text(
                        'By accepting, you confirm you have read, understood, and agree to all terms. You must be 18+ to become a creator.',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          color: AppColors.info,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStep3Verification(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Identity Verification',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Upload a government-issued ID for verification. This helps us maintain a trusted creator community.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),

          // Document Type
          DropdownButtonFormField<String>(
            initialValue: _verificationDocType,
            decoration: _inputDecoration(
              'Document Type',
              'Select document type',
            ),
            items: _docTypes
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) => setState(() => _verificationDocType = v),
          ),
          const SizedBox(height: AppSpacing.m),

          // Document Upload
          SurfaceCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              children: [
                Icon(
                  Icons.cloud_upload_outlined,
                  size: 48,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
                const SizedBox(height: AppSpacing.m),
                Text(
                  'Upload Document',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.lightTextPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'JPG, PNG, or WebP • Max 15MB',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.l),
                FilledButton.icon(
                  onPressed: _uploadingVerificationDoc ? null : _pickDocument,
                  icon: _uploadingVerificationDoc
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.file_upload_rounded),
                  label: Text(
                    _uploadingVerificationDoc
                        ? 'Uploading...'
                        : _verificationDocUrl != null
                        ? 'Document Uploaded'
                        : 'Choose Image',
                  ),
                ),
                if (_verificationDocUrl != null) ...[
                  const SizedBox(height: AppSpacing.m),
                  Text(
                    '✓ Document ready for submission',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          // Requirements reminder
          Container(
            padding: const EdgeInsets.all(AppSpacing.m),
            decoration: BoxDecoration(
              color: AppColors.info.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadius.l),
              border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Verification Requirements',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w700,
                    color: AppColors.info,
                  ),
                ),
                const SizedBox(height: AppSpacing.s),
                for (final req in [
                  'Clear photo of government-issued ID',
                  'Name must match legal name above',
                  'Document must be valid (not expired)',
                  'All four corners visible',
                  'No glare or blur',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 14,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            req,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.meta,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label, String hint) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: isDark ? AppColors.surfaceSubtle : AppColors.lightSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: AppColors.eco, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.l,
        vertical: AppSpacing.m,
      ),
    );
  }

  Widget _buildNavigation(bool isDark) {
    final canProceed = _canProceed();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surface : Colors.white,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          if (_currentStep > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _currentStep--),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                ),
                child: const Text('Back'),
              ),
            ),
          if (_currentStep > 0) const SizedBox(width: AppSpacing.m),
          Expanded(
            flex: _currentStep == 0 ? 1 : 1,
            child: FilledButton(
              onPressed: canProceed ? _handleNext : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
                backgroundColor: AppColors.eco,
              ),
              child: Text(
                _currentStep == 2 ? 'Submit Application' : 'Continue',
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _canProceed() {
    switch (_currentStep) {
      case 0:
        return _legalNameController.text.trim().isNotEmpty &&
            _displayNameController.text.trim().isNotEmpty &&
            _categoryController.text.isNotEmpty &&
            _bioController.text.trim().isNotEmpty;
      case 1:
        return _creatorAgreementAccepted &&
            _tosAccepted &&
            _privacyPolicyAccepted;
      case 2:
        return _verificationDocType != null && _verificationDocUrl != null;
      default:
        return false;
    }
  }

  Future<void> _handleNext() async {
    if (_currentStep < 2) {
      setState(() => _currentStep++);
    } else {
      await _submitApplication();
    }
  }

  Future<void> _submitApplication() async {
    final messenger = ScaffoldMessenger.of(context);

    try {
      final legalRepository = ref.read(legalRepositoryProvider);
      final activeDocuments = await legalRepository.getActiveDocuments();

      LegalDocument requireDocument(LegalDocType type) {
        for (final document in activeDocuments) {
          if (document.documentType == type && document.isActive) {
            return document;
          }
        }
        throw StateError(
          'The active ${type.databaseValue} document is unavailable.',
        );
      }

      final creatorAgreement = requireDocument(LegalDocType.creatorAgreement);
      final terms = requireDocument(LegalDocType.termsOfService);
      final privacy = requireDocument(LegalDocType.privacyPolicy);
      final unacceptedDocuments = activeDocuments
          .where(
            (document) =>
                !_acceptedLegalDocumentIds.contains(document.documentId),
          )
          .toList();
      if (unacceptedDocuments.isNotEmpty) {
        throw StateError(
          'Accept every required legal document before submitting.',
        );
      }

      // Persist every version-specific acceptance before the submission RPC
      // checks user_legal_acceptances. Local switches alone are not sufficient.
      for (final document in activeDocuments) {
        await legalRepository.acceptDocument(document.documentId);
      }

      final applicationRepository = ref.read(
        creatorApplicationRepositoryProvider,
      );
      await applicationRepository.upsertApplication(
        legalName: _legalNameController.text.trim(),
        displayName: _displayNameController.text.trim(),
        category: _categoryController.text,
        bio: _bioController.text.trim(),
        websiteUrl: _websiteController.text.trim().isEmpty
            ? null
            : _websiteController.text.trim(),
        creatorAgreementAccepted: _creatorAgreementAccepted,
        tosAccepted: _tosAccepted,
        privacyPolicyAccepted: _privacyPolicyAccepted,
        agreementVersion: creatorAgreement.version,
        tosVersion: terms.version,
        privacyVersion: privacy.version,
      );

      // Applicant-owned fields and verification metadata must be saved while
      // the application is still a draft; RLS locks them after submission.
      if (_verificationDocType != null && _verificationDocUrl != null) {
        await applicationRepository.updateVerification(
          documentType: _verificationDocType!,
          documentUrl: _verificationDocUrl!,
        );
      }

      await applicationRepository.submitApplication();
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Could not submit creator application: $error'),
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Application submitted! We\'ll review it shortly.'),
      ),
    );
    context.go(AppRoutes.home);
  }

  Future<void> _pickDocument() async {
    if (_uploadingVerificationDoc) return;
    if (_verificationDocType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select a verification document type first.'),
        ),
      );
      return;
    }
    final client = SupabaseConfig.tryResolveClient();
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in before uploading verification.')),
      );
      return;
    }

    setState(() => _uploadingVerificationDoc = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
      );
      if (picked == null) return;

      final extension = picked.name.split('.').last.toLowerCase();
      const mimeByExtension = <String, String>{
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
      };
      final mimeType = picked.mimeType ?? mimeByExtension[extension];
      if (mimeType == null || !mimeByExtension.values.contains(mimeType)) {
        throw StateError('Choose a JPG, PNG, or WebP image.');
      }
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty || bytes.length > 15 * 1024 * 1024) {
        throw StateError(
          'The verification image must be between 1 byte and 15 MB.',
        );
      }
      final safeExtension = mimeType == 'image/jpeg'
          ? 'jpg'
          : mimeType.split('/').last;
      final objectPath =
          '$userId/creator-verification/${DateTime.now().microsecondsSinceEpoch}.$safeExtension';
      await client.storage
          .from('verification')
          .uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: false),
          );
      if (!mounted) return;
      setState(() => _verificationDocUrl = objectPath);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Verification image uploaded securely.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Verification upload failed: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingVerificationDoc = false);
    }
  }

  bool _getAcceptance(LegalDocument doc) =>
      _acceptedLegalDocumentIds.contains(doc.documentId);

  void _setAcceptance(LegalDocument doc, bool value) {
    setState(() {
      if (value) {
        _acceptedLegalDocumentIds.add(doc.documentId);
      } else {
        _acceptedLegalDocumentIds.remove(doc.documentId);
      }
      switch (doc.documentType) {
        case LegalDocType.creatorAgreement:
          _creatorAgreementAccepted = value;
          break;
        case LegalDocType.termsOfService:
          _tosAccepted = value;
          break;
        case LegalDocType.privacyPolicy:
          _privacyPolicyAccepted = value;
          break;
        case LegalDocType.communityGuidelines:
        case LegalDocType.dmcaPolicy:
        case LegalDocType.copyrightPolicy:
          break;
      }
    });
  }
}

class _StepData {
  const _StepData({required this.title, required this.icon});
  final String title;
  final IconData icon;
}

class _ProgressIndicator extends StatelessWidget {
  const _ProgressIndicator({
    required this.steps,
    required this.currentStep,
    required this.isDark,
  });
  final List<_StepData> steps;
  final int currentStep;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.m,
      ),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            Expanded(
              child: Column(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= currentStep
                          ? AppColors.eco
                          : (isDark
                                ? Colors.white.withValues(alpha: 0.1)
                                : Colors.black.withValues(alpha: 0.05)),
                      border: Border.all(
                        color: i <= currentStep
                            ? AppColors.eco
                            : (isDark
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : Colors.black.withValues(alpha: 0.05)),
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      i < currentStep ? Icons.check_rounded : steps[i].icon,
                      size: 16,
                      color: i <= currentStep
                          ? Colors.white
                          : (isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    steps[i].title,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: i <= currentStep
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: i <= currentStep
                          ? AppColors.eco
                          : (isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            if (i < steps.length - 1)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.only(bottom: 20),
                  color: i < currentStep
                      ? AppColors.eco
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : Colors.black.withValues(alpha: 0.05)),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _AgreementCard extends ConsumerWidget {
  const _AgreementCard({
    required this.document,
    required this.isAccepted,
    required this.onChanged,
    required this.isDark,
  });
  final LegalDocument document;
  final bool isAccepted;
  final ValueChanged<bool> onChanged;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.group),
        border: Border.all(
          color: isAccepted
              ? AppColors.success.withValues(alpha: 0.5)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05)),
        ),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(AppSpacing.m),
            decoration: BoxDecoration(
              color: isAccepted
                  ? AppColors.success.withValues(alpha: 0.1)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : Colors.black.withValues(alpha: 0.02)),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(AppRadius.group),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isAccepted
                        ? AppColors.success.withValues(alpha: 0.2)
                        : AppColors.eco.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(AppRadius.l),
                  ),
                  child: Icon(
                    isAccepted
                        ? Icons.check_rounded
                        : Icons.description_rounded,
                    color: isAccepted ? AppColors.success : AppColors.ecoLight,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        document.title,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          fontWeight: FontWeight.w700,
                          color: text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'v${document.version} • ${document.requiresAcceptance ? 'Required' : 'Optional'}',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isAccepted,
                  onChanged: onChanged,
                  activeThumbColor: AppColors.success,
                  inactiveThumbColor: muted,
                  inactiveTrackColor: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.05),
                ),
              ],
            ),
          ),

          // Content preview
          Padding(
            padding: const EdgeInsets.all(AppSpacing.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  document.contentMd.length > 300
                      ? '${document.contentMd.substring(0, 300)}…'
                      : document.contentMd,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: muted,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: AppSpacing.s),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => _showFullDocument(context),
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('Read Full Document'),
                    ),
                    if (document.requiresAcceptance && !isAccepted) ...[
                      const SizedBox(width: AppSpacing.s),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.s,
                          vertical: AppSpacing.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(AppRadius.badge),
                          border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          'Required',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.micro,
                            fontWeight: FontWeight.w700,
                            color: AppColors.warning,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showFullDocument(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _LegalDocumentSheet(document: document),
    );
  }
}

class _LegalDocumentSheet extends StatelessWidget {
  const _LegalDocumentSheet({required this.document});
  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: BoxDecoration(
        color: isDark ? AppColors.surface : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.25)
                    : Colors.black.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          Row(
            children: [
              Expanded(
                child: Text(
                  document.title,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          Expanded(
            child: SingleChildScrollView(
              child: Text(
                document.contentMd,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  height: 1.6,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.lightTextPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
