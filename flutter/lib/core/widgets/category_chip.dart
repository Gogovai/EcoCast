import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Mirrors the React Discover category chips (`src/App.tsx`): a rounded pill
/// that animates onto the eco gradient when selected.
///
/// Shared by the Discover (filter) and Live (category) tab filters.
class CategoryChip extends StatelessWidget {
  const CategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.textSecondary;

    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppAnimations.toggle,
          curve: AppAnimations.springOut,
          // React `8px 18px` pill padding.
          padding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: AppSpacing.s,
          ),
          // Audiomack-style selected state: gold-tinted capsule + gold
          // active text — no colored border, no heavy shadow, no gradient.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.circle),
            color: selected ? AppColors.accentSoft : AppColors.containerFill,
            border: Border.all(
              color: selected ? AppColors.accentLine : AppColors.cardBorder,
            ),
            boxShadow: selected
                ? null
                : (isDark ? null : AppShadows.chipRest),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.cardTitle,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? AppColors.accent : muted,
            ),
          ),
        ),
      ),
    );
  }
}
