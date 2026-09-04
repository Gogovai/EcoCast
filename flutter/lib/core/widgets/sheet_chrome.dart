import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../icons/icon_sizes.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Shared bottom-sheet chrome used by every option / queue / action sheet in
/// the app: a rounded-28 themed surface with a drag handle, optional title +
/// subtitle, then arbitrary children.
class SheetChrome extends StatelessWidget {
  const SheetChrome({
    super.key,
    this.title,
    this.subtitle,
    required this.children,
  });

  final String? title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sPlus,
        AppSpacing.xl,
        MediaQuery.paddingOf(context).bottom + AppSpacing.l,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textFaint,
                borderRadius: BorderRadius.circular(AppRadius.micro),
              ),
            ),
          ),
          if (title != null) ...[
            const SizedBox(height: AppSpacing.l),
            Text(
              title!,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.section,
                fontWeight: FontWeight.w700,
                color: text,
              ),
            ),
          ],
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.s),
            Text(
              subtitle!,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: muted,
              ),
            ),
          ],
          if (title != null || subtitle != null)
            const SizedBox(height: AppSpacing.m),
          ...children,
        ],
      ),
    );
  }
}

/// A bottom sheet presenting a single-choice list of options. The currently
/// selected option is highlighted with the eco accent + a checkmark.
class OptionSheet extends StatelessWidget {
  const OptionSheet({
    super.key,
    required this.title,
    this.subtitle,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final String? subtitle;
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return SheetChrome(
      title: title,
      subtitle: subtitle,
      children: [
        for (final option in options)
          _OptionRow(
            option: option,
            selected: option == selected,
            onTap: () => onSelect(option),
          ),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final String option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppAnimations.press,
        margin: const EdgeInsets.only(bottom: AppSpacing.s),
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.mPlus),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.eco.withValues(alpha: 0x14 / 255)
              : AppColors.surfaceSoft,
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: selected
                ? AppColors.eco.withValues(alpha: 0x30 / 255)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                option,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.eco : text,
                ),
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_rounded,
                color: AppColors.eco,
                size: AppIconSizes.action,
              ),
          ],
        ),
      ),
    );
  }
}
