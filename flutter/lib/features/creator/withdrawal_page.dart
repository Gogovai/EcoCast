import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/skeleton.dart';
import '../wallet/wallet_data.dart';
import '../wallet/wallet_provider.dart';
import '../wallet/wallet_sheets.dart';

/// Withdrawals screen — real available balance and withdrawal history from
/// the wallet repository, with the shared request-withdrawal sheet.
///
/// Rendered inside the shared [DetailScaffold] (back arrow + "Withdrawals"
/// title), so this page only renders the content.
class WithdrawalPage extends ConsumerStatefulWidget {
  const WithdrawalPage({super.key});

  @override
  ConsumerState<WithdrawalPage> createState() => _WithdrawalPageState();
}

class _WithdrawalPageState extends ConsumerState<WithdrawalPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(walletProvider.notifier).load();
    });
  }

  void _openWithdrawSheet(WalletBalance balance) {
    final methods = ref.read(walletProvider).methods;
    showModalBottomSheet<void>(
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

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(walletProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppConstants.phoneShellMaxWidth,
        ),
        child: state.isLoading && state.balance == null
            ? ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: const [
                  SkeletonBlock(height: 140, radius: AppRadius.xl),
                  SizedBox(height: 20),
                  SkeletonBlock(width: 140, height: 18),
                  SizedBox(height: 12),
                  SkeletonListRow(),
                  SkeletonListRow(),
                  SkeletonListRow(),
                ],
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.l,
                  AppSpacing.xl,
                  AppSpacing.xxxl,
                ),
                children: [
                  if (state.balance != null) ...[
                    _BalanceCard(
                      balance: state.balance!,
                      isDark: isDark,
                      onRequest: () => _openWithdrawSheet(state.balance!),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                  Text(
                    'WITHDRAWAL HISTORY',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w700,
                      letterSpacing: AppTypography.trackingWider,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  if (state.history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xxl),
                      child: Center(
                        child: Text(
                          'No withdrawals yet',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            color: muted,
                          ),
                        ),
                      ),
                    )
                  else
                    for (final record in state.history)
                      _HistoryRow(
                        record: record,
                        isDark: isDark,
                        text: text,
                        muted: muted,
                      ),
                ],
              ),
      ),
    );
  }
}

// ── Balance card ────────────────────────────────────────────────────

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.isDark,
    required this.onRequest,
  });

  final WalletBalance balance;
  final bool isDark;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.l),
      decoration: BoxDecoration(
        color: AppColors.evergreen,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Available balance',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            balance.availableLabel,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${balance.pending.toStringAsFixed(2)} pending · '
            '${balance.total.toStringAsFixed(2)} lifetime',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          SizedBox(
            width: double.infinity,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.button),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.button),
                onTap: balance.currency == 'GHS' && balance.available >= 100
                    ? onRequest
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
                  child: Center(
                    child: Text(
                      balance.currency != 'GHS'
                          ? 'GHS wallet required'
                          : balance.available < 100
                          ? 'Minimum withdrawal GHS 100'
                          : 'Request Withdrawal',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.bodyL,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ecoDark,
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
}

// ── History row ─────────────────────────────────────────────────────

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.record,
    required this.isDark,
    required this.text,
    required this.muted,
  });

  final WithdrawalRecord record;
  final bool isDark;
  final Color text;
  final Color muted;

  static Color _statusColor(WithdrawalStatus status) => switch (status) {
    WithdrawalStatus.pending => AppColors.gold,
    WithdrawalStatus.processing => AppColors.sky,
    WithdrawalStatus.completed => AppColors.eco,
    WithdrawalStatus.failed => AppColors.coral,
  };

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(record.status);
    final date =
        '${record.requestedAt.month}/${record.requestedAt.day}/${record.requestedAt.year}';

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.09)
              : Colors.black.withValues(alpha: 0.07),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: statusColor.withValues(alpha: 0x18 / 255),
            ),
            child: Icon(
              Icons.account_balance_wallet_rounded,
              color: statusColor,
              size: 18,
            ),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.methodDetail.isNotEmpty
                      ? 'Withdrawal · ${record.methodDetail}'
                      : 'Withdrawal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.cardTitle,
                    fontWeight: FontWeight.w600,
                    color: text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  date,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                record.amountLabel,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.cardTitle,
                  fontWeight: FontWeight.w700,
                  color: text,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                record.status.label,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  fontWeight: FontWeight.w600,
                  color: statusColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
