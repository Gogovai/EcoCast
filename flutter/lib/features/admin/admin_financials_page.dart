import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/detail_scaffold.dart';
import '../../core/widgets/skeleton.dart';
import 'admin_data.dart';
import 'admin_provider.dart';

/// Financial administration: revenue summary + withdrawal review.
class AdminFinancialsPage extends ConsumerWidget {
  const AdminFinancialsPage({super.key});

  Future<void> _review(
    BuildContext context,
    WidgetRef ref,
    WithdrawalItem withdrawal,
    bool approve,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(adminRepositoryProvider)
          .reviewWithdrawal(withdrawal.id, approve: approve);
      ref.invalidate(adminFinancialsProvider);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              approve ? 'Withdrawal approved' : 'Withdrawal rejected',
            ),
          ),
        );
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final financialsAsync = ref.watch(adminFinancialsProvider);

    return DetailScaffold(
      title: 'Financials',
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(adminFinancialsProvider.future),
        child: financialsAsync.hasError
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.xl),
                children: [
                  const SizedBox(height: AppSpacing.xl),
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 40,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                  const SizedBox(height: AppSpacing.m),
                  const Center(child: Text('Could not load financials')),
                  const SizedBox(height: AppSpacing.m),
                  Center(
                    child: FilledButton.icon(
                      onPressed: () => ref.invalidate(adminFinancialsProvider),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.eco,
                      ),
                    ),
                  ),
                ],
              )
            : financialsAsync.isLoading
            ? const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  children: [
                    SkeletonBlock(height: 80, radius: AppRadius.l),
                    SizedBox(height: 12),
                    SkeletonBlock(height: 80, radius: AppRadius.l),
                    SizedBox(height: 12),
                    SkeletonBlock(height: 80, radius: AppRadius.l),
                  ],
                ),
              )
            : _FinancialsView(
                financials: financialsAsync.value ?? const AdminFinancials(),
                isDark: isDark,
                onApprove: (w) => _review(context, ref, w, true),
                onReject: (w) => _review(context, ref, w, false),
              ),
      ),
    );
  }
}

class _FinancialsView extends StatelessWidget {
  const _FinancialsView({
    required this.financials,
    required this.isDark,
    required this.onApprove,
    required this.onReject,
  });

  final AdminFinancials financials;
  final bool isDark;
  final ValueChanged<WithdrawalItem> onApprove;
  final ValueChanged<WithdrawalItem> onReject;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final pending = financials.withdrawals
        .where((w) => w.status.toLowerCase() == 'pending')
        .toList();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        Text(
          'Recorded finance units',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w800,
            color: text,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        Text(
          'Platform totals need unit reconciliation; coin sales must be reviewed per currency. Cash payouts remain unavailable.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: AppTypography.meta,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        Row(
          children: [
            Expanded(
              child: _MoneyCard(
                label: 'Platform total',
                value: 'Reconcile units',
                color: AppColors.eco,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: _MoneyCard(
                label: 'Coin sales',
                value: 'By currency',
                color: AppColors.indigo,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.m),
        Row(
          children: [
            Expanded(
              child: _MoneyCard(
                label: 'Gift volume',
                value: '${financials.giftVolume.toInt()} coins',
                color: AppColors.violet,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: _MoneyCard(
                label: 'Commission total',
                value: 'Reconcile units',
                color: AppColors.amber,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'Withdrawals (${pending.length} pending)',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w800,
            color: text,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        if (financials.withdrawals.isEmpty)
          Text(
            'No withdrawals yet.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: AppColors.textSecondary,
            ),
          )
        else
          for (final w in financials.withdrawals)
            _WithdrawalCard(
              withdrawal: w,
              isDark: isDark,
              canApprove: false,
              onApprove: () => onApprove(w),
              onReject: () => onReject(w),
            ),
      ],
    );
  }
}

class _MoneyCard extends StatelessWidget {
  const _MoneyCard({
    required this.label,
    required this.value,
    required this.color,
    required this.isDark,
  });

  final String label;
  final String value;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.group),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _WithdrawalCard extends StatelessWidget {
  const _WithdrawalCard({
    required this.withdrawal,
    required this.isDark,
    required this.canApprove,
    required this.onApprove,
    required this.onReject,
  });

  final WithdrawalItem withdrawal;
  final bool isDark;
  final bool canApprove;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;
    final pending = withdrawal.status.toLowerCase() == 'pending';
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${withdrawal.amount.toStringAsFixed(2)} legacy credits',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.bodyL,
                    fontWeight: FontWeight.w800,
                    color: text,
                  ),
                ),
                Text(
                  withdrawal.creatorEmail ??
                      withdrawal.creatorUsername ??
                      'creator',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          _StatusChip(status: withdrawal.status, isDark: isDark),
          if (pending) ...[
            IconButton(
              onPressed: onReject,
              tooltip: 'Reject',
              icon: Icon(Icons.close_rounded, color: AppColors.coral),
            ),
            IconButton(
              onPressed: canApprove ? onApprove : null,
              tooltip: canApprove ? 'Approve' : 'Cash payouts unavailable',
              icon: Icon(Icons.check_rounded, color: AppColors.eco),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, required this.isDark});
  final String status;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'Pending' => AppColors.amber,
      'Approved' => AppColors.eco,
      _ => AppColors.coral,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
      child: Text(
        status,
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
