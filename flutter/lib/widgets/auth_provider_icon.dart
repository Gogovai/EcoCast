import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Platform-provider marks used by the authentication surface.
///
/// These are drawn as vectors instead of Material glyphs so the provider
/// buttons use recognizable Google and Apple marks consistently on web,
/// Android, iOS and desktop.
enum AuthProvider { google, apple }

class AuthProviderIcon extends StatelessWidget {
  const AuthProviderIcon(
    this.provider, {
    super.key,
    this.size = 22,
  });

  final AuthProvider provider;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _AuthProviderIconPainter(provider),
    );
  }
}

class _AuthProviderIconPainter extends CustomPainter {
  const _AuthProviderIconPainter(this.provider);

  final AuthProvider provider;

  @override
  void paint(Canvas canvas, Size size) {
    if (provider == AuthProvider.google) {
      _paintGoogle(canvas, size);
    } else {
      _paintApple(canvas, size);
    }
  }

  void _paintGoogle(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.39;
    final strokeWidth = size.width * 0.18;

    final colors = <Color>[
      const Color(0xFF4285F4),
      const Color(0xFF34A853),
      const Color(0xFFFBBC05),
      const Color(0xFFEA4335),
    ];

    final starts = <double>[
      -math.pi * 0.24,
      math.pi * 0.26,
      math.pi * 0.78,
      math.pi * 1.27,
    ];
    final sweeps = <double>[
      math.pi * 0.49,
      math.pi * 0.52,
      math.pi * 0.49,
      math.pi * 0.49,
    ];

    for (var i = 0; i < colors.length; i++) {
      final paint = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        starts[i],
        sweeps[i],
        false,
        paint,
      );
    }

    final blue = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(
      Offset(size.width * 0.52, size.height * 0.50),
      Offset(size.width * 0.91, size.height * 0.50),
      blue,
    );
  }

  void _paintApple(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.save();
    canvas.scale(scale, scale);

    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;

    final body = Path()
      ..moveTo(16.4, 12.4)
      ..cubicTo(16.4, 9.8, 18.5, 8.6, 18.6, 8.5)
      ..cubicTo(17.4, 6.7, 15.4, 6.5, 14.7, 6.5)
      ..cubicTo(13.0, 6.3, 11.4, 7.5, 10.5, 7.5)
      ..cubicTo(9.5, 7.5, 8.2, 6.5, 6.8, 6.6)
      ..cubicTo(4.9, 6.6, 3.1, 7.7, 2.1, 9.3)
      ..cubicTo(0.1, 12.7, 1.6, 17.8, 3.6, 20.3)
      ..cubicTo(4.6, 21.5, 5.8, 22.8, 7.3, 22.8)
      ..cubicTo(8.8, 22.7, 9.4, 21.8, 11.2, 21.8)
      ..cubicTo(13.0, 21.8, 13.5, 22.8, 15.1, 22.7)
      ..cubicTo(16.7, 22.7, 17.7, 21.5, 18.7, 20.2)
      ..cubicTo(19.8, 18.7, 20.3, 17.3, 20.4, 17.2)
      ..cubicTo(20.3, 17.1, 16.4, 15.6, 16.4, 12.4)
      ..close();
    canvas.drawPath(body, paint);

    final leaf = Path()
      ..moveTo(13.2, 4.9)
      ..cubicTo(14.0, 3.9, 15.3, 3.2, 16.5, 3.2)
      ..cubicTo(16.6, 4.5, 16.2, 5.7, 15.4, 6.6)
      ..cubicTo(14.5, 7.5, 13.3, 8.1, 12.2, 8.0)
      ..cubicTo(12.1, 6.8, 12.5, 5.8, 13.2, 4.9)
      ..close();
    canvas.drawPath(leaf, paint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AuthProviderIconPainter oldDelegate) =>
      oldDelegate.provider != provider;
}
