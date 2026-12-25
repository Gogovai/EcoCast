import '../../core/widgets/skeleton.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/authentication_repository.dart';
import '../../repositories/creator_application_repository.dart';
import '../../repositories/creator_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/surface_card.dart';
import '../../repositories/legal_repository.dart';

/// Apply for creator access and track the administrator review.
class CreatorRegisterPage extends ConsumerStatefulWidget {
  const CreatorRegisterPage({super.key});

  @override
  ConsumerState<CreatorRegisterPage> createState() =>
      _CreatorRegisterPageState();
}

class _CreatorRegisterPageState extends ConsumerState<CreatorRegisterPage> {
  final _legalNameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _bioController = TextEditingController();
  String _category = '';
  List<String> _categories = [];
  CreatorApplication? _application;
  Map<LegalDocType, LegalDocument> _legalDocuments = {};
  String? _applicationError;
  bool _applicationLoading = true;
  bool _submittingApplication = false;
  bool _creatorAgreementAccepted = false;
  bool _termsAccepted = false;
  bool _privacyAccepted = false;

  @override
  void initState() {
    super.initState();
    _loadApplication();
  }

  @override
  void dispose() {
    _legalNameController.dispose();
    _displayNameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _loadApplication() async {
    try {
      final applicationRepository = ref.read(
        creatorApplicationRepositoryProvider,
      );
      final legalRepository = ref.read(legalRepositoryProvider);
      final results = await Future.wait<Object?>([
        applicationRepository.getMyApplication(),
        legalRepository.getActiveDocument(LegalDocType.creatorAgreement),
        legalRepository.getActiveDocument(LegalDocType.termsOfService),
        legalRepository.getActiveDocument(LegalDocType.privacyPolicy),
        ref.read(creatorRepositoryProvider).getCreatorCategories(),
      ]);
      final application = results[0] as CreatorApplication?;
      final documents = <LegalDocType, LegalDocument?>{
        LegalDocType.creatorAgreement: results[1] as LegalDocument?,
        LegalDocType.termsOfService: results[2] as LegalDocument?,
        LegalDocType.privacyPolicy: results[3] as LegalDocument?,
      };
      if (documents.values.any((document) => document == null)) {
        throw StateError(
          'One or more required legal documents are unavailable.',
        );
      }
      if (!mounted) return;
      final user = ref.read(currentUserProvider);
      setState(() {
        _categories = results[4] as List<String>;
        _application = application;
        _legalDocuments = documents.cast<LegalDocType, LegalDocument>();
        _applicationError = null;
        _applicationLoading = false;
        _legalNameController.text =
            application?.legalName ?? user?.fullName ?? '';
        _displayNameController.text =
            application?.displayName ?? user?.displayName ?? '';
        _bioController.text = application?.bio ?? '';
        if (application != null) {
          _category = application.category;
          _creatorAgreementAccepted =
              application.creatorAgreementAccepted &&
              application.creatorAgreementVersion ==
                  documents[LegalDocType.creatorAgreement]!.version;
          _termsAccepted =
              application.tosAccepted &&
              application.tosVersion ==
                  documents[LegalDocType.termsOfService]!.version;
          _privacyAccepted =
              application.privacyPolicyAccepted &&
              application.privacyPolicyVersion ==
                  documents[LegalDocType.privacyPolicy]!.version;
        }
      });
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'creator onboarding',
          context: ErrorDescription('while loading the creator application'),
        ),
      );
      if (!mounted) return;
      setState(() {
        _applicationError = 'Could not load your application and required agreements. Check your connection and try again.';
        _applicationLoading = false;
      });
    }
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _submitApplication() async {
    if (_submittingApplication || _applicationLoading) return;
    if (_applicationError != null) {
      _toast(context, 'Reload your application before submitting.');
      return;
    }
    if (_legalNameController.text.trim().isEmpty ||
        _displayNameController.text.trim().isEmpty ||
        _category.trim().isEmpty ||
        !_creatorAgreementAccepted ||
        !_termsAccepted ||
        !_privacyAccepted) {
      _toast(context, 'Complete the required fields and agreements first.');
      return;
    }

    setState(() => _submittingApplication = true);
    try {
      final legalRepository = ref.read(legalRepositoryProvider);
      for (final type in [
        LegalDocType.creatorAgreement,
        LegalDocType.termsOfService,
        LegalDocType.privacyPolicy,
      ]) {
        await legalRepository.acceptDocument(_legalDocuments[type]!.documentId);
      }
      final repository = ref.read(creatorApplicationRepositoryProvider);
      await repository.upsertApplication(
        legalName: _legalNameController.text.trim(),
        displayName: _displayNameController.text.trim(),
        category: _category,
        bio: _bioController.text.trim(),
        creatorAgreementAccepted: _creatorAgreementAccepted,
        tosAccepted: _termsAccepted,
        privacyPolicyAccepted: _privacyAccepted,
        agreementVersion:
            _legalDocuments[LegalDocType.creatorAgreement]!.version,
        tosVersion: _legalDocuments[LegalDocType.termsOfService]!.version,
        privacyVersion: _legalDocuments[LegalDocType.privacyPolicy]!.version,
        status: ApplicationStatus.draft,
      );
      final application = await repository.submitApplication();
      if (!mounted) return;
      setState(() => _application = application);
      _toast(context, 'Application submitted for review.');
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'creator onboarding',
          context: ErrorDescription('while submitting the creator application'),
        ),
      );
      if (mounted) {
        _toast(context, 'Could not submit your application. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _submittingApplication = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.s,
            AppSpacing.xl,
            AppSpacing.xxxl,
          ),
          children: [
            _buildApplicationForm(text, muted),
            const SizedBox(height: AppSpacing.xxl),

            _buildCta(),
          ],
        ),
      ),
    );
  }

  Widget _buildApplicationForm(Color text, Color muted) {
    if (_applicationLoading) {
      return const Center(child: SkeletonBusy());
    }

    if (_applicationError != null) {
      return _glassCard(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_applicationError!, style: TextStyle(color: muted)),
              const SizedBox(height: AppSpacing.s),
              TextButton.icon(
                onPressed: () {
                  setState(() => _applicationLoading = true);
                  _loadApplication();
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    final application = _application;
    if (application != null && application.status != ApplicationStatus.draft) {
      final (title, message) = switch (application.status) {
        ApplicationStatus.submitted || ApplicationStatus.underReview => (
          'Application under review',
          'Your creator application has been submitted. We’ll notify you when it has been reviewed.',
        ),
        ApplicationStatus.approved => (
          'Application approved',
          'Your creator application has been approved.',
        ),
        ApplicationStatus.rejected => (
          'Application not approved',
          application.rejectionReason ??
              'Your creator application was not approved.',
        ),
        ApplicationStatus.requiresChanges => (
          'Changes requested',
          application.rejectionReason ?? 'The review team has requested changes to your application. Contact support for next steps.',
        ),
        ApplicationStatus.draft => ('', ''),
      };
      return _glassCard(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.cardTitle,
                  fontWeight: FontWeight.w700,
                  color: text,
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Text(
                message,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  height: 1.5,
                  color: muted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final creatorAgreement = _legalDocuments[LegalDocType.creatorAgreement]!;
    final terms = _legalDocuments[LegalDocType.termsOfService]!;
    final privacy = _legalDocuments[LegalDocType.privacyPolicy]!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Your details', text),
        const SizedBox(height: AppSpacing.s),
        Text(
          'Add your details and review the agreements. An admin will verify your application.',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            height: 1.5,
            color: muted,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        _glassCard(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _legalNameController,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: const InputDecoration(
                    labelText: 'Legal name',
                    hintText: 'Your full legal name',
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                TextField(
                  controller: _displayNameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Creator name',
                    hintText: 'How your name appears to listeners',
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                TextField(
                  controller: _bioController,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Short bio (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                DropdownButtonFormField<String>(
                  key: ValueKey(_category),
                  initialValue: _category.isEmpty ? null : _category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  isExpanded: true,
                  items: [
                    for (final name in {
                      ..._categories,
                      if (_category.isNotEmpty) _category,
                    })
                      DropdownMenuItem(
                        value: name,
                        child: Text(name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _category = value);
                  },
                ),
                const SizedBox(height: AppSpacing.m),
                _agreementTile(
                  document: creatorAgreement,
                  accepted: _creatorAgreementAccepted,
                  onChanged: (value) => setState(
                    () => _creatorAgreementAccepted = value ?? false,
                  ),
                ),
                _agreementTile(
                  document: terms,
                  accepted: _termsAccepted,
                  onChanged: (value) =>
                      setState(() => _termsAccepted = value ?? false),
                ),
                _agreementTile(
                  document: privacy,
                  accepted: _privacyAccepted,
                  onChanged: (value) =>
                      setState(() => _privacyAccepted = value ?? false),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _agreementTile({
    required LegalDocument document,
    required bool accepted,
    required ValueChanged<bool?> onChanged,
  }) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: accepted,
      onChanged: onChanged,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(document.title, style: const TextStyle(fontSize: 14)),

      secondary: TextButton(
        onPressed: () => _showLegalDocument(document),
        child: const Text('Read'),
      ),
    );
  }

  Future<void> _showLegalDocument(LegalDocument document) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.l,
            AppSpacing.s,
            AppSpacing.l,
            AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                document.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text('Version ${document.version}'),
              const SizedBox(height: AppSpacing.m),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    document.contentMd,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(height: 1.55),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── CTA ───────────────────────────────────────────────────────────

  Widget _buildCta() {
    final applicationIsEditable =
        _application == null || _application!.status == ApplicationStatus.draft;
    if (_applicationLoading ||
        !applicationIsEditable ||
        _applicationError != null) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: double.infinity,
      height: 46,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: AppGradients.primary,
            borderRadius: BorderRadius.circular(AppRadius.button),
            boxShadow: AppShadows.buttonPrimary(AppColors.eco),
          ),
          child: InkWell(
            onTap: _applicationLoading || _submittingApplication
                ? null
                : _submitApplication,
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: Center(
              child: _submittingApplication
                  ? const SizedBox(width: 22, height: 22, child: SkeletonBusy())
                  : const Text(
                      'Submit for review',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.button,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Shared helpers ────────────────────────────────────────────────

  Widget _sectionTitle(String title, Color text) {
    return Text(
      title,
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.section,
        fontWeight: FontWeight.w700,
        color: text,
      ),
    );
  }

  Widget _glassCard({required Widget child}) => SurfaceCard(child: child);
}
