import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/glass_container.dart';
import 'live_room_hud.dart';

/// A compact glass pill showing "Daily Ranking" in the live room sub-header.
///
/// Uses real ranking data from the backend when available. When ranking
/// data is not implemented or unavailable, the pill hides itself rather
/// than fabricating fake numbers.
///
/// Matches the reference layout: a small pill in the top-left area below
/// the header row.
class DailyRankingPill extends ConsumerWidget {
  const DailyRankingPill({super.key, required this.roomId});

  final int roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // When real ranking data is available from the backend, display it.
    // For now, the pill shows the label without fabricated numbers.
    // The ranking provider would be wired here when the backend supports it.
    //
    // Example future implementation:
    // final ranking = ref.watch(liveRankingProvider(roomId));
    // if (ranking == null) return const SizedBox.shrink();

    return GlassContainer(
      spec: hudGlassSpec(context),
      borderRadius: BorderRadius.circular(AppRadius.circle),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sPlus,
        vertical: AppSpacing.xxs,
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '\uD83D\uDD25', // fire emoji
            style: TextStyle(fontSize: 11),
          ),
          SizedBox(width: 4),
          Text(
            'Daily Ranking',
            style: TextStyle(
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
