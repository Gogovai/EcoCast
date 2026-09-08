import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Mirrors the React `SectionHeader` (`src/App.tsx`): a 17px section title
/// with an optional eco "See All" action, padded 20px horizontally with a
/// 14px bottom margin.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.leading,
    this.onSeeAll,
  });

  final String title;

  /// Optional leading widget (e.g. a [LiveDot]) rendered before the title.
  final Widget? leading;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final titleColor = AppColors.textPrimary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.mPlus,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: AppSpacing.xs)],
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.section,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (onSeeAll != null)
            Semantics(
              label: 'See all $title',
              button: true,
              child: GestureDetector(
                onTap: onSeeAll,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Text(
                    'See All',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accentTextAdaptive,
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
