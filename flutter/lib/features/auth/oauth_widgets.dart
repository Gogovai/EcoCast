import 'dart:math' show pi;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';

/// Auth button variant.
enum AuthButtonVariant { primary, secondary, tertiary }

/// Audiomack-style auth button — 52px height, 26px pill radius, #282828 bg.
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
          color: isPrimary ? AppColors.amber : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppRadius.button),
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
                        color: isPrimary ? const Color(0xFF000000) : AppColors.amber,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        icon,
                        const SizedBox(width: 12),
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: isPrimary
                                ? const Color(0xFF000000)
                                : Colors.white,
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

class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 24,
      height: 24,
      child: _GoogleGIcon(),
    );
  }
}

class _GoogleGIcon extends StatelessWidget {
  const _GoogleGIcon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _GoogleGPainter(),
      size: const Size(24, 24),
    );
  }
}

class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width / 2;

    // Draw the "G" using 4 colored arc segments.
    final arcRect = Rect.fromCircle(center: Offset(cx, cy), radius: radius * 0.7);
    final arcWidth = radius * 0.2;

    // Blue: top-right arc
    final bluePaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, -pi * 0.75, pi * 0.5, false, bluePaint);

    // Red: right side going down
    final redPaint = Paint()
      ..color = const Color(0xFFEA4335)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, -pi * 0.25, pi * 0.35, false, redPaint);

    // Yellow: bottom-right to bottom
    final yellowPaint = Paint()
      ..color = const Color(0xFFFBBC05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, pi * 0.1, pi * 0.4, false, yellowPaint);

    // Green: bottom to bottom-left
    final greenPaint = Paint()
      ..color = const Color(0xFF34A853)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, pi * 0.5, pi * 0.3, false, greenPaint);

    // Horizontal bar (blue, extends inward from the right opening)
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    final barY = cy;
    final barStart = Offset(cx - radius * 0.05, barY);
    final barEnd = Offset(cx + radius * 0.7, barY);
    canvas.drawLine(barStart, barEnd, barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Audiomack-style OAuth buttons — Continue with Google/Email.
///
/// All buttons are identical: 52px height, 26px pill, #282828 bg,
/// 16px Medium white text, 24px icon left-aligned.
class OAuthButtons extends StatelessWidget {
  const OAuthButtons({
    super.key,
    required this.isDark,
    required this.isLoading,
    required this.onGooglePressed,
  });

  final bool isDark;
  final bool isLoading;
  final VoidCallback onGooglePressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AuthActionButton(
          label: 'Continue with Google',
          icon: const GoogleLogo(),
          isLoading: isLoading,
          onPressed: onGooglePressed,
          variant: AuthButtonVariant.secondary,
          isDark: isDark,
        ),
        const SizedBox(height: AppSpacing.m),
        AuthActionButton(
          label: 'Continue with Email',
          icon: const Icon(
            Icons.email_outlined,
            color: AppColors.amber,
            size: 24,
          ),
          isLoading: isLoading,
          onPressed: () {},
          variant: AuthButtonVariant.secondary,
          isDark: isDark,
        ),
      ],
    );
  }
}
