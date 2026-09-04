library;

/// Creator Verification — verification levels (Normal / Verified / Premium
/// Verified), progress checklist, document uploads (private Storage bucket),
/// selfie identity check, premium subscription (Stripe checkout), benefits,
/// blue-badge preview and creator-level preview.
///
/// Premium glass design, fully light/dark adaptive and responsive (level
/// tiers + benefit grids reflow with width). Document uploads, submission
/// state and premium checkout run through real repositories
/// (`VerificationRepository` / `PaymentRepository`); tier/benefit copy stays
/// on the presentation constants.

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/animations/app_animations.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/surface_card.dart';
import '../../core/widgets/waveform_bars.dart';
import '../../repositories/creator_repository.dart';
import '../../repositories/payment_repository.dart';
import '../../repositories/verification_repository.dart';
import 'creator_verification_data.dart';

class CreatorVerificationPage extends ConsumerStatefulWidget {
  const CreatorVerificationPage({super.key});

  @override
  ConsumerState<CreatorVerificationPage> createState() =>
      _CreatorVerificationPageState();
}

class _CreatorVerificationPageState
    extends ConsumerState<CreatorVerificationPage> {
  List<VerificationLevel> _levels = const [];
  List<VerificationStep> _steps = const [];
  List<DocumentSlot> _documents = const [];
  List<VerificationBenefit> _benefits = const [];
  List<CreatorTier> _tiers = const [];
  VerificationLevel? _selected;
  bool _yearly = false;
  bool _loading = true;
  bool _uploading = false;
  int _currentTierLevel = 0;
  double _currentXp = 0;
  VerificationSubmission? _verification;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(creatorRepositoryProvider);
    final verificationRepo = ref.read(verificationRepositoryProvider);
    final results = await Future.wait([
      repo.getVerificationLevels(),
      repo.getVerificationProgress(),
      repo.getDocumentSlots(),
      repo.getVerificationBenefits(),
      repo.getCreatorTiers(),
      verificationRepo.getSubmission(),
    ]);
    if (!mounted) return;
    setState(() {
      _levels = results[0] as List<VerificationLevel>;
      _steps = results[1] as List<VerificationStep>;
      _documents = results[2] as List<DocumentSlot>;
      _benefits = results[3] as List<VerificationBenefit>;
      _tiers = results[4] as List<CreatorTier>;
      _verification = results[5] as VerificationSubmission;
      _selected = _levels.length > 1 ? _levels[1] : _levels.firstOrNull;
      _currentTierLevel = repo.getCurrentTierLevel();
      _currentXp = repo.getCurrentXp();
      _loading = false;
    });
  }

  Future<void> _loadVerification() async {
    final submission =
        await ref.read(verificationRepositoryProvider).getSubmission();
    if (!mounted) return;
    setState(() => _verification = submission);
  }

  // ── Real actions ──────────────────────────────────────────────────

  static const XTypeGroup _documentTypes = XTypeGroup(
    label: 'Documents',
    extensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
  );

  static const XTypeGroup _selfieTypes = XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp'],
  );

  static String _mimeFor(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'pdf' => 'application/pdf',
      _ => 'application/octet-stream',
    };
  }

  bool _isUploaded(DocumentSlot doc) =>
      _verification?.hasDocument(doc.documentType) ?? doc.uploaded;

  String? _documentStatusLabel(DocumentSlot doc) {
    final sub = _verification;
    if (sub == null) return doc.uploaded ? 'UPLOADED' : null;
    if (sub.isDocumentApproved(doc.documentType)) return 'APPROVED';
    if (sub.hasDocument(doc.documentType)) return 'UNDER REVIEW';
    return null;
  }

  Future<void> _uploadDocument(DocumentSlot doc) async {
    if (_uploading) return;
    final messenger = ScaffoldMessenger.of(context);
    final file = await openFile(acceptedTypeGroups: const [_documentTypes]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _uploading = true);
    try {
      await ref.read(verificationRepositoryProvider).uploadDocument(
            documentType: doc.documentType,
            fileName: file.name,
            bytes: bytes,
            mimeType: _mimeFor(file.name),
          );
      await _loadVerification();
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${doc.title} uploaded — pending review'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Upload failed — please try again'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _startIdentityCheck() async {
    if (_uploading) return;
    final messenger = ScaffoldMessenger.of(context);
    final file = await openFile(acceptedTypeGroups: const [_selfieTypes]);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _uploading = true);
    try {
      await ref.read(verificationRepositoryProvider).uploadDocument(
            documentType: 'selfie',
            fileName: file.name,
            bytes: bytes,
            mimeType: _mimeFor(file.name),
          );
      await _loadVerification();
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Selfie submitted — identity check in progress'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Upload failed — please try again'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _submitVerification() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(verificationRepositoryProvider).submit();
      await _loadVerification();
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Verification submitted — review usually takes under 48 hours'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not submit — upload your documents first'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _subscribePremium() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final url = await ref
          .read(paymentRepositoryProvider)
          .createPremiumCheckout(yearly: _yearly);
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not open the payment page'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } on PaymentUnavailableException catch (e) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  String get _ctaLabel {
    final level = _selected;
    if (level?.isPremium ?? false) return 'Upgrade to Premium';
    return switch (_verification?.status) {
      VerificationStatus.submitted => 'Under Review',
      VerificationStatus.approved => 'Verified ✓',
      VerificationStatus.rejected => 'Resubmit Verification',
      _ => 'Start Verification',
    };
  }

  /// Checklist steps with `done` derived from the live submission state
  /// (demo-mode defaults are only used before the submission loads).
  List<VerificationStep> get _effectiveSteps {
    final sub = _verification;
    final docsUploaded = sub != null
        ? sub.documents.any((d) => d.status != 'rejected')
        : _documents.any((d) => d.uploaded);
    final selfieUploaded = sub?.hasDocument('selfie') ?? false;
    final status = sub?.status;
    final submitted = status == VerificationStatus.submitted ||
        status == VerificationStatus.approved ||
        status == VerificationStatus.rejected;
    final approved = status == VerificationStatus.approved;

    return [
      for (final step in _steps)
        VerificationStep(
          title: step.title,
          subtitle: step.subtitle,
          icon: step.icon,
          color: step.color,
          done: switch (step.title) {
            'Documents uploaded' => docsUploaded,
            'Identity check' => selfieUploaded,
            'Human review' => submitted,
            'Badge goes live' => approved,
            _ => step.done,
          },
        ),
    ];
  }

  double get _progress {
    final steps = _effectiveSteps;
    if (steps.isEmpty) return 0;
    return steps.where((s) => s.done).length / steps.length;
  }

  int get _doneCount => _effectiveSteps.where((s) => s.done).length;

  double get _levelProgress {
    if (_tiers.isEmpty) return 0;
    final current = _tiers
        .firstWhere((t) => t.level == _currentTierLevel, orElse: () => _tiers.first);
    final next = _tiers.length > current.level ? _tiers[current.level] : null;
    if (next == null) return 1;
    final span = next.minXp - current.minXp;
    if (span <= 0) return 1;
    return ((_currentXp - current.minXp) / span).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    if (_loading || _selected == null) {
      return Center(
        child: CircularProgressIndicator(
          color: AppColors.eco,
          strokeWidth: 2.5,
          backgroundColor: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.black.withValues(alpha: 0.05),
        ),
      );
    }

    final page = ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        AppSpacing.xxxl,
      ),
      children: [
        _buildHero(isDark),
        const SizedBox(height: AppSpacing.section),

        _section('Verification levels', 'Pick the tier for your profile',
            _buildLevels(isDark, text, muted), text, muted),
        const SizedBox(height: AppSpacing.section),

        _section('Verification progress', '$_doneCount of ${_effectiveSteps.length} steps done',
            _buildProgress(isDark, text, muted), text, muted),
        const SizedBox(height: AppSpacing.section),

        _section('Documents', '${_documents.where(_isUploaded).length} of '
            '${_documents.length} uploaded', _buildDocuments(isDark, text, muted),
            text, muted),
        const SizedBox(height: AppSpacing.section),

        _section('Identity verification', 'Confirm it is really you',
            _buildIdentity(text, muted), text, muted),
        const SizedBox(height: AppSpacing.section),

        _section('Premium subscription', 'Unlock the full badge experience',
            _buildPremium(isDark, text, muted), text, muted),
        const SizedBox(height: AppSpacing.section),

        _section('Verification benefits', 'Why every creator gets verified',
            _buildBenefits(isDark, text, muted), text, muted),
        const SizedBox(height: AppSpacing.section),

        _section('Creator level', 'Your standing on the creator ladder',
            _buildCreatorLevel(isDark, text, muted), text, muted),
        const SizedBox(height: AppSpacing.xxl),

        _buildCta(),
      ],
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppConstants.phoneShellMaxWidth),
        child: page,
      ),
    );
  }

  // ── Hero · blue badge preview ─────────────────────────────────────

  Widget _buildHero(bool isDark) {
    final level = _selected!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: AppGradients.verificationHero,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: AppColors.indigo.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Decorative glows
          Positioned(
            right: -30,
            top: -40,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.indigo.withValues(alpha: 0.35),
                    AppColors.indigo.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -20,
            bottom: -50,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.sky.withValues(alpha: 0.3),
                    AppColors.sky.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),

          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.m,
                      vertical: AppSpacing.xsPlus,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.indigo.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                      border: Border.all(
                        color: AppColors.indigo.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      'VERIFICATION',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w800,
                        letterSpacing: AppTypography.trackingWider,
                        color: AppColors.sky.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: AnimatedContainer(
                        duration: AppAnimations.press,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.m,
                          vertical: AppSpacing.xsPlus,
                        ),
                        decoration: BoxDecoration(
                          color: level.color.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(AppRadius.circle),
                          border: Border.all(
                            color: level.color.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(level.icon, size: 13, color: level.color),
                            const SizedBox(width: AppSpacing.xs),
                            Flexible(
                              child: Text(
                                level.title.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.micro,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: AppTypography.trackingWide,
                                  color: level.color,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              Text(
                'Stand out with a\nverified badge.',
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
                'Complete verification to unlock the blue badge, '
                'higher payouts and premium creator tools.',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  height: 1.5,
                  color: AppColors.onImageSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              _buildBadgePreview(level),
              const SizedBox(height: AppSpacing.xl),

              const WaveformBars(count: 14, color: AppColors.eco, height: 24),
            ],
          ),
        ],
      ),
    );
  }

  /// Live "profile preview" — avatar + name + animated badge.
  Widget _buildBadgePreview(VerificationLevel level) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          _InitialsAvatar(
            name: 'Alex Rivera',
            size: 46,
            ring: level.hasBadge,
            ringColor: level.color,
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Alex Rivera',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          fontWeight: FontWeight.w700,
                          color: AppColors.onImage,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    AnimatedSwitcher(
                      duration: AppAnimations.withReducedMotion(
                          context, AppAnimations.toggle),
                      child: _LevelBadge(
                        key: ValueKey(level.kind),
                        level: level,
                        size: 18,
                      ),
                    ),
                  ],
                ),
                Text(
                  '@alexrivera · 48.2K followers',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: AppColors.onImageSecondary,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  level.hasBadge ? 'Badge preview' : 'No badge',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImage,
                  ),
                ),
                Text(
                  level.priceLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    color: AppColors.onImageTertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Verification levels ───────────────────────────────────────────

  Widget _buildLevels(bool isDark, Color text, Color muted) {
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < _levels.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.s),
              Expanded(
                child: _buildLevelCard(_levels[i], isDark, text, muted),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.m),
        // What's included in the selected tier
        AnimatedSwitcher(
          duration: AppAnimations.withReducedMotion(context, AppAnimations.toggle),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: _buildHighlightsPanel(_selected!, text, muted),
        ),
      ],
    );
  }

  Widget _buildLevelCard(
    VerificationLevel level,
    bool isDark,
    Color text,
    Color muted,
  ) {
    final selected = level.kind == _selected!.kind;
    return GestureDetector(
      onTap: () => setState(() => _selected = level),
      child: AnimatedContainer(
        duration: AppAnimations.press,
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    level.color.withValues(alpha: isDark ? 0.22 : 0.14),
                    level.color.withValues(alpha: isDark ? 0.10 : 0.05),
                  ],
                )
              : null,
          color: selected
              ? null
              : (AppColors.surface),
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: Border.all(
            color: selected
                ? level.color.withValues(alpha: 0.7)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.09)
                    : Colors.black.withValues(alpha: 0.07)),
            width: selected ? 1.5 : 1,
          ),
          boxShadow: selected ? AppShadows.glow(level.color, alpha: 0.3, blur: 18) : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: level.color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(level.icon, size: 20, color: level.color),
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              level.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.cardTitle,
                fontWeight: FontWeight.w800,
                color: selected ? level.color : text,
              ),
            ),
            const SizedBox(height: AppSpacing.xsPlus),
            Text(
              level.tagline,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                color: muted,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: level.color.withValues(alpha: selected ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(AppRadius.s),
              ),
              child: Text(
                level.priceLabel,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w800,
                  color: selected ? level.color : muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHighlightsPanel(
    VerificationLevel level,
    Color text,
    Color muted,
  ) {
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LevelBadge(level: level, size: 16),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  'What ${level.title} includes',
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
          for (final highlight in level.highlights)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xsPlus),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: level.color.withValues(alpha: 0.16),
                    ),
                    child: Icon(Icons.check_rounded, size: 13, color: level.color),
                  ),
                  const SizedBox(width: AppSpacing.s),
                  Expanded(
                    child: Text(
                      highlight,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── Verification progress ────────────────────────────────────────

  Widget _buildProgress(bool isDark, Color text, Color muted) {
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Checklist',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ),
              Text(
                '${(_progress * 100).round()}%',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.titleS,
                  fontWeight: FontWeight.w800,
                  color: AppColors.eco,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: _progress),
            duration: AppAnimations.withReducedMotion(
              context,
              const Duration(milliseconds: 700),
            ),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.micro),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.07),
                valueColor: const AlwaysStoppedAnimation(AppColors.eco),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          for (var i = 0; i < _effectiveSteps.length; i++)
            _buildStepRow(_effectiveSteps[i], isDark, text, muted),
        ],
      ),
    );
  }

  Widget _buildStepRow(VerificationStep step, bool isDark, Color text, Color muted) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Row(
        children: [
          AnimatedContainer(
            duration: AppAnimations.press,
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: step.done
                  ? AppColors.eco.withValues(alpha: 0.15)
                  : step.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(
              step.done ? Icons.check_rounded : step.icon,
              size: 17,
              color: step.done ? AppColors.eco : step.color,
            ),
          ),
          const SizedBox(width: AppSpacing.mPlus),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.title,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w600,
                    color: text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  step.subtitle,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          if (step.done)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.s),
              ),
              child: Text(
                'DONE',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w800,
                  color: AppColors.eco,
                ),
              ),
            )
          else
            Text(
              'Pending',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: muted,
              ),
            ),
        ],
      ),
    );
  }

  // ── Documents (real uploads to the private verification bucket) ────

  Widget _buildDocuments(bool isDark, Color text, Color muted) {
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final doc in _documents)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: doc.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Icon(doc.icon, size: 18, color: doc.color),
                  ),
                  const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doc.title,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w600,
                            color: text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          doc.subtitle,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.caption,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s),
                  if (_documentStatusLabel(doc) != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (_documentStatusLabel(doc) == 'UNDER REVIEW')
                            ? AppColors.amber.withValues(alpha: 0.16)
                            : AppColors.eco.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadius.s),
                      ),
                      child: Text(
                        _documentStatusLabel(doc)!,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.micro,
                          fontWeight: FontWeight.w800,
                          color: _documentStatusLabel(doc) == 'UNDER REVIEW'
                              ? AppColors.amber
                              : AppColors.eco,
                        ),
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: _uploading ? null : () => _uploadDocument(doc),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.m,
                          vertical: AppSpacing.xsPlus,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.indigo.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(AppRadius.s),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_uploading)
                              const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.indigo,
                                ),
                              )
                            else
                              const Icon(Icons.upload_rounded, size: 13, color: AppColors.indigo),
                            const SizedBox(width: 4),
                            Text(
                              _uploading ? 'Uploading…' : 'Upload',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.caption,
                                fontWeight: FontWeight.w800,
                                color: AppColors.indigo,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.s),
          Row(
            children: [
              const Icon(Icons.lock_rounded, size: 13, color: AppColors.amber),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Files are encrypted and reviewed by our team only.',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: muted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Identity verification (selfie upload) ────────────────────────

  Widget _buildIdentity(Color text, Color muted) {
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        children: [
          // Face-scan illustration
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: AppGradients.verifiedBadge,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.sky.withValues(alpha: 0.5)),
              boxShadow: AppShadows.glow(AppColors.sky, alpha: 0.35, blur: 24),
            ),
            child: const Icon(
              Icons.face_retouching_natural_rounded,
              size: 34,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          Text(
            'Confirm it is really you',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.bodyL,
              fontWeight: FontWeight.w800,
              color: text,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'A quick selfie match against your document photo.\nTakes about 2 minutes and is fully secure.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              height: 1.5,
              color: muted,
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          SizedBox(
            width: double.infinity,
            height: AppSpacing.secondaryButtonHeight,
            child: Material(
              color: Colors.transparent,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: AppGradients.primary,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  boxShadow: AppShadows.buttonSmall(AppColors.eco),
                ),
                child: InkWell(
                  onTap: _uploading ? null : _startIdentityCheck,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  child: Center(
                    child: _uploading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _verification?.hasDocument('selfie') ?? false
                                ? 'Retake selfie'
                                : 'Start identity check',
                            style: const TextStyle(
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
          ),
          const SizedBox(height: AppSpacing.m),
          if (_verification?.hasDocument('selfie') ?? false)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.m,
                vertical: AppSpacing.s,
              ),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.schedule_rounded, size: 14, color: AppColors.amber),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      'Selfie submitted — identity check in progress',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w600,
                        color: AppColors.amber,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.schedule_rounded, size: 13, color: AppColors.amber),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'Available now · result in minutes',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: muted,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  // ── Premium subscription ──────────────────────────────────────────

  Widget _buildPremium(bool isDark, Color text, Color muted) {
    final premiumSelected = _selected!.isPremium;
    final price = _yearly ? '\$49.99' : '\$4.99';
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.l),
      shadow: premiumSelected
          ? AppShadows.glow(AppColors.gold, alpha: 0.25, blur: 24)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: const Icon(
                  Icons.diamond_rounded,
                  size: 20,
                  color: AppColors.gold,
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EchoCast Premium',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        fontWeight: FontWeight.w800,
                        color: text,
                      ),
                    ),
                    Text(
                      'Premium Verified badge & perks',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (_yearly)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AppRadius.s),
                  ),
                  child: Text(
                    '2 MONTHS FREE',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w800,
                      color: AppColors.gold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),

          // Billing toggle
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(AppRadius.m),
            ),
            child: Row(
              children: [
                _buildBillingSegment('Monthly', !_yearly, isDark, () {
                  setState(() => _yearly = false);
                }),
                _buildBillingSegment('Yearly', _yearly, isDark, () {
                  setState(() => _yearly = true);
                }),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.l),

          // Price
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedSwitcher(
                duration: AppAnimations.withReducedMotion(
                    context, AppAnimations.toggle),
                child: Text(
                  price,
                  key: ValueKey(price),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.headlineM,
                    fontWeight: FontWeight.w800,
                    letterSpacing: AppTypography.trackingTightSmall,
                    color: AppColors.gold,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  _yearly ? '/ year' : '/ month',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: muted,
                  ),
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  'Cancel anytime',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),

          for (final perk in const [
            'Premium badge with golden glow',
            '2× payout limits & lower fees',
            'Early access to new features',
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, size: 15, color: AppColors.gold),
                  const SizedBox(width: AppSpacing.s),
                  Expanded(
                    child: Text(
                      perk,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.l),

          SizedBox(
            width: double.infinity,
            height: AppSpacing.primaryButtonHeight,
            child: Material(
              color: Colors.transparent,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: AppGradients.premiumBadge,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.6)),
                  boxShadow: AppShadows.buttonSmall(AppColors.gold),
                ),
                child: InkWell(
                  onTap: _subscribePremium,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  child: const Center(
                    child: Text(
                      'Subscribe to Premium',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.button,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBillingSegment(
    String label,
    bool selected,
    bool isDark,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppAnimations.press,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sPlus),
          decoration: BoxDecoration(
            color: selected
                ? (isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.m - 4),
            boxShadow: selected ? AppShadows.card : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.cardTitle,
              fontWeight: FontWeight.w700,
              color: selected
                  ? (AppColors.textPrimary)
                  : AppColors.darkTextSecondary,
            ),
          ),
        ),
      ),
    );
  }


  // ── Verification benefits ────────────────────────────────────────

  Widget _buildBenefits(bool isDark, Color text, Color muted) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 560 ? 4 : 2;
        final width =
            (constraints.maxWidth - (columns - 1) * AppSpacing.s) / columns;
        return Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final benefit in _benefits)
              SizedBox(
                width: width,
                child: _BenefitTile(
                  benefit: benefit,
                  text: text,
                  muted: muted,
                ),
              ),
          ],
        );
      },
    );
  }

  // ── Creator level preview ────────────────────────────────────────

  Widget _buildCreatorLevel(bool isDark, Color text, Color muted) {
    if (_tiers.isEmpty) return const SizedBox.shrink();
    final current = _tiers.firstWhere(
      (t) => t.level == _currentTierLevel,
      orElse: () => _tiers.first,
    );
    final next = _tiers.length > current.level ? _tiers[current.level] : null;
    final xpLabel = next == null
        ? '${_currentXp.round()} XP'
        : '${_currentXp.round()} / ${next.minXp} XP';

    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: AppGradients.primary,
                  shape: BoxShape.circle,
                  boxShadow: AppShadows.buttonSmall(AppColors.eco),
                ),
                child: Center(
                  child: Text(
                    '${current.level}',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleM,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      current.name,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.bodyL,
                        fontWeight: FontWeight.w800,
                        color: text,
                      ),
                    ),
                    Text(
                      'Level ${current.level} of ${_tiers.length} · '
                      '${next == null ? 'Max level' : 'Next: ${next.name}'}',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                xpLabel,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.cardTitle,
                  fontWeight: FontWeight.w800,
                  color: AppColors.eco,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: _levelProgress),
            duration: AppAnimations.withReducedMotion(
              context,
              const Duration(milliseconds: 700),
            ),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.micro),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.07),
                valueColor: const AlwaysStoppedAnimation(AppColors.eco),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          Row(
            children: [
              for (var i = 0; i < _tiers.length; i++) ...[
                if (i > 0)
                  Expanded(
                    child: Container(
                      height: 2,
                      color: i <= current.level - 1
                          ? AppColors.eco.withValues(alpha: 0.5)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.08)),
                    ),
                  ),
                _TierDot(
                  tier: _tiers[i],
                  reached: _tiers[i].level <= current.level,
                  isCurrent: _tiers[i].level == current.level,
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          Row(
            children: [
              for (final tier in _tiers)
                Expanded(
                  child: Text(
                    'L${tier.level}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w700,
                      color: tier.level <= current.level
                          ? AppColors.eco
                          : muted,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── CTA ──────────────────────────────────────────────────────────

  void _onCtaPressed() {
    final level = _selected;
    if (level?.isPremium ?? false) {
      _subscribePremium();
      return;
    }
    if (_verification?.status == VerificationStatus.approved) return;
    _submitVerification();
  }

  Widget _buildCta() {
    final level = _selected!;
    final label = _ctaLabel;
    final disabled =
        _verification?.status == VerificationStatus.submitted ||
        _verification?.status == VerificationStatus.approved;
    return SizedBox(
      width: double.infinity,
      height: AppSpacing.primaryButtonHeight,
      child: Opacity(
        opacity: disabled ? 0.6 : 1,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient:
                  level.isPremium ? AppGradients.premiumBadge : AppGradients.primary,
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: level.isPremium
                  ? Border.all(color: AppColors.gold.withValues(alpha: 0.5))
                  : null,
              boxShadow: AppShadows.buttonPrimary(
                level.isPremium ? AppColors.gold : AppColors.eco,
              ),
            ),
            child: InkWell(
              onTap: disabled ? null : _onCtaPressed,
              borderRadius: BorderRadius.circular(AppRadius.button),
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.button,
                    fontWeight: FontWeight.w800,
                    color: level.isPremium ? Colors.black : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Shared helpers ───────────────────────────────────────────────

  Widget _section(
    String title,
    String subtitle,
    Widget child,
    Color text,
    Color muted,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.section,
            fontWeight: FontWeight.w800,
            letterSpacing: AppTypography.trackingTightSmall,
            color: text,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.meta,
            color: muted,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        child,
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Local presentation helpers
// ═══════════════════════════════════════════════════════════════════

class _InitialsAvatar extends StatelessWidget {
  const _InitialsAvatar({
    required this.name,
    this.size = 44,
    this.ring = false,
    this.ringColor = AppColors.sky,
  });

  final String name;
  final double size;
  final bool ring;
  final Color ringColor;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .split(' ')
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.indigo, AppColors.coral],
        ),
        shape: BoxShape.circle,
        border: ring
            ? Border.all(color: ringColor, width: 2)
            : Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1.5),
        boxShadow: ring ? AppShadows.glow(ringColor, alpha: 0.4, blur: 14) : null,
      ),
      child: Center(
        child: Text(
          initials,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: size * 0.36,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// The blue (verified) / gold (premium) badge on the profile preview.
class _LevelBadge extends StatelessWidget {
  const _LevelBadge({super.key, required this.level, this.size = 18});

  final VerificationLevel level;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!level.hasBadge) return const SizedBox.shrink();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: level.isPremium
            ? AppGradients.premiumBadge
            : AppGradients.verifiedBadge,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 1.2),
        boxShadow: AppShadows.glow(
          level.isPremium ? AppColors.gold : AppColors.sky,
          alpha: 0.45,
          blur: 10,
        ),
      ),
      child: Icon(
        level.isPremium ? Icons.workspace_premium_rounded : Icons.check_rounded,
        size: size * 0.62,
        color: Colors.white,
      ),
    );
  }
}
class _BenefitTile extends StatelessWidget {
  const _BenefitTile({
    required this.benefit,
    required this.text,
    required this.muted,
  });

  final VerificationBenefit benefit;
  final Color text;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: benefit.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(benefit.icon, size: 18, color: benefit.color),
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
              height: 1.4,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _TierDot extends StatelessWidget {
  const _TierDot({
    required this.tier,
    required this.reached,
    required this.isCurrent,
  });

  final CreatorTier tier;
  final bool reached;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final size = isCurrent ? 24.0 : 14.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: reached ? AppColors.eco : Colors.transparent,
        border: Border.all(
          color: reached ? AppColors.eco : AppColors.darkTextSecondary,
          width: isCurrent ? 3 : 1.5,
        ),
      ),
      child: reached
          ? Text(
              '${tier.level}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: size * 0.42,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            )
          : null,
    );
  }
}
