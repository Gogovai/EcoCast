import 'package:flutter/material.dart';

/// EcoCast's compact live-control icon set.
///
/// These glyphs are drawn locally rather than relying on a third-party icon
/// pack, so the live-room controls keep one visual identity on Android, iOS,
/// web, Windows, macOS and Linux.
enum EcoCastIconType { send, gift, mic, micOff, hand, handPending, close, reply, error, refresh, share, call, emoji }

class EcoCastIcon extends StatelessWidget {
  const EcoCastIcon(this.type, {super.key, this.size = 20, this.color});

  final EcoCastIconType type;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _EcoCastIconPainter(type, color ?? IconTheme.of(context).color ?? Colors.white),
    );
  }
}

class _EcoCastIconPainter extends CustomPainter {
  const _EcoCastIconPainter(this.type, this.color);
  final EcoCastIconType type;
  final Color color;

  Paint get stroke => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint get fill => Paint()..color = color..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.save();
    canvas.scale(s, s);
    final p = Path();
    switch (type) {
      case EcoCastIconType.send:
        p.moveTo(3, 11); p.lineTo(21, 3); p.lineTo(13, 21); p.lineTo(11, 13); p.close();
        canvas.drawPath(p, stroke);
        canvas.drawLine(const Offset(11, 13), const Offset(21, 3), stroke);
      case EcoCastIconType.gift:
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(4, 9, 16, 11), const Radius.circular(2)), stroke);
        canvas.drawLine(const Offset(12, 9), const Offset(12, 20), stroke);
        canvas.drawLine(const Offset(4, 13), const Offset(20, 13), stroke);
        canvas.drawArc(const Rect.fromLTWH(7, 4, 5, 5), 3.7, 2.0, false, stroke);
        canvas.drawArc(const Rect.fromLTWH(12, 4, 5, 5), 3.7, 2.0, false, stroke);
      case EcoCastIconType.mic:
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(8, 3, 8, 12), const Radius.circular(4)), stroke);
        canvas.drawArc(const Rect.fromLTWH(5, 7, 14, 11), 0, 3.14, false, stroke);
        canvas.drawLine(const Offset(12, 18), const Offset(12, 21), stroke);
        canvas.drawLine(const Offset(8, 21), const Offset(16, 21), stroke);
      case EcoCastIconType.micOff:
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(8, 3, 8, 12), const Radius.circular(4)), stroke);
        canvas.drawLine(const Offset(5, 5), const Offset(19, 19), stroke);
        canvas.drawLine(const Offset(8, 21), const Offset(16, 21), stroke);
      case EcoCastIconType.hand:
      case EcoCastIconType.handPending:
        p.moveTo(8, 20); p.lineTo(6, 13); p.lineTo(6, 9); p.cubicTo(6, 8, 7, 8, 7.5, 9); p.lineTo(9, 13); p.lineTo(9, 5); p.cubicTo(9, 4, 10, 4, 10.5, 5); p.lineTo(11, 12); p.lineTo(11, 4); p.cubicTo(11, 3, 12, 3, 12.5, 4); p.lineTo(13, 12); p.lineTo(14, 5); p.cubicTo(14.2, 4, 15.2, 4.2, 15.3, 5.2); p.lineTo(15.8, 12); p.lineTo(17, 8); p.cubicTo(17.4, 7, 18.4, 7.3, 18.3, 8.4); p.lineTo(17.5, 15); p.cubicTo(17, 19, 14, 21, 11, 21); p.close();
        canvas.drawPath(p, stroke);
      case EcoCastIconType.close:
        canvas.drawLine(const Offset(6, 6), const Offset(18, 18), stroke);
        canvas.drawLine(const Offset(18, 6), const Offset(6, 18), stroke);
      case EcoCastIconType.reply:
        p.moveTo(9, 6); p.lineTo(4, 12); p.lineTo(9, 18); p.moveTo(5, 12); p.cubicTo(12, 7, 17, 9, 20, 16); canvas.drawPath(p, stroke);
      case EcoCastIconType.error:
        canvas.drawCircle(const Offset(12, 12), 9, stroke);
        canvas.drawLine(const Offset(12, 7), const Offset(12, 13), stroke);
        canvas.drawCircle(const Offset(12, 17), 0.7, fill);
      case EcoCastIconType.refresh:
        canvas.drawArc(const Rect.fromLTWH(5, 5, 14, 14), -0.8, 4.8, false, stroke);
        p.moveTo(18, 5); p.lineTo(19, 10); p.lineTo(14, 9); canvas.drawPath(p, stroke);
      case EcoCastIconType.share:
        canvas.drawCircle(const Offset(18, 5), 2.2, fill);
        canvas.drawCircle(const Offset(6, 12), 2.2, fill);
        canvas.drawCircle(const Offset(18, 19), 2.2, fill);
        canvas.drawLine(const Offset(8, 11), const Offset(16, 6), stroke);
        canvas.drawLine(const Offset(8, 13), const Offset(16, 18), stroke);
      case EcoCastIconType.call:
        p.moveTo(7, 5); p.cubicTo(5, 6, 5, 8, 6, 11); p.cubicTo(8, 16, 11, 19, 16, 20); p.cubicTo(18, 20, 20, 19, 20, 17); p.lineTo(16, 14); p.lineTo(13, 16); p.cubicTo(11, 15, 9, 13, 8, 11); p.lineTo(10, 8); p.close(); canvas.drawPath(p, stroke);
      case EcoCastIconType.emoji:
        canvas.drawCircle(const Offset(12, 12), 8.5, stroke);
        canvas.drawCircle(const Offset(9, 10), 1, fill);
        canvas.drawCircle(const Offset(15, 10), 1, fill);
        canvas.drawArc(const Rect.fromLTWH(8, 9, 8, 7), 0.3, 2.5, false, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EcoCastIconPainter oldDelegate) => oldDelegate.type != type || oldDelegate.color != color;
}
