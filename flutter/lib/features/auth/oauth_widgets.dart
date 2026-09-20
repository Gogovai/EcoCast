import 'dart:math' show pi;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';

/// Whether Apple sign-in should be offered on this platform (iOS only).
bool get isAppleSignInAvailable => !kIsWeb && Platform.isIOS;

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

/// Official Google multicolor "G" logo — matches Google branding guidelines.
///
/// Four colored segments (blue #4285F4, red #EA4335, yellow #FBBC05,
/// green #34A853) forming the classic Google "G" mark on a white circle.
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

  // Official Google brand colors.
  static const _blue = Color(0xFF4285F4);
  static const _red = Color(0xFFEA4335);
  static const _yellow = Color(0xFFFBBC05);
  static const _green = Color(0xFF34A853);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width / 2;

    // White background circle.
    final bgPaint = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(cx, cy), radius, bgPaint);

    // Draw the "G" shape using colored arcs/segments.
    // The Google G is composed of: a blue top arc, red right arc,
    // yellow bottom arc, green left arc, and a blue horizontal bar.
    final arcRect = Rect.fromCircle(center: Offset(cx, cy), radius: radius * 0.72);
    final arcWidth = radius * 0.18;

    // Top arc — blue (from ~270° to ~360°, i.e. top-right quadrant)
    final bluePaint = Paint()
      ..color = _blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, -pi / 2, pi / 2, false, bluePaint);

    // Right arc — red (from ~0° to ~90°, i.e. bottom-right quadrant)
    final redPaint = Paint()
      ..color = _red
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, 0, pi / 2, false, redPaint);

    // Bottom arc — yellow (from ~90° to ~180°, i.e. bottom-left quadrant)
    final yellowPaint = Paint()
      ..color = _yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, pi / 2, pi / 2, false, yellowPaint);

    // Left arc — green (from ~180° to ~270°, i.e. top-left quadrant)
    final greenPaint = Paint()
      ..color = _green
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, pi, pi / 2, false, greenPaint);

    // Horizontal blue bar (the "G" crossbar) extending from center to right.
    final barPaint = Paint()
      ..color = _blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    final barY = cy;
    final barStart = Offset(cx - radius * 0.08, barY);
    final barEnd = Offset(cx + radius * 0.72, barY);
    canvas.drawLine(barStart, barEnd, barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Audiomack-style OAuth buttons — Continue with Google/Apple/Facebook/Email.
///
/// All buttons are identical: 52px height, 26px pill, #282828 bg,
/// 16px Medium white text, 24px icon left-aligned.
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
          variant: AuthButtonVariant.secondary,
          isDark: isDark,
        ),
        if (showApple) ...[
          const SizedBox(height: AppSpacing.m),
          AuthActionButton(
            label: 'Continue with Apple',
            icon: const Icon(
              Icons.apple_rounded,
              color: Colors.white,
              size: 24,
            ),
            isLoading: isLoading,
            onPressed: onApplePressed,
            variant: AuthButtonVariant.secondary,
            isDark: isDark,
          ),
        ],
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
