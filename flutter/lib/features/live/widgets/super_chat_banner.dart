import 'package:ecocast/features/live/widgets/live_identity.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../repositories/super_chat_repository.dart';

/// Pinned super chat shown above the chat feed for the duration paid for
/// (Podbean §9). Newest active super chat wins; the audience can tap it away
/// for themselves without affecting anyone else.
///
/// The ticker is armed lazily only while a super chat is on screen, so an
/// idle room (or a widget test) never leaves a live timer behind.
class SuperChatBanner extends ConsumerStatefulWidget {
  const SuperChatBanner({super.key, required this.roomId});

  final int roomId;

  @override
  ConsumerState<SuperChatBanner> createState() => _SuperChatBannerState();
}

class _SuperChatBannerState extends ConsumerState<SuperChatBanner> {
  Timer? _ticker;
  final Set<String> _dismissed = <String>{};

  void _syncTicker({required bool needed}) {
    if (needed && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!needed && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chats =
        ref.watch(superChatsProvider(widget.roomId)).value ??
        const <SuperChat>[];
    final active = chats
        .where((c) => c.remaining > Duration.zero && !_dismissed.contains(c.id))
        .toList();

    _syncTicker(needed: active.isNotEmpty);
    if (active.isEmpty) return const SizedBox.shrink();

    final chat = active.last;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        AppSpacing.s,
        AppSpacing.m,
        0,
      ),
      child: GestureDetector(
        onTap: () => setState(() => _dismissed.add(chat.id)),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.m),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.l),
            border: Border.all(
              color: const Color(0xFFE63946).withValues(alpha: 0.6),
              width: 1.5,
            ),
            boxShadow: const [
              BoxShadow(
                color: AppColors.liveRoomScrim,
                blurRadius: 18,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Amount badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFE63946), Color(0xFFC62F3B)],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.circle),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.toll_rounded,
                      size: 13,
                      color: AppColors.onAccent,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${chat.amount}',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w900,
                        color: AppColors.onAccent,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LiveIdentity(
                      chat.userId,
                      Text(
                        chat.userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFE63946),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      chat.message,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.bodyL,
                        height: 1.35,
                        color: AppColors.textPrimary,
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
