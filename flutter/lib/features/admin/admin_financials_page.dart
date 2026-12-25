import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'admin_page_frame.dart';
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
        ..showSnackBar(
          SnackBar(content: Text('Something went wrong. Please try again.')),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final financialsAsync = ref.watch(adminFinancialsProvider);

    return AdminPageFrame(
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
            ? ListView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                children: const [
                  SkeletonBlock(height: 80, radius: AppRadius.l),
                  SizedBox(height: 12),
                  SkeletonBlock(height: 80, radius: AppRadius.l),
                  SizedBox(height: 12),
                  SkeletonBlock(height: 80, radius: AppRadius.l),
                ],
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
          'Revenue summary',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleS,
            fontWeight: FontWeight.w800,
            color: text,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        AdminMetricPair(
          children: [
            _MoneyCard(
              label: 'Gross revenue',
              value: '\$${financials.grossRevenue.toStringAsFixed(2)}',
              color: AppColors.eco,
              isDark: isDark,
            ),
            _MoneyCard(
              label: 'Coin sales',
              value: '\$${financials.coinSales.toStringAsFixed(2)}',
              color: AppColors.indigo,
              isDark: isDark,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.m),
        AdminMetricPair(
          children: [
            _MoneyCard(
              label: 'Gift volume',
              value: '${financials.giftVolume.toInt()} coins',
              color: AppColors.violet,
              isDark: isDark,
            ),
            _MoneyCard(
              label: 'Platform cut',
              value: '\$${financials.platformCut.toStringAsFixed(2)}',
              color: AppColors.amber,
              isDark: isDark,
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
    required this.onApprove,
    required this.onReject,
  });

  final WithdrawalItem withdrawal;
  final bool isDark;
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
                  '${withdrawal.currency} ${withdrawal.amount.toStringAsFixed(2)}',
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
              onPressed:
                  withdrawal.currency == 'GHS' && withdrawal.amount >= 100
                  ? onApprove
                  : null,
              tooltip: 'Approve',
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
    final color = switch (status.toLowerCase()) {
      'pending' => AppColors.amber,
      'approved' || 'completed' => AppColors.eco,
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
