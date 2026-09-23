import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Platform-provider marks used by the authentication surface.
enum AuthProvider { google }

class AuthProviderIcon extends StatelessWidget {
  const AuthProviderIcon(
    this.provider, {
    super.key,
    this.size = 22,
    this.color,
  });

  final AuthProvider provider;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _AuthProviderIconPainter(
        provider,
        color ?? Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}

class _AuthProviderIconPainter extends CustomPainter {
  const _AuthProviderIconPainter(this.provider, this.color);

  final AuthProvider provider;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _paintGoogle(canvas, size);
  }

  void _paintGoogle(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = size.width / 2;

    final arcRect = Rect.fromCircle(center: Offset(cx, cy), radius: radius * 0.7);
    final arcWidth = radius * 0.2;

    // Blue: top-right arc
    final bluePaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, -math.pi * 0.75, math.pi * 0.5, false, bluePaint);

    // Red: right side going down
    final redPaint = Paint()
      ..color = const Color(0xFFEA4335)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, -math.pi * 0.25, math.pi * 0.35, false, redPaint);

    // Yellow: bottom-right to bottom
    final yellowPaint = Paint()
      ..color = const Color(0xFFFBBC05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, math.pi * 0.1, math.pi * 0.4, false, yellowPaint);

    // Green: bottom to bottom-left
    final greenPaint = Paint()
      ..color = const Color(0xFF34A853)
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, math.pi * 0.5, math.pi * 0.3, false, greenPaint);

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
  bool shouldRepaint(covariant _AuthProviderIconPainter oldDelegate) =>
      oldDelegate.provider != provider || oldDelegate.color != color;
}
