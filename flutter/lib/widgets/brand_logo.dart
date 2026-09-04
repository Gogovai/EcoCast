import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_gradients.dart';
import '../core/theme/app_radius.dart';

/// The single EcoCast brand mark — the gradient tile with the podcast-waves
/// icon. Used on the splash screen and the Welcome Back / Sign In screen so
/// the logo is identical everywhere in the app.
///
/// Mirrors the React `LogoMark` exactly: 80×80 (scaled by [size]), rounded
/// corners, the `AppGradients.primary` gradient and the waves SVG icon.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 80, this.glow = false});

  /// Edge length of the square logo tile.
  final double size;

  /// Whether to render the eco pulse glow behind the tile (splash only).
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final icon = SizedBox(
      width: size * 0.525,
      height: size * 0.525,
      child: const CustomPaint(painter: PodcastWavesIcon()),
    );

    final tile = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppGradients.primary,
        borderRadius: BorderRadius.circular(AppRadius.xl * (size / 80)),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: AppColors.eco.withValues(alpha: 0.38),
                  blurRadius: 50,
                  spreadRadius: 0,
                  offset: const Offset(0, 20),
                ),
              ]
            : null,
      ),
      child: icon,
    );

    return tile;
  }
}

/// Custom painter that draws the podcast waves SVG icon exactly as in the
/// React brand mark:
/// ```svg
/// <path d="M7 29 Q21 5 35 29" stroke="white" strokeWidth="3.5" strokeLinecap="round" fill="none" />
/// <path d="M2 34 Q21 -2 40 34" stroke="white" strokeWidth="2" strokeLinecap="round" fill="none" opacity="0.45" />
/// <circle cx="21" cy="21" r="3.5" fill="white" />
/// ```
class PodcastWavesIcon extends CustomPainter {
  const PodcastWavesIcon();

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 42;
    final scaleY = size.height / 42;

    // Inner wave: M7 29 Q21 5 35 29
    final innerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5 * scaleX
      ..strokeCap = StrokeCap.round;

    final innerPath = Path()
      ..moveTo(7 * scaleX, 29 * scaleY)
      ..quadraticBezierTo(21 * scaleX, 5 * scaleY, 35 * scaleX, 29 * scaleY);

    canvas.drawPath(innerPath, innerPaint);

    // Outer wave: M2 34 Q21 -2 40 34, opacity 0.45
    final outerPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * scaleX
      ..strokeCap = StrokeCap.round;

    final outerPath = Path()
      ..moveTo(2 * scaleX, 34 * scaleY)
      ..quadraticBezierTo(21 * scaleX, -2 * scaleY, 40 * scaleX, 34 * scaleY);

    canvas.drawPath(outerPath, outerPaint);

    // Center dot: cx=21 cy=21 r=3.5
    final dotPaint = Paint()..color = Colors.white;
    canvas.drawCircle(
      Offset(21 * scaleX, 21 * scaleY),
      3.5 * scaleX,
      dotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
