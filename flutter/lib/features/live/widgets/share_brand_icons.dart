import 'package:flutter/material.dart';

/// Real brand icons for social media sharing platforms.
/// Each widget renders the actual brand logo using CustomPainter.

/// WhatsApp brand icon — phone inside speech bubble.
class WhatsAppIcon extends StatelessWidget {
  const WhatsAppIcon({super.key, this.size = 18, this.color = const Color(0xFF25D366)});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _WhatsAppPainter(color: color),
    );
  }
}

class _WhatsAppPainter extends CustomPainter {
  const _WhatsAppPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width / 2;

    // Outer circle (speech bubble body).
    canvas.drawCircle(Offset(cx, cy), r, paint);

    // White phone handset inside.
    final phonePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.12
      ..strokeCap = StrokeCap.round;

    // Handset: a curved line representing a phone receiver.
    final phoneRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: size.width * 0.42,
      height: size.height * 0.50,
    );
    canvas.drawArc(phoneRect, -0.3, 0.6, false, phonePaint);
    canvas.drawArc(phoneRect, 2.84, 0.6, false, phonePaint);

    // Small tail (speech bubble pointer).
    final tailPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final tailPath = Path()
      ..moveTo(cx - r * 0.35, cy + r * 0.72)
      ..lineTo(cx - r * 0.55, cy + r * 1.1)
      ..lineTo(cx - r * 0.10, cy + r * 0.78)
      ..close();
    canvas.drawPath(tailPath, tailPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Facebook brand icon — lowercase "f" logo.
class FacebookIcon extends StatelessWidget {
  const FacebookIcon({super.key, this.size = 18, this.color = const Color(0xFF1877F2)});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _FacebookPainter(color: color),
    );
  }
}

class _FacebookPainter extends CustomPainter {
  const _FacebookPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Background circle.
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width / 2, paint);

    // White "f" letter.
    final fPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.13
      ..strokeCap = StrokeCap.round;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final s = size.width;

    // Vertical stem of "f".
    canvas.drawLine(
      Offset(cx + s * 0.04, cy - s * 0.28),
      Offset(cx + s * 0.04, cy + s * 0.22),
      fPaint,
    );
    // Horizontal crossbar.
    canvas.drawLine(
      Offset(cx - s * 0.10, cy - s * 0.06),
      Offset(cx + s * 0.18, cy - s * 0.06),
      fPaint,
    );
    // Top curve of "f".
    final topArc = Path()
      ..moveTo(cx + s * 0.04, cy - s * 0.28)
      ..quadraticBezierTo(cx + s * 0.04, cy - s * 0.32, cx - s * 0.04, cy - s * 0.32)
      ..quadraticBezierTo(cx - s * 0.16, cy - s * 0.32, cx - s * 0.16, cy - s * 0.18);
    canvas.drawPath(topArc, fPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// X (Twitter) brand icon — bold "X" letter.
class XIcon extends StatelessWidget {
  const XIcon({super.key, this.size = 18, this.color = const Color(0xFF000000)});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _XPainter(color: color),
    );
  }
}

class _XPainter extends CustomPainter {
  const _XPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Background circle.
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width / 2, paint);

    // White "X" strokes.
    final xPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.14
      ..strokeCap = StrokeCap.round;

    final s = size.width;
    final pad = s * 0.26;

    // Left stroke of X (top-left to bottom-right).
    canvas.drawLine(Offset(pad, pad), Offset(s - pad, s - pad), xPaint);
    // Right stroke of X (top-right to bottom-left).
    canvas.drawLine(Offset(s - pad, pad), Offset(pad, s - pad), xPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Telegram brand icon — paper plane.
class TelegramIcon extends StatelessWidget {
  const TelegramIcon({super.key, this.size = 18, this.color = const Color(0xFF0088CC)});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _TelegramPainter(color: color),
    );
  }
}

class _TelegramPainter extends CustomPainter {
  const _TelegramPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Background circle.
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width / 2, paint);

    // White paper plane.
    final planePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final s = size.width;
    final path = Path()
      ..moveTo(s * 0.22, s * 0.42)
      ..lineTo(s * 0.78, s * 0.28)
      ..lineTo(s * 0.58, s * 0.72)
      ..lineTo(s * 0.50, s * 0.54)
      ..lineTo(s * 0.22, s * 0.42)
      ..close();

    canvas.drawPath(path, planePaint);

    // Inner fold line.
    final foldPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.04;

    canvas.drawLine(Offset(s * 0.50, s * 0.54), Offset(s * 0.62, s * 0.38), foldPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Instagram brand icon — camera with rounded corners and circle.
class InstagramIcon extends StatelessWidget {
  const InstagramIcon({super.key, this.size = 18, this.color = const Color(0xFFE4405F)});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _InstagramPainter(color: color),
    );
  }
}

class _InstagramPainter extends CustomPainter {
  const _InstagramPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Background circle.
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width / 2, paint);

    // White camera outline (rounded square).
    final camPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.09
      ..strokeCap = StrokeCap.round;

    final s = size.width;
    final camRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(s / 2, s / 2),
        width: s * 0.46,
        height: s * 0.40,
      ),
      Radius.circular(s * 0.08),
    );
    canvas.drawRRect(camRect, camPaint);

    // Lens circle in center.
    canvas.drawCircle(
      Offset(s / 2, s / 2),
      s * 0.12,
      camPaint,
    );

    // Flash dot in top-right.
    canvas.drawCircle(
      Offset(s * 0.66, s * 0.34),
      s * 0.035,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
