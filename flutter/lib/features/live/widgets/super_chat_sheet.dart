import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../repositories/super_chat_repository.dart';
import '../../wallet/wallet_provider.dart';

/// Amount presets offered in the super chat composer (in coins).
const List<int> kSuperChatAmounts = [50, 100, 200, 500];

/// Opens the super chat composer for [roomId] (Podbean §9).
Future<void> showSuperChatSheet(
  BuildContext context, {
  required int roomId,
  required String userName,
  required String userAvatar,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SuperChatSheet(
      roomId: roomId,
      userName: userName,
      userAvatar: userAvatar,
    ),
  );
}

class _SuperChatSheet extends ConsumerStatefulWidget {
  const _SuperChatSheet({
    required this.roomId,
    required this.userName,
    required this.userAvatar,
  });

  final int roomId;
  final String userName;
  final String userAvatar;

  @override
  ConsumerState<_SuperChatSheet> createState() => _SuperChatSheetState();
}

class _SuperChatSheetState extends ConsumerState<_SuperChatSheet> {
  final TextEditingController _message = TextEditingController();
  int _amount = kSuperChatAmounts.first;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final text = _message.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Add a message to your super chat.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(superChatRepositoryProvider).send(
            roomId: widget.roomId,
            message: text,
            amount: _amount,
            userName: widget.userName,
            userAvatar: widget.userAvatar,
          );
      // Keep the wallet pill / balance in step with the charge.
      unawaited(ref.read(walletProvider.notifier).load());
      if (mounted) Navigator.of(context).pop();
    } on SuperChatException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not send the super chat. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final balance = ref.watch(walletProvider).balance?.coins ?? 0;
    final canAfford = balance >= _amount;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.group),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.m,
              AppSpacing.l,
              AppSpacing.l,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.l),

                Row(
                  children: [
                    const Icon(
                      Icons.workspace_premium_rounded,
                      color: Color(0xFFE63946),
                      size: 22,
                    ),
                    const SizedBox(width: AppSpacing.s),
                    Expanded(
                      child: Text(
                        'Send a Super Chat',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.titleL,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    _BalancePill(balance: balance),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Your message is pinned above the chat for a duration that '
                  'grows with the amount.',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.l),

                // Message
                TextField(
                  controller: _message,
                  maxLength: 200,
                  maxLines: 3,
                  minLines: 2,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.bodyL,
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Say something nice…',
                    hintStyle: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.bodyL,
                      color: AppColors.textTertiary,
                    ),
                    filled: true,
                    fillColor: AppColors.inputFill,
                    counterStyle: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      color: AppColors.textTertiary,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.m),

                // Amount presets
                Row(
                  children: [
                    for (final amount in kSuperChatAmounts) ...[
                      Expanded(
                        child: _AmountChip(
                          amount: amount,
                          selected: amount == _amount,
                          onTap: () => setState(() => _amount = amount),
                        ),
                      ),
                      if (amount != kSuperChatAmounts.last)
                        const SizedBox(width: AppSpacing.s),
                    ],
                  ],
                ),

                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.m),
                  Text(
                    _error!,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      color: AppColors.coral,
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.l),
                SizedBox(
                  width: double.infinity,
                  height: AppSpacing.authButtonHeight,
                  child: FilledButton(
                    onPressed: (_busy || !canAfford) ? null : _send,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE63946),
                      foregroundColor: AppColors.onAccent,
                      disabledBackgroundColor: AppColors.surfaceSubtle,
                      disabledForegroundColor: AppColors.textTertiary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onAccent,
                            ),
                          )
                        : Text(
                            canAfford
                                ? 'Send $_amount coins'
                                : 'Not enough coins',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.button,
                              fontWeight: FontWeight.w800,
                              color: canAfford
                                  ? AppColors.onAccent
                                  : AppColors.textTertiary,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({
    required this.amount,
    required this.selected,
    required this.onTap,
  });

  final int amount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE63946) : AppColors.inputFill,
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: selected ? const Color(0xFFE63946) : AppColors.border,
          ),
        ),
        child: Text(
          '$amount',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.bodyL,
            fontWeight: FontWeight.w800,
            color: selected ? AppColors.onAccent : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _BalancePill extends StatelessWidget {
  const _BalancePill({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.evergreenSoft,
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.toll_rounded, size: 14, color: Color(0xFFE63946)),
          const SizedBox(width: 4),
          Text(
            '$balance',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w800,
              color: Color(0xFFE63946),
            ),
          ),
        ],
      ),
    );
  }
}
