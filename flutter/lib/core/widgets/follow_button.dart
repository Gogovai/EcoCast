import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import 'ecocast_icon.dart';

/// Compact follow control with a clear selected/unselected state.
class FollowButton extends StatelessWidget {
  const FollowButton({
    super.key,
    required this.following,
    required this.onPressed,
  });

  final bool following;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = following ? 'Following' : 'Follow';
    final foreground = following ? AppColors.textSecondary : const Color(0xFF231803);

    return Semantics(
      label: label,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppRadius.button),
          child: AnimatedContainer(
            duration: AppAnimations.toggle,
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 44, minWidth: 88),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: following ? AppColors.surfaceSoft : AppColors.amber,
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: Border.all(
                color: following ? AppColors.border : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (following) ...[
                  EcoCastIcon(
                    EcoCastIconType.check,
                    size: 15,
                    color: foreground,
                  ),
                  const SizedBox(width: AppSpacing.xsPlus),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w700,
                    color: foreground,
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
