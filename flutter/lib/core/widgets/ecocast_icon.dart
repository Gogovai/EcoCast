import 'dart:math' as math;

import 'package:flutter/material.dart';

/// EcoCast's compact branded icon set.
///
/// These glyphs are drawn locally so high-frequency product actions keep one
/// visual language across Android, iOS, web and desktop.
enum EcoCastIconType {
  send,
  gift,
  mic,
  micOff,
  hand,
  handPending,
  close,
  reply,
  error,
  refresh,
  share,
  call,
  emoji,
  search,
  play,
  pause,
  heart,
  more,
  back,
  forward,
  check,
  download,
  upload,
  edit,
  delete,
  notification,
  settings,
  home,
  discover,
  live,
  library,
  profile,
}

class EcoCastIcon extends StatelessWidget {
  const EcoCastIcon(this.type, {super.key, this.size = 20, this.color});

  final EcoCastIconType type;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _EcoCastIconPainter(
        type,
        color ?? IconTheme.of(context).color ?? Colors.white,
      ),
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

  Paint get fill => Paint()
    ..color = color
    ..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.save();
    canvas.scale(s, s);
    final p = Path();

    switch (type) {
      case EcoCastIconType.send:
        p.moveTo(3, 11);
        p.lineTo(21, 3);
        p.lineTo(13, 21);
        p.lineTo(11, 13);
        p.close();
        canvas.drawPath(p, stroke);
        canvas.drawLine(const Offset(11, 13), const Offset(21, 3), stroke);
      case EcoCastIconType.gift:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 9, 16, 11),
            const Radius.circular(2),
          ),
          stroke,
        );
        canvas.drawLine(const Offset(12, 9), const Offset(12, 20), stroke);
        canvas.drawLine(const Offset(4, 13), const Offset(20, 13), stroke);
        canvas.drawArc(const Rect.fromLTWH(7, 4, 5, 5), 3.7, 2.0, false, stroke);
        canvas.drawArc(const Rect.fromLTWH(12, 4, 5, 5), 3.7, 2.0, false, stroke);
      case EcoCastIconType.mic:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8, 3, 8, 12),
            const Radius.circular(4),
          ),
          stroke,
        );
        canvas.drawArc(const Rect.fromLTWH(5, 7, 14, 11), 0, 3.14, false, stroke);
        canvas.drawLine(const Offset(12, 18), const Offset(12, 21), stroke);
        canvas.drawLine(const Offset(8, 21), const Offset(16, 21), stroke);
      case EcoCastIconType.micOff:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8, 3, 8, 12),
            const Radius.circular(4),
          ),
          stroke,
        );
        canvas.drawLine(const Offset(5, 5), const Offset(19, 19), stroke);
        canvas.drawLine(const Offset(8, 21), const Offset(16, 21), stroke);
      case EcoCastIconType.hand:
      case EcoCastIconType.handPending:
        p.moveTo(8, 20);
        p.lineTo(6, 13);
        p.lineTo(6, 9);
        p.cubicTo(6, 8, 7, 8, 7.5, 9);
        p.lineTo(9, 13);
        p.lineTo(9, 5);
        p.cubicTo(9, 4, 10, 4, 10.5, 5);
        p.lineTo(11, 12);
        p.lineTo(11, 4);
        p.cubicTo(11, 3, 12, 3, 12.5, 4);
        p.lineTo(13, 12);
        p.lineTo(14, 5);
        p.cubicTo(14.2, 4, 15.2, 4.2, 15.3, 5.2);
        p.lineTo(15.8, 12);
        p.lineTo(17, 8);
        p.cubicTo(17.4, 7, 18.4, 7.3, 18.3, 8.4);
        p.lineTo(17.5, 15);
        p.cubicTo(17, 19, 14, 21, 11, 21);
        p.close();
        canvas.drawPath(p, stroke);
      case EcoCastIconType.close:
        canvas.drawLine(const Offset(6, 6), const Offset(18, 18), stroke);
        canvas.drawLine(const Offset(18, 6), const Offset(6, 18), stroke);
      case EcoCastIconType.reply:
        p.moveTo(9, 6);
        p.lineTo(4, 12);
        p.lineTo(9, 18);
        p.moveTo(5, 12);
        p.cubicTo(12, 7, 17, 9, 20, 16);
        canvas.drawPath(p, stroke);
      case EcoCastIconType.error:
        canvas.drawCircle(const Offset(12, 12), 9, stroke);
        canvas.drawLine(const Offset(12, 7), const Offset(12, 13), stroke);
        canvas.drawCircle(const Offset(12, 17), 0.7, fill);
      case EcoCastIconType.refresh:
        canvas.drawArc(const Rect.fromLTWH(5, 5, 14, 14), -0.8, 4.8, false, stroke);
        p.moveTo(18, 5);
        p.lineTo(19, 10);
        p.lineTo(14, 9);
        canvas.drawPath(p, stroke);
      case EcoCastIconType.share:
        canvas.drawCircle(const Offset(18, 5), 2.2, fill);
        canvas.drawCircle(const Offset(6, 12), 2.2, fill);
        canvas.drawCircle(const Offset(18, 19), 2.2, fill);
        canvas.drawLine(const Offset(8, 11), const Offset(16, 6), stroke);
        canvas.drawLine(const Offset(8, 13), const Offset(16, 18), stroke);
      case EcoCastIconType.call:
        p.moveTo(7, 5);
        p.cubicTo(5, 6, 5, 8, 6, 11);
        p.cubicTo(8, 16, 11, 19, 16, 20);
        p.cubicTo(18, 20, 20, 19, 20, 17);
        p.lineTo(16, 14);
        p.lineTo(13, 16);
        p.cubicTo(11, 15, 9, 13, 8, 11);
        p.lineTo(10, 8);
        p.close();
        canvas.drawPath(p, stroke);
      case EcoCastIconType.emoji:
        canvas.drawCircle(const Offset(12, 12), 8.5, stroke);
        canvas.drawCircle(const Offset(9, 10), 1, fill);
        canvas.drawCircle(const Offset(15, 10), 1, fill);
        canvas.drawArc(const Rect.fromLTWH(8, 9, 8, 7), 0.3, 2.5, false, stroke);
      case EcoCastIconType.search:
        canvas.drawCircle(const Offset(10.5, 10.5), 6, stroke);
        canvas.drawLine(const Offset(15, 15), const Offset(20, 20), stroke);
      case EcoCastIconType.play:
        p.moveTo(8, 5);
        p.lineTo(19, 12);
        p.lineTo(8, 19);
        p.close();
        canvas.drawPath(p, fill);
      case EcoCastIconType.pause:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(7, 5, 4, 14),
            const Radius.circular(1),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(13, 5, 4, 14),
            const Radius.circular(1),
          ),
          fill,
        );
      case EcoCastIconType.heart:
        p.moveTo(12, 20);
        p.cubicTo(10, 18, 4, 14, 4, 9);
        p.cubicTo(4, 5, 9, 4, 12, 8);
        p.cubicTo(15, 4, 20, 5, 20, 9);
        p.cubicTo(20, 14, 14, 18, 12, 20);
        canvas.drawPath(p, stroke);
      case EcoCastIconType.more:
        canvas.drawCircle(const Offset(6, 12), 1.6, fill);
        canvas.drawCircle(const Offset(12, 12), 1.6, fill);
        canvas.drawCircle(const Offset(18, 12), 1.6, fill);
      case EcoCastIconType.back:
        canvas.drawLine(const Offset(15, 5), const Offset(8, 12), stroke);
        canvas.drawLine(const Offset(8, 12), const Offset(15, 19), stroke);
      case EcoCastIconType.forward:
        canvas.drawLine(const Offset(9, 5), const Offset(16, 12), stroke);
        canvas.drawLine(const Offset(16, 12), const Offset(9, 19), stroke);
      case EcoCastIconType.check:
        canvas.drawLine(const Offset(5, 12), const Offset(10, 17), stroke);
        canvas.drawLine(const Offset(10, 17), const Offset(19, 7), stroke);
      case EcoCastIconType.download:
        canvas.drawLine(const Offset(12, 4), const Offset(12, 15), stroke);
        canvas.drawLine(const Offset(7, 11), const Offset(12, 16), stroke);
        canvas.drawLine(const Offset(17, 11), const Offset(12, 16), stroke);
        canvas.drawLine(const Offset(5, 20), const Offset(19, 20), stroke);
      case EcoCastIconType.upload:
        canvas.drawLine(const Offset(12, 20), const Offset(12, 9), stroke);
        canvas.drawLine(const Offset(7, 13), const Offset(12, 8), stroke);
        canvas.drawLine(const Offset(17, 13), const Offset(12, 8), stroke);
        canvas.drawLine(const Offset(5, 4), const Offset(19, 4), stroke);
      case EcoCastIconType.edit:
        p.moveTo(5, 19);
        p.lineTo(6.5, 14);
        p.lineTo(16, 4.5);
        p.lineTo(19.5, 8);
        p.lineTo(10, 17.5);
        p.close();
        canvas.drawPath(p, stroke);
        canvas.drawLine(const Offset(5, 19), const Offset(10, 17.5), stroke);
      case EcoCastIconType.delete:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(6, 7, 12, 14),
            const Radius.circular(2),
          ),
          stroke,
        );
        canvas.drawLine(const Offset(5, 7), const Offset(19, 7), stroke);
        canvas.drawLine(const Offset(9, 4), const Offset(15, 4), stroke);
      case EcoCastIconType.notification:
        p.moveTo(6, 17);
        p.lineTo(7.5, 15);
        p.lineTo(7.5, 10);
        p.cubicTo(7.5, 6, 10, 4, 12, 4);
        p.cubicTo(14, 4, 16.5, 6, 16.5, 10);
        p.lineTo(16.5, 15);
        p.lineTo(18, 17);
        p.close();
        canvas.drawPath(p, stroke);
        canvas.drawCircle(const Offset(12, 20), 1.2, fill);
      case EcoCastIconType.settings:
        canvas.drawCircle(const Offset(12, 12), 3.5, stroke);
        for (final angle in <double>[0, 1.57, 3.14, 4.71]) {
          final start = Offset(
            12 + 6.5 * math.cos(angle),
            12 + 6.5 * math.sin(angle),
          );
          final end = Offset(
            12 + 8.5 * math.cos(angle),
            12 + 8.5 * math.sin(angle),
          );
          canvas.drawLine(start, end, stroke);
        }
      case EcoCastIconType.home:
        p.moveTo(4, 11);
        p.lineTo(12, 4);
        p.lineTo(20, 11);
        p.lineTo(20, 20);
        p.lineTo(4, 20);
        p.close();
        canvas.drawPath(p, stroke);
      case EcoCastIconType.discover:
        canvas.drawCircle(const Offset(12, 12), 8, stroke);
        p.moveTo(15.5, 8.5);
        p.lineTo(13.5, 13.5);
        p.lineTo(8.5, 15.5);
        p.lineTo(10.5, 10.5);
        p.close();
        canvas.drawPath(p, stroke);
      case EcoCastIconType.live:
        canvas.drawCircle(const Offset(12, 12), 8, stroke);
        canvas.drawCircle(const Offset(12, 12), 3, fill);
      case EcoCastIconType.library:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5, 5, 4, 14),
            const Radius.circular(1),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(10, 5, 4, 14),
            const Radius.circular(1),
          ),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(15, 5, 4, 14),
            const Radius.circular(1),
          ),
          stroke,
        );
      case EcoCastIconType.profile:
        canvas.drawCircle(const Offset(12, 8), 3.5, stroke);
        canvas.drawArc(const Rect.fromLTWH(5, 12, 14, 10), 3.14, 3.14, false, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EcoCastIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
