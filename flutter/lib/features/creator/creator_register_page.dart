import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/router/app_routes.dart';
import '../../repositories/authentication_repository.dart';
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
import 'creator_data.dart';

/// Creator Center — where listeners upgrade to Creator accounts.
///
/// There is no React equivalent for this screen (React's onboarding only has
/// a bare SetupScreen), so this is a new, richer take: a premium hero card,
/// benefits grid, requirements checklist, selectable creator categories,
/// podcast + live-streaming previews, verification information, the Creator
/// Economy + an illustrative earnings overview, and a "Create Creator
/// Account" CTA. Glass cards throughout, fully light/dark adaptive, mock
/// data only — no APIs connected. Creator activation happens exclusively from
/// here (never during signup).
class CreatorRegisterPage extends ConsumerStatefulWidget {
  const CreatorRegisterPage({super.key});

  @override
  ConsumerState<CreatorRegisterPage> createState() => _CreatorRegisterPageState();
}

class _CreatorRegisterPageState extends ConsumerState<CreatorRegisterPage> {
  String _category = '';
  List<CreatorBenefit> _benefits = [];
  List<String> _requirements = [];
  List<String> _categories = [];
  List<String> _verificationSteps = [];
  List<EconomyStat> _economyStats = [];
  List<EarningsRow> _earningsRows = [];
  String _earningsTotal = '';

  @override
  void initState() {
    super.initState();
    _loadData();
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
      _category = _categories.isNotEmpty ? _categories.first : '';
    });
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  bool _activating = false;

  /// Activates the signed-in user as a Creator via the `become_creator`
  /// RPC, then returns to Home so the creator features unlock.
  Future<void> _createAccount() async {
    if (_activating) return;
    setState(() => _activating = true);
    try {
      final ok = await ref.read(creatorRepositoryProvider).activateCreator();
      if (!mounted) return;
      if (ok) {
        // activateCreator already verified `users.role` persisted; re-emit
        // the refreshed user so every creator gate (Settings → Creator
        // Center, Go Live, wallet, router guards) unlocks immediately —
        // no sign-out/sign-in required.
        await ref.read(authUserProvider.notifier).refreshCurrentUser();
        if (!mounted) return;
        _toast(context, 'Creator account activated — welcome aboard!');
        context.go(AppRoutes.home);
      } else {
        _toast(context, 'Could not activate your creator account. Please try again.');
      }
    } catch (_) {
      if (mounted) {
        _toast(context, 'Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _activating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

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
              border: Border.all(
                color: AppColors.eco.withValues(alpha: 0.45),
              ),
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
          const WaveformBars(
            count: 14,
            color: AppColors.eco,
            height: 26,
          ),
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
        _sectionTitle('Pick your category', isDark
            ? AppColors.darkTextPrimary
            : AppColors.lightTextPrimary),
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
                              borderRadius: BorderRadius.circular(AppRadius.micro),
                              child: SizedBox(
                                height: 3,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ColoredBox(
                                      color: isDark
                                          ? Colors.white
                                              .withValues(alpha: 0.1)
                                          : Colors.black
                                              .withValues(alpha: 0.08),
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

  // ── CTA ───────────────────────────────────────────────────────────

  Widget _buildCta() {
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
            onTap: _createAccount,
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: Center(
              child: _activating
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Create Creator Account',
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
  const _PodcastPreviewCard({
    required this.text,
    required this.muted,
  });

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
  const _LivePreviewCard({
    required this.text,
    required this.muted,
  });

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
