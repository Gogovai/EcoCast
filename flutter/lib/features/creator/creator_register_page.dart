import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/creator_application_repository.dart';
import '../../repositories/creator_repository.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/category_chip.dart';
import '../../core/widgets/horizontal_scroll.dart';
import '../../core/widgets/live_badge.dart';
import '../../core/widgets/surface_card.dart';
import '../../core/widgets/waveform_bars.dart';
import '../../repositories/legal_repository.dart';
import 'creator_data.dart';

/// Creator Center — where listeners upgrade to Creator accounts.
///
/// There is no React equivalent for this screen (React's onboarding only has
/// a bare SetupScreen), so this is a new, richer take: a premium hero card,
/// benefits grid, requirements checklist, selectable creator categories,
/// podcast + live-streaming previews, verification information, the Creator
/// Economy + an illustrative earnings overview, and an approval-based
/// application form.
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
  List<CreatorBenefit> _benefits = [];
  List<String> _requirements = [];
  List<String> _categories = [];
  List<String> _verificationSteps = [];
  List<EconomyStat> _economyStats = [];
  List<EarningsRow> _earningsRows = [];
  String _earningsTotal = '';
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
    _loadData();
    _loadApplication();
  }

  @override
  void dispose() {
    _legalNameController.dispose();
    _displayNameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final repo = ref.read(creatorRepositoryProvider);
    final results = await Future.wait([
      repo.getBenefits(),
      repo.getRequirements(),
      repo.getCreatorCategories(),
      repo.getVerificationSteps(),
      repo.getEconomyStats(),
      repo.getEarningsRows(),
    ]);
    if (!mounted) return;
    setState(() {
      _benefits = results[0] as List<CreatorBenefit>;
      _requirements = results[1] as List<String>;
      _categories = results[2] as List<String>;
      _verificationSteps = results[3] as List<String>;
      _economyStats = results[4] as List<EconomyStat>;
      _earningsRows = results[5] as List<EarningsRow>;
      _earningsTotal = repo.getEarningsTotal();
      if (_application == null && _categories.isNotEmpty) {
        _category = _categories.first;
      }
    });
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
        _applicationError =
            'Could not load your application and required agreements. Check your connection and try again.';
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppConstants.phoneShellMaxWidth,
        ),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.s,
            AppSpacing.xl,
            AppSpacing.xxxl,
          ),
          children: [
            _buildHero(),
            const SizedBox(height: AppSpacing.xxl),

            _buildBenefits(isDark, text, muted),
            const SizedBox(height: AppSpacing.xxl),

            _buildRequirements(isDark, text, muted),
            const SizedBox(height: AppSpacing.xxl),

            _buildCategories(isDark),
            const SizedBox(height: AppSpacing.xxl),

            _buildPreviews(isDark, text, muted),
            const SizedBox(height: AppSpacing.xxl),

            _buildVerification(isDark, text, muted),
            const SizedBox(height: AppSpacing.xxl),

            _buildEconomy(isDark, text, muted),
            const SizedBox(height: AppSpacing.xxl),

            _buildEarnings(isDark, text, muted),
            const SizedBox(height: AppSpacing.xxl),

            _buildApplicationForm(text, muted),
            const SizedBox(height: AppSpacing.xxl),

            _buildCta(),
          ],
        ),
      ),
    );
  }

  // ── Premium hero card ─────────────────────────────────────────────

  Widget _buildHero() {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: AppGradients.wallet,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.cardRaised,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // PRO badge
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.m,
              vertical: AppSpacing.xsPlus,
            ),
            decoration: BoxDecoration(
              color: AppColors.eco.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AppRadius.circle),
              border: Border.all(color: AppColors.eco.withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.workspace_premium_rounded,
                  color: AppColors.eco,
                  size: AppIconSizes.compact,
                ),
                const SizedBox(width: AppSpacing.xsPlus),
                Text(
                  'CREATOR PRO',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w800,
                    letterSpacing: AppTypography.trackingWider,
                    color: AppColors.ecoLight,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.l),

          Text(
            'Turn your voice\ninto income.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleL,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: AppTypography.trackingTightSmall,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: AppSpacing.sPlus),

          Text(
            'Publish podcasts, host live rooms, and get paid by your '
            'listeners — all from one app.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              height: 1.5,
              color: AppColors.onImageSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          // Mini waveform flourish
          const WaveformBars(count: 14, color: AppColors.eco, height: 26),
        ],
      ),
    );
  }

  // ── Benefits grid ─────────────────────────────────────────────────

  Widget _buildBenefits(bool isDark, Color text, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Why become a creator', text),
        const SizedBox(height: AppSpacing.m),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - AppSpacing.s) / 2;
            return Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: [
                for (final benefit in _benefits)
                  _BenefitCard(
                    width: width,
                    text: text,
                    muted: muted,
                    benefit: benefit,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  // ── Requirements ──────────────────────────────────────────────────

  Widget _buildRequirements(bool isDark, Color text, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Requirements', text),
        const SizedBox(height: AppSpacing.m),
        _glassCard(
          child: Column(
            children: [
              for (final requirement in _requirements)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.l,
                    vertical: AppSpacing.mPlus,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.eco.withValues(alpha: 0x18 / 255),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: AppColors.eco,
                          size: AppIconSizes.compact,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.mPlus),
                      Expanded(
                        child: Text(
                          requirement,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w500,
                            color: text,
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
    );
  }

  // ── Creator categories ────────────────────────────────────────────

  Widget _buildCategories(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          'Pick your category',
          isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
        ),
        const SizedBox(height: AppSpacing.m),
        HorizontalScroll(
          children: [
            for (final category in _categories)
              CategoryChip(
                label: category,
                selected: _category == category,
                isDark: isDark,
                onTap: () => setState(() => _category = category),
              ),
          ],
        ),
      ],
    );
  }

  // ── Podcast + live previews ───────────────────────────────────────

  Widget _buildPreviews(bool isDark, Color text, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('What you can create', text),
        const SizedBox(height: AppSpacing.m),
        _PodcastPreviewCard(text: text, muted: muted),
        const SizedBox(height: AppSpacing.s),
        _LivePreviewCard(text: text, muted: muted),
      ],
    );
  }

  // ── Verification information ──────────────────────────────────────

  Widget _buildVerification(bool isDark, Color text, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Verification', text),
        const SizedBox(height: AppSpacing.m),
        _glassCard(
          child: Column(
            children: [
              for (var i = 0; i < _verificationSteps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.l,
                    vertical: AppSpacing.m,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.indigo.withValues(alpha: 0x14 / 255),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            fontWeight: FontWeight.w800,
                            color: AppColors.indigo,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.mPlus),
                      Expanded(
                        child: Text(
                          _verificationSteps[i],
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w500,
                            color: text,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: muted,
                        size: AppIconSizes.chevron,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Creator Economy overview ──────────────────────────────────────

  Widget _buildEconomy(bool isDark, Color text, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Creator Economy', text),
        const SizedBox(height: AppSpacing.m),
        _glassCard(
          child: Row(
            children: [
              for (var i = 0; i < _economyStats.length; i++) ...[
                if (i > 0)
                  Container(
                    width: 1,
                    height: 44,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
                    child: Column(
                      children: [
                        Text(
                          _economyStats[i].value,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.titleS,
                            fontWeight: FontWeight.w800,
                            letterSpacing: AppTypography.trackingTightSmall,
                            color: text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _economyStats[i].label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.caption,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ── Earnings overview ─────────────────────────────────────────────

  Widget _buildEarnings(bool isDark, Color text, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Earnings overview', text),
        const SizedBox(height: AppSpacing.m),
        _glassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.l,
                  AppSpacing.l,
                  AppSpacing.l,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Example month',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          color: muted,
                        ),
                      ),
                    ),
                    Text(
                      _earningsTotal,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.titleS,
                        fontWeight: FontWeight.w800,
                        color: AppColors.eco,
                      ),
                    ),
                  ],
                ),
              ),
              for (final row in _earningsRows)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.l,
                    AppSpacing.s,
                    AppSpacing.l,
                    AppSpacing.s,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: row.color.withValues(alpha: 0x14 / 255),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Icon(
                          row.icon,
                          color: row.color,
                          size: AppIconSizes.compact,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.mPlus),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.label,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.body,
                                fontWeight: FontWeight.w600,
                                color: text,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xsPlus),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppRadius.micro,
                              ),
                              child: SizedBox(
                                height: 3,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ColoredBox(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.1)
                                          : Colors.black.withValues(
                                              alpha: 0.08,
                                            ),
                                    ),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: row.percent,
                                        child: ColoredBox(color: row.color),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                      Text(
                        row.value,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.cardTitle,
                          fontWeight: FontWeight.w700,
                          color: text,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildApplicationForm(Color text, Color muted) {
    if (_applicationLoading) {
      return const Center(child: CircularProgressIndicator());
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
          application.rejectionReason ??
              'The review team has requested changes to your application. Contact support for next steps.',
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
        _sectionTitle('Apply to become a creator', text),
        const SizedBox(height: AppSpacing.s),
        Text(
          'Complete your details and accept the current agreements. Your application will be reviewed before creator features are enabled.',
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
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Short bio (optional)',
                    alignLabelWithHint: true,
                  ),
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
      title: Text(document.title),
      subtitle: Text('Version ${document.version}'),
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
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(height: 1.55),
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
    if (!applicationIsEditable || _applicationError != null) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: double.infinity,
      height: AppSpacing.authButtonHeight,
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
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Submit application for review',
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

// ── Benefit tile ────────────────────────────────────────────────────

class _BenefitCard extends StatelessWidget {
  const _BenefitCard({
    required this.width,
    required this.text,
    required this.muted,
    required this.benefit,
  });

  final double width;
  final Color text;
  final Color muted;
  final CreatorBenefit benefit;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: SurfaceCard(
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: benefit.color.withValues(alpha: 0x14 / 255),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(
                benefit.icon,
                color: benefit.color,
                size: AppIconSizes.action,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              benefit.title,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w700,
                color: text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              benefit.subtitle,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Podcast upload preview ──────────────────────────────────────────

class _PodcastPreviewCard extends StatelessWidget {
  const _PodcastPreviewCard({required this.text, required this.muted});

  final Color text;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.indigo.withValues(alpha: 0x14 / 255),
                    borderRadius: BorderRadius.circular(AppRadius.thumb),
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    color: AppColors.indigo,
                    size: AppIconSizes.nav,
                  ),
                ),
                const SizedBox(width: AppSpacing.mPlus),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Upload podcasts',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          fontWeight: FontWeight.w700,
                          color: text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'MP3, WAV, AAC · up to 4 hours',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.cloud_upload_outlined,
                  color: AppColors.indigo,
                  size: AppIconSizes.action,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Live streaming preview ──────────────────────────────────────────

class _LivePreviewCard extends StatelessWidget {
  const _LivePreviewCard({required this.text, required this.muted});

  final Color text;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const LiveBadge(),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Text(
                    'Host live rooms',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                      color: text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.m),
            Row(
              children: [
                const WaveformBars(
                  count: 8,
                  color: AppColors.coral,
                  height: 22,
                  minimal: true,
                ),
                const SizedBox(width: AppSpacing.l),
                Expanded(
                  child: Text(
                    'Talk to thousands of listeners in real time, '
                    'with reactions and tips flowing in.',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      height: 1.5,
                      color: muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
