import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/patron_repository.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Patron Program Page — Podbean-style recurring fan funding
//
// Creator view: manage tiers, view patrons, earnings summary.
// Listener view: browse tiers, subscribe, manage subscriptions.
// ═══════════════════════════════════════════════════════════════════════════

class PatronProgramPage extends ConsumerStatefulWidget {
  const PatronProgramPage({super.key, this.creatorId});

  /// If null, the signed-in user is assumed to be the creator (studio mode).
  final String? creatorId;

  @override
  ConsumerState<PatronProgramPage> createState() => _PatronProgramPageState();
}

class _PatronProgramPageState extends ConsumerState<PatronProgramPage> {
  bool _isCreator = false;
  bool _loading = true;
  String? _error;
  List<PatronTier> _tiers = [];
  List<PatronSubscription> _patrons = [];
  List<PatronSubscription> _mySubscriptions = [];
  int _totalPatrons = 0;
  int _monthlyEarnings = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  PatronRepository get _repo => ref.read(patronRepositoryProvider);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final creatorId = widget.creatorId;
      if (creatorId != null) {
        // Listener browsing a creator's tiers.
        _isCreator = false;
        _tiers = await _repo.getCreatorTiers(creatorId);
        _mySubscriptions = await _repo.getMySubscriptions();
      } else {
        // Creator managing their own program.
        _isCreator = true;
        _tiers = await _repo.getMyTiers();
        _patrons = await _repo.getCreatorPatrons('');
        _totalPatrons = await _repo.getCreatorPatronCount('');
        _monthlyEarnings = await _repo.getCreatorPatronEarnings('');
      }
    } catch (e) {
      _error = 'Something went wrong. Please try again.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: false,
        title: Text(
          _isCreator ? 'Patron Program' : 'Support ${'Creator'}',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.headlineS,
            fontWeight: FontWeight.w800,
            letterSpacing: AppTypography.trackingTight,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          if (_isCreator)
            IconButton(
              icon: const Icon(Icons.add_rounded, color: AppColors.eco),
              onPressed: _showCreateTierSheet,
            ),
        ],
      ),
      body: _loading
          ? ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                SkeletonBlock(width: 180, height: 18),
                SizedBox(height: 16),
                SkeletonBlock(height: 100, radius: AppRadius.l),
                SizedBox(height: 12),
                SkeletonBlock(height: 100, radius: AppRadius.l),
                SizedBox(height: 12),
                SkeletonBlock(height: 100, radius: AppRadius.l),
              ],
            )
          : _error != null
              ? _buildError()
              : RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.eco,
                  backgroundColor: AppColors.surface,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      if (_isCreator) ...[
                        SliverToBoxAdapter(child: _buildEarningsCard()),
                        SliverToBoxAdapter(child: _buildPatronCountCard()),
                      ],
                      SliverToBoxAdapter(child: _buildSectionHeader('Tiers')),
                      if (_tiers.isEmpty)
                        SliverToBoxAdapter(child: _buildEmptyTiers())
                      else
                        SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, i) => _buildTierCard(_tiers[i]),
                            childCount: _tiers.length,
                          ),
                        ),
                      if (_isCreator && _patrons.isNotEmpty) ...[
                        SliverToBoxAdapter(
                          child: _buildSectionHeader('Your Patrons'),
                        ),
                        SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, i) => _buildPatronRow(_patrons[i]),
                            childCount: _patrons.length,
                          ),
                        ),
                      ],
                      if (!_isCreator && _mySubscriptions.isNotEmpty) ...[
                        SliverToBoxAdapter(
                          child: _buildSectionHeader('Your Subscriptions'),
                        ),
                        SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, i) =>
                                _buildMySubCard(_mySubscriptions[i]),
                            childCount: _mySubscriptions.length,
                          ),
                        ),
                      ],
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 120),
                      ),
                    ],
                  ),
                ),
    );
  }

  // ── Error view ───────────────────────────────────────────────────────

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 44,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              'Something went wrong',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _error ?? 'Unknown error',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: AppColors.textTertiary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.eco,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Section header ──────────────────────────────────────────────────

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.section,
        AppSpacing.xl,
        AppSpacing.m,
      ),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.section,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  // ── Earnings card (creator) ─────────────────────────────────────────

  Widget _buildEarningsCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.l,
        AppSpacing.xl,
        0,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0x15 / 255),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.attach_money_rounded,
                color: AppColors.eco,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Monthly Patron Earnings',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$_monthlyEarnings coins/mo',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleL,
                      fontWeight: FontWeight.w800,
                      color: AppColors.eco,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Patron count card (creator) ─────────────────────────────────────

  Widget _buildPatronCountCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.s,
        AppSpacing.xl,
        0,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.violet.withValues(alpha: 0x15 / 255),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.people_rounded,
                color: AppColors.violet,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Patrons',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$_totalPatrons',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleL,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Empty tiers ─────────────────────────────────────────────────────

  Widget _buildEmptyTiers() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          children: [
            const Icon(
              Icons.volunteer_activism_rounded,
              size: 40,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              _isCreator
                  ? 'No tiers yet'
                  : 'No patron tiers available',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _isCreator
                  ? 'Create your first tier to start receiving recurring support from your fans.'
                  : 'This creator hasn\'t set up patron tiers yet.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: AppColors.textTertiary,
              ),
            ),
            if (_isCreator) ...[
              const SizedBox(height: AppSpacing.l),
              FilledButton.icon(
                onPressed: _showCreateTierSheet,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Create Tier'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.eco,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Tier card ───────────────────────────────────────────────────────

  Widget _buildTierCard(PatronTier tier) {
    final isSubscribed = _mySubscriptions.any(
      (s) => s.tierId == tier.id && s.isActive,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xs,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: isSubscribed
              ? Border.all(color: AppColors.eco.withValues(alpha: 0x40))
              : null,
        ),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tier.name,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleM,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (!_isCreator && !isSubscribed)
                  FilledButton(
                    onPressed: () => _subscribe(tier),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.eco,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.m,
                        vertical: AppSpacing.xs,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      '${tier.amountCoins} coins',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (!_isCreator && isSubscribed)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s,
                      vertical: AppSpacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.eco.withValues(alpha: 0x15 / 255),
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                    child: Text(
                      'Subscribed',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w700,
                        color: AppColors.eco,
                      ),
                    ),
                  ),
                if (_isCreator) ...[
                  _TierMenu(tier: tier, onEdit: _showEditTierSheet, onDelete: _deleteTier),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Text(
                  '${tier.amountCoins} coins',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w800,
                    color: AppColors.eco,
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                Text(
                  tier.intervalLabel,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textTertiary,
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.people_rounded,
                  size: 14,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '${tier.patronCount} patrons',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
            if (tier.description != null && tier.description!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Text(
                tier.description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyS,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
            if (tier.perks.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: tier.perks.map((perk) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s,
                      vertical: AppSpacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.containerFill,
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                    child: Text(
                      perk,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            if (_isCreator && !tier.isActive) ...[
              const SizedBox(height: AppSpacing.s),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s,
                  vertical: AppSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: AppColors.textTertiary.withValues(alpha: 0x15 / 255),
                  borderRadius: BorderRadius.circular(AppRadius.circle),
                ),
                child: Text(
                  'Inactive',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textTertiary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Patron row (creator view) ───────────────────────────────────────

  Widget _buildPatronRow(PatronSubscription sub) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxs,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.surfaceSubtle,
              backgroundImage: sub.patronAvatar != null &&
                      sub.patronAvatar!.isNotEmpty
                  ? NetworkImage(sub.patronAvatar!)
                  : null,
              child: sub.patronAvatar == null || sub.patronAvatar!.isEmpty
                  ? const Icon(
                      Icons.person_rounded,
                      size: 18,
                      color: AppColors.textTertiary,
                    )
                  : null,
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sub.patronName ?? 'Supporter',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    sub.tier?.name ?? 'Tier',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${sub.tier?.amountCoins ?? 0} coins',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.bodyS,
                    fontWeight: FontWeight.w700,
                    color: AppColors.eco,
                  ),
                ),
                Text(
                  sub.tier?.intervalLabel ?? 'Monthly',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── My subscription card (listener view) ────────────────────────────

  Widget _buildMySubCard(PatronSubscription sub) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xs,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0x15 / 255),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.volunteer_activism_rounded,
                color: AppColors.eco,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sub.tier?.name ?? 'Tier',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    'Next billing: ${_formatDate(sub.nextBillingAt)}',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            _SubscriptionStatusChip(status: sub.status),
          ],
        ),
      ),
    );
  }

  // ── Actions ─────────────────────────────────────────────────────────

  Future<void> _subscribe(PatronTier tier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Subscribe to ${tier.name}?',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          'You will be charged ${tier.amountCoins} coins ${tier.intervalLabel.toLowerCase()}.',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.eco),
            child: const Text('Subscribe'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _repo.subscribe(tier.id);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Subscribed to ${tier.name}!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  Future<void> _deleteTier(PatronTier tier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Delete "${tier.name}"?',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          'This will permanently remove the tier and cancel all active subscriptions.',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.coral),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _repo.deleteTier(tier.id);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  // ── Create / Edit tier sheets ───────────────────────────────────────

  void _showCreateTierSheet() {
    _showTierSheet();
  }

  void _showEditTierSheet(PatronTier tier) {
    _showTierSheet(tier: tier);
  }

  void _showTierSheet({PatronTier? tier}) {
    final nameCtrl = TextEditingController(text: tier?.name ?? '');
    final descCtrl = TextEditingController(text: tier?.description ?? '');
    final coinsCtrl = TextEditingController(
      text: tier?.amountCoins.toString() ?? '',
    );
    int intervalMonths = tier?.intervalMonths ?? 1;
    final perksCtrl = TextEditingController(
      text: tier?.perks.join(', ') ?? '',
    );
    bool isActive = tier?.isActive ?? true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.l)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.xl,
                MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.textDim,
                          borderRadius: BorderRadius.circular(AppRadius.circle),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.l),
                    Text(
                      tier == null ? 'Create Tier' : 'Edit Tier',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.titleL,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    _buildLabel('Tier Name'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(nameCtrl, 'e.g. Bronze Supporter'),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Description (optional)'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(descCtrl, 'What do patrons get?',
                        maxLines: 2),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Coins per billing cycle'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(
                      coinsCtrl,
                      'e.g. 100',
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Billing interval'),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        _IntervalChip(
                          label: 'Monthly',
                          months: 1,
                          selected: intervalMonths == 1,
                          onTap: () =>
                              setSheetState(() => intervalMonths = 1),
                        ),
                        const SizedBox(width: AppSpacing.s),
                        _IntervalChip(
                          label: 'Quarterly',
                          months: 3,
                          selected: intervalMonths == 3,
                          onTap: () =>
                              setSheetState(() => intervalMonths = 3),
                        ),
                        const SizedBox(width: AppSpacing.s),
                        _IntervalChip(
                          label: 'Semi-annual',
                          months: 6,
                          selected: intervalMonths == 6,
                          onTap: () =>
                              setSheetState(() => intervalMonths = 6),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Perks (comma-separated)'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(
                      perksCtrl,
                      'e.g. Early access, Exclusive content',
                    ),
                    if (tier != null) ...[
                      const SizedBox(height: AppSpacing.m),
                      Row(
                        children: [
                          Text(
                            'Active',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          Switch(
                            value: isActive,
                            onChanged: (v) =>
                                setSheetState(() => isActive = v),
                            activeThumbColor: AppColors.eco,
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () async {
                          final name = nameCtrl.text.trim();
                          final coins =
                              int.tryParse(coinsCtrl.text.trim()) ?? 0;
                          if (name.isEmpty || coins <= 0) return;

                          final perks = perksCtrl.text
                              .split(',')
                              .map((p) => p.trim())
                              .where((p) => p.isNotEmpty)
                              .toList();

                          try {
                            if (tier == null) {
                              await _repo.createTier(
                                name: name,
                                description: descCtrl.text.trim().isEmpty
                                    ? null
                                    : descCtrl.text.trim(),
                                amountCoins: coins,
                                intervalMonths: intervalMonths,
                                perks: perks,
                              );
                            } else {
                              await _repo.updateTier(
                                tier.id,
                                name: name,
                                description: descCtrl.text.trim().isEmpty
                                    ? null
                                    : descCtrl.text.trim(),
                                amountCoins: coins,
                                intervalMonths: intervalMonths,
                                perks: perks,
                                isActive: isActive,
                              );
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) await _load();
                          } catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(content: Text('Something went wrong. Please try again.')),
                              );
                            }
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.eco,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.m,
                          ),
                        ),
                        child: Text(
                          tier == null ? 'Create Tier' : 'Save Changes',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.button,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.bodyS,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController ctrl,
    String hint, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.body,
        color: AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          color: AppColors.textDim,
        ),
        filled: true,
        fillColor: AppColors.containerFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: const BorderSide(color: AppColors.eco),
        ),
      ),
    );
  }

  // ── Helpers ─────────────────────────────────────────────────────────

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = date.difference(now);
    if (diff.inDays <= 0) return 'Today';
    if (diff.inDays == 1) return 'Tomorrow';
    if (diff.inDays < 7) return 'In ${diff.inDays} days';
    return '${date.month}/${date.day}/${date.year}';
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Sub-widgets
// ═══════════════════════════════════════════════════════════════════════════

/// Three-dot menu for tier management (creator only).
class _TierMenu extends StatelessWidget {
  const _TierMenu({
    required this.tier,
    required this.onEdit,
    required this.onDelete,
  });

  final PatronTier tier;
  final void Function(PatronTier) onEdit;
  final Future<void> Function(PatronTier) onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (value) {
        if (value == 'edit') onEdit(tier);
        if (value == 'delete') onDelete(tier);
      },
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              const Icon(Icons.edit_rounded, size: 16, color: AppColors.textSecondary),
              const SizedBox(width: AppSpacing.s),
              Text(
                'Edit',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              const Icon(Icons.delete_rounded, size: 16, color: AppColors.coral),
              const SizedBox(width: AppSpacing.s),
              Text(
                'Delete',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: AppColors.coral,
                ),
              ),
            ],
          ),
        ),
      ],
      child: const Icon(
        Icons.more_vert_rounded,
        size: 20,
        color: AppColors.textTertiary,
      ),
    );
  }
}

/// Billing interval selection chip.
class _IntervalChip extends StatelessWidget {
  const _IntervalChip({
    required this.label,
    required this.months,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int months;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.eco : AppColors.containerFill,
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: selected ? AppColors.eco : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.meta,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Subscription status chip.
class _SubscriptionStatusChip extends StatelessWidget {
  const _SubscriptionStatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      'active' => (AppColors.eco, 'Active'),
      'paused' => (AppColors.amber, 'Paused'),
      'cancelled' => (AppColors.coral, 'Cancelled'),
      _ => (AppColors.textTertiary, status),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0x15 / 255),
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
