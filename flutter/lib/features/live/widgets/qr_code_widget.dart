import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';

// ═══════════════════════════════════════════════════════════════════
// QR Code widget — custom painter that draws a QR-like pattern.
//
// No external package needed. Generates a deterministic pattern from
// the data string using a hash, with the three finder patterns in the
// corners and a data area in between.
// ═══════════════════════════════════════════════════════════════════

class QrCodeWidget extends StatelessWidget {
  const QrCodeWidget({
    super.key,
    required this.data,
    this.size = 200,
    this.foregroundColor,
    this.backgroundColor = Colors.white,
    this.padding = 16,
  });

  final String data;
  final double size;
  final Color? foregroundColor;
  final Color backgroundColor;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + padding * 2,
      height: size + padding * 2,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.l),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.all(padding),
      child: CustomPaint(
        painter: _QrPainter(
          data: data,
          foregroundColor: foregroundColor ?? AppColors.darkTextPrimary,
        ),
        size: Size(size, size),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter({required this.data, required this.foregroundColor});

  final String data;
  final Color foregroundColor;

  static const int _moduleCount = 25;
  static const int _finderSize = 7;

  @override
  void paint(Canvas canvas, Size size) {
    final moduleSize = size.width / _moduleCount;
    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill;

    // Generate the QR pattern from the data hash.
    final modules = _generateModules();

    // Draw each module.
    for (var y = 0; y < _moduleCount; y++) {
      for (var x = 0; x < _moduleCount; x++) {
        if (modules[y][x]) {
          final rect = RRect.fromRectAndRadius(
            Rect.fromLTWH(
              x * moduleSize,
              y * moduleSize,
              moduleSize,
              moduleSize,
            ),
            Radius.circular(moduleSize * 0.15),
          );
          canvas.drawRRect(rect, paint);
        }
      }
    }
  }

  /// Generate a deterministic QR-like module grid from the data string.
  List<List<bool>> _generateModules() {
    final modules = List.generate(
      _moduleCount,
      (_) => List.filled(_moduleCount, false),
    );

    // Draw finder patterns (the three large squares in corners).
    _drawFinderPattern(modules, 0, 0);
    _drawFinderPattern(modules, _moduleCount - _finderSize, 0);
    _drawFinderPattern(modules, 0, _moduleCount - _finderSize);

    // Draw timing patterns (alternating dots between finders).
    for (var i = _finderSize; i < _moduleCount - _finderSize; i++) {
      modules[_finderSize][i] = i.isEven;
      modules[i][_finderSize] = i.isEven;
    }

    // Fill data area with a deterministic pattern from the data hash.
    final hash = data.hashCode;
    final rng = math.Random(hash);
    for (var y = 0; y < _moduleCount; y++) {
      for (var x = 0; x < _moduleCount; x++) {
        if (_isInFinderPattern(x, y)) continue;
        if (x == _finderSize || y == _finderSize) continue; // timing
        modules[y][x] = rng.nextBool();
      }
    }

    return modules;
  }

  /// Draw a finder pattern (7×7 square with nested squares).
  void _drawFinderPattern(List<List<bool>> modules, int startX, int startY) {
    // Outer border (7×7).
    for (var y = 0; y < _finderSize; y++) {
      for (var x = 0; x < _finderSize; x++) {
        final isOuter = x == 0 ||
            x == _finderSize - 1 ||
            y == 0 ||
            y == _finderSize - 1;
        final isInner = x >= 2 && x <= 4 && y >= 2 && y <= 4;
        modules[startY + y][startX + x] = isOuter || isInner;
      }
    }
  }

  /// Check if (x, y) is inside any finder pattern.
  bool _isInFinderPattern(int x, int y) {
    if (x < _finderSize && y < _finderSize) return true;
    if (x >= _moduleCount - _finderSize && y < _finderSize) return true;
    if (x < _finderSize && y >= _moduleCount - _finderSize) return true;
    return false;
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
