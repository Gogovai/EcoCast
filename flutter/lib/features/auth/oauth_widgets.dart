import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';

/// Whether Apple sign-in should be offered on this platform (iOS only).
bool get isAppleSignInAvailable => !kIsWeb && Platform.isIOS;

/// Button variant used by the auth actions.
enum AuthButtonVariant { primary, secondary, tertiary }

/// Full-width auth action button (Google / Apple / email CTA).
class AuthActionButton extends StatelessWidget {
  const AuthActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.variant,
    required this.isDark,
    this.isLoading = false,
  });

  final String label;
  final Widget icon;
  final VoidCallback onPressed;
  final AuthButtonVariant variant;
  final bool isDark;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isPrimary = variant == AuthButtonVariant.primary;
    return SizedBox(
      width: double.infinity,
      height: AppSpacing.authButtonHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: isPrimary ? AppGradients.primary : null,
          color: !isPrimary ? (AppColors.surface) : null,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: !isPrimary
              ? Border.all(
                  color: isDark
                      ? AppColors.darkTextPrimary.withValues(alpha: 0.08)
                      : AppColors.lightTextPrimary.withValues(alpha: 0.08),
                )
              : null,
          boxShadow: isPrimary ? AppShadows.buttonPrimary(AppColors.eco) : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: isLoading ? null : onPressed,
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: Center(
              child: isLoading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: isPrimary ? Colors.white : AppColors.eco,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        icon,
                        const SizedBox(width: AppSpacing.s),
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.button,
                            fontWeight: FontWeight.w700,
                            color: isPrimary
                                ? Colors.white
                                : (isDark
                                    ? AppColors.darkTextPrimary
                                    : AppColors.lightTextPrimary),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Google "G" logo (pure Flutter, no assets).
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 22,
      height: 22,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
        ),
        child: Center(
          child: Text(
            'G',
            style: TextStyle(
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w800,
              color: Color(0xFF4285F4),
            ),
          ),
        ),
      ),
    );
  }
}

/// Google + Apple (iOS) social sign-in row with a trailing "or" divider.
///
/// Renders "Continue with Google" and, on iOS, "Continue with Apple".
/// Used at the top of the Login and Register forms so OAuth is always
/// reachable from the auth flow.
class OAuthButtons extends StatelessWidget {
  const OAuthButtons({
    super.key,
    required this.isDark,
    required this.isLoading,
    required this.onGooglePressed,
    required this.onApplePressed,
    this.showApple = false,
  });

  final bool isDark;
  final bool isLoading;
  final VoidCallback onGooglePressed;
  final VoidCallback onApplePressed;
  final bool showApple;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AuthActionButton(
          label: 'Continue with Google',
          icon: const GoogleLogo(),
          isLoading: isLoading,
          onPressed: onGooglePressed,
          variant: AuthButtonVariant.primary,
          isDark: isDark,
        ),
        if (showApple) ...[
          const SizedBox(height: AppSpacing.m),
          AuthActionButton(
            label: 'Continue with Apple',
            icon: Icon(
              Icons.apple_rounded,
              color: isDark ? Colors.white : Colors.black,
              size: 22,
            ),
            isLoading: isLoading,
            onPressed: onApplePressed,
            variant: AuthButtonVariant.secondary,
            isDark: isDark,
          ),
        ],
        const SizedBox(height: AppSpacing.xxl),
        _buildDivider(isDark),
        const SizedBox(height: AppSpacing.m),
      ],
    );
  }

  Widget _buildDivider(bool isDark) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 1,
            color: isDark
                ? AppColors.darkTextPrimary.withValues(alpha: 0.1)
                : AppColors.lightTextPrimary.withValues(alpha: 0.1),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
          child: Text(
            'or',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.darkTextTertiary
                  : AppColors.lightTextTertiary,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 1,
            color: isDark
                ? AppColors.darkTextPrimary.withValues(alpha: 0.1)
                : AppColors.lightTextPrimary.withValues(alpha: 0.1),
          ),
        ),
      ],
    );
  }
}
