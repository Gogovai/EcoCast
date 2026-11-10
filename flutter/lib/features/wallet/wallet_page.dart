library;

/// Premium Wallet — balances, earnings, transactions, payout methods and
/// withdrawal flow. Glass design, responsive, repository interfaces only.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/animations/app_animations.dart';
import '../../core/services/app_user.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/authentication_repository.dart';
import '../../core/router/app_routes.dart';
import 'wallet_data.dart';
import 'wallet_provider.dart';
import 'wallet_sheets.dart';

class WalletPage extends ConsumerStatefulWidget {
  const WalletPage({super.key});

  @override
  ConsumerState<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends ConsumerState<WalletPage> {
  bool _obscure = false;

  @override
  void initState() {
    super.initState();
    // The region resolves inside the notifier: saved manual choice →
    // device locale → US.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(walletProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(walletProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;

    // Initial load — never stuck: failures land in the error view below.
    if (state.isLoading && state.balance == null) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          // Balance hero skeleton
          SkeletonBlock(height: 140, radius: AppRadius.xl),
          SizedBox(height: 20),
          // Breakdown cards skeleton
          Row(
            children: [
              Expanded(child: SkeletonBlock(height: 70, radius: AppRadius.l)),
              SizedBox(width: 12),
              Expanded(child: SkeletonBlock(height: 70, radius: AppRadius.l)),
            ],
          ),
          SizedBox(height: 24),
          // Transaction rows skeleton
          SkeletonBlock(width: 140, height: 18),
          SizedBox(height: 12),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
          SkeletonListRow(),
        ],
      );
    }
    if (state.error != null && state.balance == null) {
      return _buildErrorView(isDark, textPrimary, textSecondary);
    }

    final balance = state.balance!;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.xs,
            AppSpacing.xl,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: _buildHero(balance, isDark, textSecondary),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.m)),

        // Balance breakdown
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildBalanceBreakdown(balance, isDark, textPrimary),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.m)),

        // Earnings
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildEarnings(
              state.earnings,
              isDark,
              textPrimary,
              textSecondary,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.m)),

        // Patron Program
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildPatronProgram(isDark, textPrimary, textSecondary),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.m)),

        // Quick actions
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildQuickActions(isDark, textPrimary),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.section)),

        // Transactions
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildSectionHeader(
              'Recent Transactions',
              '${state.transactions.length} total',
              textPrimary,
              textSecondary,
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildTransactions(
              state.transactions,
              isDark,
              textPrimary,
              textSecondary,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.section)),

        // Withdrawal history
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildSectionHeader(
              'Withdrawal History',
              'Payouts',
              textPrimary,
              textSecondary,
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: _buildWithdrawalHistory(
              state.history,
              isDark,
              textPrimary,
              textSecondary,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxxl)),
      ],
    );
  }

  // ── Hero balance card ─────────────────────────────────────────────

  Widget _buildHero(WalletBalance balance, bool isDark, Color textSecondary) {
    final user = ref.watch(currentUserProvider);
    final displayName = user?.displayName ?? 'Creator';
    final accountLabel = user == null
        ? 'Wallet'
        : user.role == UserRole.creator
        ? 'Creator account'
        : 'Listener account';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: AppColors.eco.withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Flat decorative tints
          Positioned(
            right: -30,
            top: -40,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.coral.withValues(alpha: 0.12),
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
                color: AppColors.eco.withValues(alpha: 0.10),
              ),
            ),
          ),

          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _InitialsAvatar(name: displayName, size: 40),
                  const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w700,
                            color: AppColors.onImage,
                          ),
                        ),
                        Text(
                          accountLabel,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            color: AppColors.onImageSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      size: 20,
                      color: AppColors.onImageSecondary,
                    ),
                    tooltip: _obscure ? 'Show balance' : 'Hide balance',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              Text(
                'Earning credits',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w600,
                  letterSpacing: AppTypography.trackingWider,
                  color: AppColors.onImageSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              AnimatedSwitcher(
                duration: AppAnimations.withReducedMotion(
                  context,
                  AppAnimations.toggle,
                ),
                child: Text(
                  _obscure ? '•••••• credits' : balance.totalLabel,
                  key: ValueKey(_obscure),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.display,
                    fontWeight: FontWeight.w800,
                    letterSpacing: AppTypography.trackingTight,
                    color: AppColors.onImage,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.m),

              // Available / pending chips
              Wrap(
                spacing: AppSpacing.s,
                runSpacing: AppSpacing.s,
                children: [
                  _buildBalanceChip(
                    label: 'Available',
                    value: _obscure ? '••••' : balance.availableLabel,
                    color: AppColors.eco,
                  ),
                  _buildBalanceChip(
                    label: 'Pending',
                    value: _obscure ? '••••' : balance.pendingLabel,
                    color: AppColors.amber,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              // Actions
              Row(
                children: [
                  Expanded(
                    child: _buildHeroButton(
                      label: balance.canWithdraw ? 'Withdraw' : 'Payout info',
                      icon: Icons.arrow_upward_rounded,
                      filled: true,
                      onTap: () => _showWithdrawSheet(balance),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.m),
                  Expanded(
                    child: _buildHeroButton(
                      label: 'Add Coins',
                      icon: Icons.add_circle_rounded,
                      filled: false,
                      onTap: () => _showCoinsSheet(balance),
                    ),
                  ),
                ],
              ),
              if (!balance.canWithdraw) ...[
                const SizedBox(height: AppSpacing.m),
                const Text(
                  WalletBalance.payoutNotice,
                  style: TextStyle(
                    color: AppColors.onImageSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceChip({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: AppColors.onImageSecondary,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.cardTitle,
                    fontWeight: FontWeight.w800,
                    color: AppColors.onImage,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroButton({
    required String label,
    required IconData icon,
    required bool filled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppAnimations.press,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.mPlus),
        decoration: BoxDecoration(
          color: filled
              ? AppColors.ecoDark
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: filled
              ? null
              : Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: filled ? Colors.white : AppColors.onImage,
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: filled ? Colors.white : AppColors.onImage,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Balance breakdown ─────────────────────────────────────────────

  Widget _buildBalanceBreakdown(
    WalletBalance balance,
    bool isDark,
    Color textPrimary,
  ) {
    final tiles = [
      _BreakdownTile(
        icon: Icons.account_balance_wallet_rounded,
        label: 'Available',
        value: balance.availableLabel,
        color: AppColors.eco,
      ),
      _BreakdownTile(
        icon: Icons.schedule_rounded,
        label: 'Pending',
        value: balance.pendingLabel,
        color: AppColors.amber,
      ),
      _BreakdownTile(
        icon: Icons.monetization_on_rounded,
        label: 'Coins',
        value: _formatInt(balance.coins),
        color: AppColors.gold,
      ),
      _BreakdownTile(
        icon: Icons.diamond_rounded,
        label: 'Diamonds',
        value: _formatInt(balance.diamonds),
        color: AppColors.sky,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 520 ? 4 : 2;
        final tileWidth =
            (constraints.maxWidth - (columns - 1) * AppSpacing.s) / columns;
        return Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final t in tiles)
              SizedBox(
                width: tileWidth,
                child: _buildBreakdownTile(t, isDark, textPrimary),
              ),
          ],
        );
      },
    );
  }

  Widget _buildBreakdownTile(
    _BreakdownTile tile,
    bool isDark,
    Color textPrimary,
  ) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(color: AppColors.surfaceHover),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tile.color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(tile.icon, size: 18, color: tile.color),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            tile.value,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            tile.label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: AppColors.darkTextSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Earnings breakdown ────────────────────────────────────────────

  Widget _buildPatronProgram(
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return GestureDetector(
      onTap: () => context.push(AppRoutes.patronProgram),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.l),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.coral.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.coral.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Icon(
                Icons.favorite_rounded,
                color: AppColors.coral,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Patron Program',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Manage recurring fan subscriptions',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: textSecondary, size: 20),
          ],
        ),
      ),
    );
  }

  // ── Earnings breakdown ────────────────────────────────────────────

  Widget _buildEarnings(
    List<EarningsBreakdown> earnings,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    final total = earnings.fold<double>(0, (s, e) => s + e.amount);

    return Column(
      children: [
        _buildSectionHeader(
          'Earning credits',
          'By source · all time',
          textPrimary,
          textSecondary,
        ),
        const SizedBox(height: AppSpacing.m),
        Container(
          padding: const EdgeInsets.all(AppSpacing.l),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: AppColors.surfaceHover),
          ),
          child: Column(
            children: [
              for (var i = 0; i < earnings.length; i++) ...[
                _buildEarningsRow(
                  earnings[i],
                  total,
                  textPrimary,
                  textSecondary,
                ),
                if (i < earnings.length - 1)
                  const Divider(height: AppSpacing.xxl),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEarningsRow(
    EarningsBreakdown e,
    double total,
    Color textPrimary,
    Color textSecondary,
  ) {
    final color = switch (e.source) {
      EarningsSource.gifts => AppColors.coral,
      EarningsSource.podcasts => AppColors.indigo,
      EarningsSource.live => AppColors.violet,
    };
    final up = e.monthlyChange >= 0;

    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(e.source.icon, size: 20, color: color),
        ),
        const SizedBox(width: AppSpacing.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.source.label,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.micro),
                child: LinearProgressIndicator(
                  value: e.percentOf(total),
                  minHeight: 4,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.m),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              e.amountLabel,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w800,
                color: textPrimary,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  up ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                  size: 11,
                  color: up ? AppColors.eco : AppColors.coral,
                ),
                const SizedBox(width: 2),
                Text(
                  '${up ? '+' : ''}${e.monthlyChange.toStringAsFixed(1)}%',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    color: up ? AppColors.eco : AppColors.coral,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // ── Quick actions ─────────────────────────────────────────────────

  Widget _buildQuickActions(bool isDark, Color textPrimary) {
    final actions = [
      _QuickAction(
        kind: _QuickActionKind.withdraw,
        icon: Icons.arrow_upward_rounded,
        label: 'Withdraw',
        color: AppColors.eco,
      ),
      _QuickAction(
        kind: _QuickActionKind.addCoins,
        icon: Icons.add_circle_rounded,
        label: 'Add Coins',
        color: AppColors.gold,
      ),
      _QuickAction(
        kind: _QuickActionKind.bank,
        icon: Icons.account_balance_rounded,
        label: 'Bank Accounts',
        color: AppColors.indigo,
      ),
      _QuickAction(
        kind: _QuickActionKind.mobileMoney,
        icon: Icons.smartphone_rounded,
        label: 'Mobile Money',
        color: AppColors.sky,
      ),
      _QuickAction(
        kind: _QuickActionKind.cards,
        icon: Icons.credit_card_rounded,
        label: 'Cards',
        color: AppColors.coral,
      ),
    ];

    return Column(
      children: [
        _buildSectionHeader(
          'Quick Actions',
          'Tap to continue',
          textPrimary,
          AppColors.darkTextSecondary,
        ),
        const SizedBox(height: AppSpacing.m),
        Row(
          children: [
            for (final a in actions) ...[
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    switch (a.kind) {
                      case _QuickActionKind.withdraw:
                        _showWithdrawSheet(ref.read(walletProvider).balance!);
                      case _QuickActionKind.addCoins:
                        _showCoinsSheet(ref.read(walletProvider).balance!);
                      case _QuickActionKind.bank:
                      case _QuickActionKind.mobileMoney:
                      case _QuickActionKind.cards:
                        _showPayoutMethodsSheet();
                    }
                  },
                  child: _buildQuickActionTile(a, isDark, textPrimary),
                ),
              ),
              if (a != actions.last) const SizedBox(width: AppSpacing.s),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildQuickActionTile(_QuickAction a, bool isDark, Color textPrimary) {
    return Column(
      children: [
        AnimatedContainer(
          duration: AppAnimations.press,
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: a.color.withValues(alpha: isDark ? 0.18 : 0.12),
            borderRadius: BorderRadius.circular(AppRadius.m),
            border: Border.all(color: a.color.withValues(alpha: 0.25)),
          ),
          child: Icon(a.icon, size: 24, color: a.color),
        ),
        const SizedBox(height: AppSpacing.s),
        Text(
          a.label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.caption,
            fontWeight: FontWeight.w600,
            color: textPrimary,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // ── Transactions ──────────────────────────────────────────────────

  Widget _buildTransactions(
    List<WalletTransaction> transactions,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.surfaceHover),
      ),
      child: Column(
        children: [
          for (var i = 0; i < transactions.length; i++) ...[
            _buildTransactionTile(
              transactions[i],
              isDark,
              textPrimary,
              textSecondary,
            ),
            if (i < transactions.length - 1)
              Divider(height: 1, indent: 72, color: AppColors.divider),
          ],
        ],
      ),
    );
  }

  Widget _buildTransactionTile(
    WalletTransaction t,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    final typeColor = switch (t.type) {
      WalletTransactionType.gift => AppColors.coral,
      WalletTransactionType.podcast => AppColors.indigo,
      WalletTransactionType.live => AppColors.violet,
      WalletTransactionType.withdrawal => AppColors.amber,
      WalletTransactionType.topUp => AppColors.gold,
      WalletTransactionType.referral => AppColors.sky,
      WalletTransactionType.refund => AppColors.eco,
    };

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: typeColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(t.type.icon, size: 19, color: typeColor),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.title,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  t.subtitle,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                t.amountLabel,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w800,
                  color: t.positive ? AppColors.eco : AppColors.coral,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _formatDate(t.date),
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Withdrawal history ────────────────────────────────────────────

  Widget _buildWithdrawalHistory(
    List<WithdrawalRecord> history,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.surfaceHover),
      ),
      child: Column(
        children: [
          for (var i = 0; i < history.length; i++) ...[
            _buildWithdrawalTile(
              history[i],
              isDark,
              textPrimary,
              textSecondary,
            ),
            if (i < history.length - 1)
              Divider(height: 1, indent: 72, color: AppColors.divider),
          ],
        ],
      ),
    );
  }

  Widget _buildWithdrawalTile(
    WithdrawalRecord w,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    final methodColor = switch (w.method) {
      WithdrawalMethodType.bank => AppColors.indigo,
      WithdrawalMethodType.mobileMoney => AppColors.eco,
      WithdrawalMethodType.card => AppColors.coral,
    };

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: methodColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(w.method.icon, size: 19, color: methodColor),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  w.methodDetail,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  w.method.label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                w.amountLabel,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatDate(w.requestedAt),
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: w.status.color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(AppRadius.s),
                    ),
                    child: Text(
                      w.status.label,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w800,
                        color: w.status.color,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Section header ────────────────────────────────────────────────

  Widget _buildSectionHeader(
    String title,
    String subtitle,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.section,
              fontWeight: FontWeight.w800,
              letterSpacing: AppTypography.trackingTightSmall,
              color: textPrimary,
            ),
          ),
        ),
        Text(
          subtitle,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.meta,
            color: textSecondary,
          ),
        ),
      ],
    );
  }

  // ── Sheets ────────────────────────────────────────────────────────

  void _showWithdrawSheet(WalletBalance balance) {
    final methods = ref.read(walletProvider).methods;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WalletWithdrawSheet(
        balance: balance,
        methods: methods,
        onSubmit: (request) =>
            ref.read(walletProvider.notifier).withdraw(request),
      ),
    );
  }

  void _showCoinsSheet(WalletBalance balance) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WalletCoinsSheet(
        balance: balance,
        onPurchase: _purchaseCoins,
        onPurchaseMobileMoney: _purchaseCoinsMobileMoney,
      ),
    );
  }

  /// Buys coins via the shared checkout launch: demo mode credits
  /// immediately; production opens the Stripe Checkout session in the
  /// browser (coins arrive via webhook + realtime).
  Future<CoinPurchaseResult> _purchaseCoins(int coins, int amountCents) =>
      openCoinCheckout(ref, coins: coins, amountCents: amountCents);

  /// Buys coins via mobile money (Paystack): the provider initiates the
  /// charge and polls while the user confirms the USSD/STK push; coins are
  /// credited by the webhook. Throws when the charge is declined or the
  /// edge function is unavailable so the coins sheet surfaces a real error.
  Future<CoinPurchaseResult> _purchaseCoinsMobileMoney(
    int coins,
    MobileMoneyProvider provider,
    String phone,
  ) {
    return ref
        .read(walletProvider.notifier)
        .purchaseCoinsMobileMoney(
          coins: coins,
          provider: provider,
          phone: phone,
        );
  }

  void _showPayoutMethodsSheet() {
    final methods = ref.read(walletProvider).methods;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WalletPayoutMethodsSheet(methods: methods),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────

  Widget _buildErrorView(bool isDark, Color textPrimary, Color textSecondary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 44, color: textSecondary),
            const SizedBox(height: AppSpacing.m),
            Text(
              'Unable to load your wallet',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Check your connection and try again.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            FilledButton.icon(
              onPressed: () => ref.read(walletProvider.notifier).load(),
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

  String _formatInt(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}K';
    return n.toString();
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }
}

// ═══════════════════════════════════════════════════════════════════
// Local presentation helpers
// ═══════════════════════════════════════════════════════════════════

class _InitialsAvatar extends StatelessWidget {
  const _InitialsAvatar({required this.name, this.size = 40});

  final String name;
  final double size;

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
        color: AppColors.ecoDark,
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Center(
        child: Text(
          initials,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: size * 0.38,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _BreakdownTile {
  const _BreakdownTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
}

enum _QuickActionKind { withdraw, addCoins, bank, mobileMoney, cards }

class _QuickAction {
  const _QuickAction({
    required this.kind,
    required this.icon,
    required this.label,
    required this.color,
  });

  final _QuickActionKind kind;
  final IconData icon;
  final String label;
  final Color color;
}
