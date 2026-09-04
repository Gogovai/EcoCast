import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../theme/app_colors.dart';
import '../theme/app_gradients.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_typography.dart';

/// Animated Follow / Following pill mirroring the React profile & podcast
/// detail Follow button: eco gradient when not following, outlined (muted)
/// when following.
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

    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        onTap: onPressed,
        child: AnimatedContainer(
          duration: AppAnimations.toggle,
          curve: Curves.easeOutCubic,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: following ? null : AppGradients.primary,
            color: following ? Colors.transparent : null,
            borderRadius: BorderRadius.circular(AppRadius.thumb),
            border: Border.all(
              color: following ? AppColors.border : Colors.transparent,
            ),
            boxShadow: following ? null : AppShadows.buttonSmall(AppColors.eco),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: following ? AppColors.textSecondary : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
