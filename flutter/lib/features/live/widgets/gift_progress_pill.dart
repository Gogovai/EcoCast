import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/glass_container.dart';
import '../gift_provider.dart';
import 'live_room_hud.dart';

/// A compact glass pill showing gift progress in the live room sub-header.
///
/// Displays a gift icon and the current progress (e.g. "0/1") from the
/// real gift system. Reads from [giftProvider] — no fabricated data.
///
/// Matches the reference layout: a small pill in the top-right area below
/// the header row.
class GiftProgressPill extends ConsumerWidget {
  const GiftProgressPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final giftState = ref.watch(giftProvider);
    // The gift count from the session — derived from recent gifts sent.
    final sentCount = giftState.recentGifts.length;
    // Target could come from a room goal; default to 1 for the UI.
    const targetCount = 1;

    return GlassContainer(
      spec: hudGlassSpec(context),
      borderRadius: BorderRadius.circular(AppRadius.circle),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sPlus,
        vertical: AppSpacing.xxs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.card_giftcard_rounded,
            size: 12,
            color: AppColors.amber,
          ),
          const SizedBox(width: 4),
          Text(
            '$sentCount/$targetCount',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w700,
              color: AppColors.onImage,
            ),
          ),
        ],
      ),
    );
  }
}
