library;

/// Bottom sheets for the Wallet — withdraw, buy coins, payout methods.
/// Premium glass design matching the gift sheet.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/animations/app_animations.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'wallet_data.dart';
import 'wallet_provider.dart';

// ═══════════════════════════════════════════════════════════════════
// Withdraw sheet
// ═══════════════════════════════════════════════════════════════════

class WalletWithdrawSheet extends StatefulWidget {
  const WalletWithdrawSheet({
    super.key,
    required this.balance,
    required this.methods,
    required this.onSubmit,
  });

  final WalletBalance balance;
  final List<WithdrawalMethod> methods;
  final Future<WithdrawalResult> Function(WithdrawalRequest request) onSubmit;

  @override
  State<WalletWithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends State<WalletWithdrawSheet> {
  final _amountController = TextEditingController();
  late String _selectedMethodId;
  bool _submitting = false;
  WithdrawalResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedMethodId = widget.methods.isNotEmpty
        ? widget.methods.first.id
        : '';
  }

  static const _quickAmounts = [25.0, 50.0, 100.0, 250.0];

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  double get _amount => double.tryParse(_amountController.text) ?? 0;

  bool get _valid =>
      widget.balance.canWithdraw &&
      _amount > 0 &&
      _amount <= widget.balance.available &&
      _selectedMethodId.isNotEmpty;

  WithdrawalMethod? get _selectedMethod => widget.methods.isEmpty
      ? null
      : widget.methods.firstWhere(
          (m) => m.id == _selectedMethodId,
          orElse: () => widget.methods.first,
        );

  Future<void> _submit() async {
    if (!_valid || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final result = await widget.onSubmit(
      WithdrawalRequest(amount: _amount, methodId: _selectedMethodId),
    );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _result = result;
      if (!result.success) _error = result.message;
    });
    if (result.success) {
      await Future.delayed(const Duration(milliseconds: 1400));
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _sheetChrome(context);
    final textPrimary = AppColors.darkTextPrimary;
    final textSecondary = AppColors.darkTextSecondary;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: sheet,
        child: SafeArea(
          top: false,
          child: !widget.balance.canWithdraw
              ? Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 32,
                        color: AppColors.gold,
                      ),
                      const SizedBox(height: AppSpacing.m),
                      Text(
                        'Cash payouts unavailable',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkTextPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.m),
                      Text(
                        WalletBalance.payoutNotice,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.darkTextSecondary),
                      ),
                      const SizedBox(height: AppSpacing.m),
                      Text(
                        'Available: ${widget.balance.availableLabel}',
                        style: TextStyle(color: AppColors.darkTextPrimary),
                      ),
                    ],
                  ),
                )
              : _result != null && _result!.success
              ? _buildSuccess(textPrimary, textSecondary)
              : _buildForm(textPrimary, textSecondary),
        ),
      ),
    );
  }

  Widget _buildForm(Color textPrimary, Color textSecondary) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.s,
        AppSpacing.xl,
        AppSpacing.xxl,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _dragHandle(),
            const SizedBox(height: AppSpacing.m),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Withdraw funds',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleS,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.eco.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(AppRadius.s),
                  ),
                  child: Text(
                    'Available ${widget.balance.availableLabel}',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w800,
                      color: AppColors.eco,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            // Amount input
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.headlineM,
                fontWeight: FontWeight.w800,
                color: textPrimary,
              ),
              decoration: InputDecoration(
                prefixText: '\$ ',
                prefixStyle: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.headlineM,
                  fontWeight: FontWeight.w800,
                  color: textSecondary,
                ),
                hintText: '0.00',
                hintStyle: TextStyle(
                  color: textSecondary.withValues(alpha: 0.4),
                ),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.l,
                  vertical: AppSpacing.mPlus,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.m),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (_) => setState(() {
                _error = null;
              }),
            ),
            const SizedBox(height: AppSpacing.m),

            // Quick amounts
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: [
                for (final q in _quickAmounts)
                  GestureDetector(
                    onTap: () {
                      _amountController.text = q.toStringAsFixed(0);
                      setState(() {});
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.m,
                        vertical: AppSpacing.s,
                      ),
                      decoration: BoxDecoration(
                        color: (_amount == q)
                            ? AppColors.eco.withValues(alpha: 0.2)
                            : Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(AppRadius.s),
                        border: Border.all(
                          color: (_amount == q)
                              ? AppColors.eco.withValues(alpha: 0.6)
                              : Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      child: Text(
                        '\$${q.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.cardTitle,
                          fontWeight: FontWeight.w700,
                          color: _amount == q ? AppColors.eco : textPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            // Method picker
            Text(
              'Payout method',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            for (final m in widget.methods)
              _buildMethodTile(m, textPrimary, textSecondary),
            const SizedBox(height: AppSpacing.m),

            // Info row
            Row(
              children: [
                Icon(Icons.verified_rounded, size: 14, color: AppColors.sky),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Instant payout · No fees · Min \$10 withdrawal',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.m),
                decoration: BoxDecoration(
                  color: AppColors.coral.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppRadius.m),
                  border: Border.all(
                    color: AppColors.coral.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppColors.coral,
                    ),
                    const SizedBox(width: AppSpacing.s),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          fontWeight: FontWeight.w600,
                          color: AppColors.coral,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.m),
            ],

            // Confirm button
            SizedBox(
              width: double.infinity,
              height: AppSpacing.primaryButtonHeight,
              child: GestureDetector(
                onTap: _submitting ? null : _submit,
                child: AnimatedContainer(
                  duration: AppAnimations.press,
                  decoration: BoxDecoration(
                    color: (_valid && !_submitting)
                        ? AppColors.ecoDark
                        : AppColors.ecoDark.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                  child: Center(
                    child: _submitting
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _valid
                                ? 'Withdraw \$${_amount.toStringAsFixed(2)}'
                                : 'Enter an amount',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.button,
                              fontWeight: FontWeight.w800,
                              color: _valid
                                  ? Colors.white
                                  : AppColors.darkTextSecondary,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMethodTile(
    WithdrawalMethod m,
    Color textPrimary,
    Color textSecondary,
  ) {
    final selected = m.id == _selectedMethodId;
    final color = switch (m.type) {
      WithdrawalMethodType.bank => AppColors.indigo,
      WithdrawalMethodType.mobileMoney => AppColors.eco,
      WithdrawalMethodType.card => AppColors.coral,
    };

    return GestureDetector(
      onTap: () => setState(() {
        _selectedMethodId = m.id;
        _error = null;
      }),
      child: AnimatedContainer(
        duration: AppAnimations.press,
        margin: const EdgeInsets.only(bottom: AppSpacing.s),
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: selected ? 0.1 : 0.04),
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: selected
                ? AppColors.eco.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(m.type.icon, size: 18, color: color),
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
                          m.name,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (m.isDefault) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(AppRadius.s),
                          ),
                          child: Text(
                            'DEFAULT',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.micro,
                              fontWeight: FontWeight.w800,
                              color: AppColors.gold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    m.detail,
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
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 20,
              color: selected ? AppColors.eco : textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccess(Color textPrimary, Color textSecondary) {
    final amount = _result!.record?.amount ?? _amount;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: AppSpacing.l),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 500),
            curve: Curves.elasticOut,
            builder: (context, v, child) =>
                Transform.scale(scale: v, child: child),
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0.18),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.eco, width: 2),
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 36,
                color: AppColors.eco,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Withdrawal requested',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            '\$${amount.toStringAsFixed(2)} → ${_selectedMethod?.name ?? 'saved method'}',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Arrives within 1–3 business days',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Coins sheet
// ═══════════════════════════════════════════════════════════════════

class WalletCoinsSheet extends ConsumerStatefulWidget {
  const WalletCoinsSheet({
    super.key,
    required this.balance,
    required this.onPurchase,
    required this.onPurchaseMobileMoney,
  });

  final WalletBalance balance;
  final Future<CoinPurchaseResult> Function(int coins, int amountCents)
  onPurchase;

  /// Card → mobile money. Resolves the charge reference, then waits for the
  /// user to confirm the USSD/STK push on their phone (polling inside the
  /// provider). Returns [CoinPurchaseResult.purchased] once credited.
  final Future<CoinPurchaseResult> Function(
    int coins,
    MobileMoneyProvider provider,
    String phone,
  )
  onPurchaseMobileMoney;

  @override
  ConsumerState<WalletCoinsSheet> createState() => _CoinsSheetState();
}

class _CoinsSheetState extends ConsumerState<WalletCoinsSheet> {
  int? _selectedPack;
  bool _submitting = false;
  bool _done = false;
  bool _checkout = false;

  /// Mobile-money flow state.
  bool _mobileMoney = false;
  MobileMoneyProvider _provider = MobileMoneyProvider.mtn;
  final _phoneController = TextEditingController();
  bool _momoPending = false;
  bool _momoTimedOut = false;

  /// Packages priced for the current region — watched so a manual region
  /// change re-prices the sheet immediately.
  List<CoinPackage> get _packages => ref.watch(walletProvider).packages;

  /// ISO country code of the pricing region (saved override → device → US).
  String get _countryCode => ref.watch(walletProvider).countryCode;

  /// The region the user picked (or resolved), for the picker row.
  CoinRegion get _region => coinRegions.firstWhere(
    (r) => r.code == _countryCode,
    orElse: () => coinRegions.first,
  );

  CoinPackage? _packFor(int coins) {
    for (final p in _packages) {
      if (p.coins == coins) return p;
    }
    return null;
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  /// Paystack mobile money is a Ghana channel — only offered to GH users.
  bool get _momoSupported => _countryCode == 'GH';

  /// Ghana mobile numbers: 9 digits, optionally with a leading 0.
  bool get _phoneValid =>
      RegExp(r'^0?[2-9][0-9]{8}$').hasMatch(_phoneController.text.trim());

  /// E.164 for Paystack: +233 followed by the digits (leading 0 stripped).
  String get _phoneNormalized {
    final digits = _phoneController.text.trim().replaceFirst(RegExp(r'^0'), '');
    return '+233$digits';
  }

  bool get _buyEnabled =>
      _selectedPack != null && (!_mobileMoney || _phoneValid);

  String get _buyLabel {
    if (_selectedPack == null) return 'Select a pack';
    if (_mobileMoney && !_phoneValid) return 'Enter your phone number';
    return _mobileMoney
        ? 'Buy ${_selectedPack!} coins via ${_provider.label}'
        : 'Buy ${_selectedPack!} coins';
  }

  Widget _buildRegionRow(Color textPrimary, Color textSecondary) {
    return GestureDetector(
      onTap: _pickRegion,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.sky.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Icon(
                Icons.public_rounded,
                size: 20,
                color: AppColors.sky,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pricing region',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _region.name,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              _region.currency,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w800,
                color: AppColors.sky,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.darkTextSecondary,
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the region picker; applies the selection immediately. Picking a
  /// non-Ghana region switches back to card — mobile money is Ghana-only.
  Future<void> _pickRegion() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RegionPickerSheet(currentCode: _countryCode),
    );
    if (selected == null || !mounted) return;
    if (selected != 'GH' && _mobileMoney) {
      setState(() => _mobileMoney = false);
    }
    await ref.read(walletProvider.notifier).setCountry(selected);
    // Re-selected pack keeps its coin amount — the pack tile re-prices via
    // the watched packages list.
    setState(() {});
  }

  Widget _buildMethodChip({
    required String label,
    required IconData icon,
    required bool selected,
    VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    final color = selected
        ? AppColors.gold
        : (enabled
              ? AppColors.darkTextSecondary
              : AppColors.darkTextSecondary.withValues(alpha: 0.35));
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppAnimations.press,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
        decoration: BoxDecoration(
          color: enabled
              ? (selected
                    ? AppColors.gold.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.05))
              : Colors.white.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: AppSpacing.s),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMomoPending(Color textPrimary, Color textSecondary) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
      child: Column(
        children: [
          _momoTimedOut
              ? const Icon(
                  Icons.hourglass_top_rounded,
                  size: 48,
                  color: AppColors.gold,
                )
              : const SizedBox(
                  width: 44,
                  height: 44,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: AppColors.gold,
                  ),
                ),
          const SizedBox(height: AppSpacing.m),
          Text(
            _momoTimedOut
                ? 'Waiting for confirmation'
                : 'Confirm on your phone',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            _momoTimedOut
                ? 'We are still waiting for the payment. Your coins will appear automatically once it completes.'
                : 'A payment prompt was sent to ${_provider.label} · $_phoneNormalized — enter your PIN to complete.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _purchase() async {
    if (_selectedPack == null || _submitting) return;
    final pack = _packFor(_selectedPack!);
    if (pack == null) return;
    setState(() => _submitting = true);
    try {
      final result = await widget.onPurchase(pack.coins, pack.amountCents);
      if (!mounted) return;
      if (result.purchased) {
        // Demo mode: coins credited immediately.
        setState(() {
          _submitting = false;
          _done = true;
        });
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) Navigator.of(context).pop();
      } else {
        // Production: the Stripe Checkout page was opened — coins arrive
        // via the webhook once payment completes.
        setState(() {
          _submitting = false;
          _checkout = true;
        });
        await Future.delayed(const Duration(milliseconds: 1800));
        if (mounted) Navigator.of(context).pop();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Purchase could not be completed. Please try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _purchaseMobileMoney() async {
    if (_selectedPack == null || _submitting || !_phoneValid) return;
    final pack = _packFor(_selectedPack!);
    if (pack == null) return;
    setState(() => _submitting = true);
    try {
      final result = await widget.onPurchaseMobileMoney(
        pack.coins,
        _provider,
        _phoneNormalized,
      );
      if (!mounted) return;
      if (result.purchased) {
        // Confirmed via the push — coins credited.
        setState(() {
          _submitting = false;
          _done = true;
        });
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) Navigator.of(context).pop();
      } else if (result.mobileMoneyReference != null) {
        // The user hasn't confirmed within the poll window (or the charge
        // was declined) — the webhook still credits if it completes.
        setState(() {
          _submitting = false;
          _momoPending = true;
          _momoTimedOut = result.timedOut;
        });
        await Future.delayed(const Duration(milliseconds: 2200));
        if (mounted) Navigator.of(context).pop();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Payment was not completed. Please try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary = AppColors.darkTextPrimary;
    final textSecondary = AppColors.darkTextSecondary;

    return Container(
      decoration: _sheetChrome(context),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.s,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _dragHandle(),
                const SizedBox(height: AppSpacing.m),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _done
                            ? 'Coins added!'
                            : _checkout
                            ? 'Checkout opened'
                            : _momoPending
                            ? (_momoTimedOut
                                  ? 'Payment processing'
                                  : 'Confirm on your phone')
                            : 'Buy Coins',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.titleS,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    if (!_done)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.s,
                          vertical: AppSpacing.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(AppRadius.s),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.monetization_on_rounded,
                              size: 14,
                              color: AppColors.gold,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${widget.balance.coins} coins',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.micro,
                                fontWeight: FontWeight.w800,
                                color: AppColors.gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.l),

                if (_done)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 56,
                          color: AppColors.eco,
                        ),
                        const SizedBox(height: AppSpacing.m),
                        Text(
                          '+${_selectedPack ?? 0} coins',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.titleM,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_checkout)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.language_rounded,
                          size: 48,
                          color: AppColors.gold,
                        ),
                        const SizedBox(height: AppSpacing.m),
                        Text(
                          'Complete payment in your browser',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Your coins will appear automatically once the payment completes.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            color: textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_momoPending)
                  _buildMomoPending(textPrimary, textSecondary)
                else ...[
                  // Pricing region — tap to override the device locale. The
                  // choice persists and re-prices the packages below.
                  _buildRegionRow(textPrimary, textSecondary),
                  const SizedBox(height: AppSpacing.l),

                  // Payment method: Card (Stripe checkout) or Mobile Money
                  // (Paystack USSD/STK push).
                  Row(
                    children: [
                      Expanded(
                        child: _buildMethodChip(
                          label: 'Card',
                          icon: Icons.credit_card_rounded,
                          selected: !_mobileMoney,
                          onTap: () => setState(() => _mobileMoney = false),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                      Expanded(
                        child: _buildMethodChip(
                          label: 'Mobile Money',
                          icon: Icons.smartphone_rounded,
                          selected: _mobileMoney && _momoSupported,
                          onTap: _momoSupported
                              ? () => setState(() => _mobileMoney = true)
                              : null,
                        ),
                      ),
                    ],
                  ),
                  if (!_momoSupported) ...[
                    const SizedBox(height: AppSpacing.s),
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 13,
                          color: textSecondary.withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            'Mobile money is available in Ghana only.',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.micro,
                              color: textSecondary.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.l),

                  if (_mobileMoney) ...[
                    _buildMomoNetworkField(textPrimary, textSecondary),
                  ],
                  for (final pack in _packages)
                    _buildPackTile(pack, textPrimary, textSecondary),
                  const SizedBox(height: AppSpacing.m),
                  SizedBox(
                    width: double.infinity,
                    height: AppSpacing.primaryButtonHeight,
                    child: GestureDetector(
                      onTap: _submitting
                          ? null
                          : (_mobileMoney ? _purchaseMobileMoney : _purchase),
                      child: AnimatedContainer(
                        duration: AppAnimations.press,
                        decoration: BoxDecoration(
                          color: _buyEnabled
                              ? AppColors.gold
                              : AppColors.gold.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(AppRadius.button),
                        ),
                        child: Center(
                          child: _submitting
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.black,
                                  ),
                                )
                              : Text(
                                  _buyLabel,
                                  style: TextStyle(
                                    fontFamily: AppTypography.fontFamily,
                                    fontSize: AppTypography.button,
                                    fontWeight: FontWeight.w800,
                                    color: _buyEnabled
                                        ? Colors.black
                                        : AppColors.darkTextSecondary,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMomoNetworkField(Color textPrimary, Color textSecondary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Mobile money network',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.caption,
            fontWeight: FontWeight.w700,
            color: textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          children: [
            for (final p in MobileMoneyProvider.values)
              GestureDetector(
                onTap: () => setState(() => _provider = p),
                child: AnimatedContainer(
                  duration: AppAnimations.press,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.m,
                    vertical: AppSpacing.s,
                  ),
                  decoration: BoxDecoration(
                    color: _provider == p
                        ? AppColors.sky.withValues(alpha: 0.2)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(AppRadius.s),
                    border: Border.all(
                      color: _provider == p
                          ? AppColors.sky.withValues(alpha: 0.6)
                          : Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Text(
                    p.label,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      fontWeight: FontWeight.w700,
                      color: _provider == p ? AppColors.sky : textPrimary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.m),
        _buildPhoneField(textPrimary, textSecondary),
        const SizedBox(height: AppSpacing.l),
      ],
    );
  }

  Widget _buildPhoneField(Color textPrimary, Color textSecondary) {
    return TextField(
      controller: _phoneController,
      keyboardType: TextInputType.phone,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.body,
        fontWeight: FontWeight.w600,
        color: textPrimary,
      ),
      decoration: InputDecoration(
        prefixText: '+233 ',
        prefixStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          fontWeight: FontWeight.w600,
          color: textSecondary,
        ),
        hintText: '24 123 4567',
        hintStyle: TextStyle(color: textSecondary.withValues(alpha: 0.4)),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.mPlus,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: BorderSide.none,
        ),
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _buildPackTile(
    CoinPackage pack,
    Color textPrimary,
    Color textSecondary,
  ) {
    final coins = pack.coins;
    final selected = _selectedPack == coins;
    final bonus = coins >= 2000 ? 'BONUS' : null;

    return GestureDetector(
      onTap: () => setState(() => _selectedPack = coins),
      child: AnimatedContainer(
        duration: AppAnimations.press,
        margin: const EdgeInsets.only(bottom: AppSpacing.s),
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: selected ? 0.1 : 0.04),
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Icon(
                Icons.monetization_on_rounded,
                size: 20,
                color: AppColors.gold,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Row(
                children: [
                  Text(
                    '$coins',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s),
                  if (bonus != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.coral.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(AppRadius.s),
                      ),
                      child: Text(
                        bonus,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.micro,
                          fontWeight: FontWeight.w800,
                          color: AppColors.coral,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Text(
              pack.priceLabel,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w800,
                color: selected ? AppColors.gold : textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Region picker sheet
// ═══════════════════════════════════════════════════════════════════

/// Lets the user override the device-locale pricing region. Selecting a
/// region re-prices the coin packages via [walletProvider]; non-Ghana
/// regions fall back to card payment (mobile money is a Ghana channel).
/// Shared by the wallet coins sheet and the Settings page.
class RegionPickerSheet extends StatelessWidget {
  const RegionPickerSheet({super.key, required this.currentCode});

  final String currentCode;

  @override
  Widget build(BuildContext context) {
    final textPrimary = AppColors.darkTextPrimary;
    final textSecondary = AppColors.darkTextSecondary;

    return Container(
      decoration: _sheetChrome(context),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.s,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _dragHandle(),
              const SizedBox(height: AppSpacing.m),
              Text(
                'Pricing region',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.titleS,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Prices update instantly. Mobile money is only available in Ghana — other regions pay by card.',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              for (final region in coinRegions)
                _buildRegionTile(context, region, textPrimary, textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRegionTile(
    BuildContext context,
    CoinRegion region,
    Color textPrimary,
    Color textSecondary,
  ) {
    final selected = region.code == currentCode;
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(region.code),
      child: AnimatedContainer(
        duration: AppAnimations.press,
        margin: const EdgeInsets.only(bottom: AppSpacing.s),
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: selected ? 0.1 : 0.04),
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: selected
                ? AppColors.sky.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.sky.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Icon(
                Icons.public_rounded,
                size: 18,
                color: AppColors.sky,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Text(
                region.name,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
            ),
            Text(
              region.currency,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w800,
                color: selected ? AppColors.sky : textSecondary,
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 20,
              color: selected ? AppColors.sky : textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Payout methods sheet
// ═══════════════════════════════════════════════════════════════════

class WalletPayoutMethodsSheet extends StatelessWidget {
  const WalletPayoutMethodsSheet({super.key, required this.methods});

  final List<WithdrawalMethod> methods;

  @override
  Widget build(BuildContext context) {
    final textPrimary = AppColors.darkTextPrimary;
    final textSecondary = AppColors.darkTextSecondary;

    return Container(
      decoration: _sheetChrome(context),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.s,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _dragHandle(),
              const SizedBox(height: AppSpacing.m),
              Text(
                'Payout methods',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.titleS,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${methods.length} saved · Manage in settings',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              for (final m in methods)
                Container(
                  margin: const EdgeInsets.only(bottom: AppSpacing.s),
                  padding: const EdgeInsets.all(AppSpacing.m),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(AppRadius.m),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: m.type.color.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Icon(m.type.icon, size: 18, color: m.type.color),
                      ),
                      const SizedBox(width: AppSpacing.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.name,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.body,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            Text(
                              m.detail,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.caption,
                                color: textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (m.isDefault)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(AppRadius.s),
                          ),
                          child: Text(
                            'DEFAULT',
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
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Shared helpers
// ═══════════════════════════════════════════════════════════════════

BoxDecoration _sheetChrome(BuildContext context) {
  return BoxDecoration(
    color: const Color(0xFF141414),
    borderRadius: const BorderRadius.vertical(
      top: Radius.circular(AppRadius.xl),
    ),
    border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.5),
        blurRadius: 30,
        offset: const Offset(0, -6),
      ),
    ],
  );
}

Widget _dragHandle() {
  return Center(
    child: Container(
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
    ),
  );
}

extension on WithdrawalMethodType {
  Color get color => switch (this) {
    WithdrawalMethodType.bank => AppColors.indigo,
    WithdrawalMethodType.mobileMoney => AppColors.eco,
    WithdrawalMethodType.card => AppColors.coral,
  };
}
