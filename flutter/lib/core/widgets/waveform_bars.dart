import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import '../theme/app_colors.dart';

/// Mirrors the React `WaveformBars` (`src/App.tsx`): equalizer bars that
/// animate up and down with per-bar delays.
///
/// - `count`: number of bars (React default 22, mini player uses 8)
/// - `minimal`: compact bars with a softer envelope
/// - `playing`: when false the bars freeze (`animation-play-state: paused`)
///
/// Performance: bars are painted onto a single [CustomPaint] layer (which
/// repaints via the animation ticker) inside a [RepaintBoundary], so
/// animating the waveform never rebuilds widget-tree nodes and never
/// repaints pixels outside the bars' own layer.
class WaveformBars extends StatefulWidget {
  const WaveformBars({
    super.key,
    this.count = 22,
    this.color = AppColors.eco,
    this.height = 44,
    this.playing = true,
    this.minimal = false,
  });

  final int count;
  final Color color;
  final double height;
  final bool playing;
  final bool minimal;

  @override
  State<WaveformBars> createState() => _WaveformBarsState();
}

class _WaveformBarsState extends State<WaveformBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: AppAnimations.waveBar);
    if (widget.playing) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant WaveformBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing != oldWidget.playing) {
      if (widget.playing) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final barWidth = widget.minimal ? 2.0 : 3.0;
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: SizedBox(
          width: widget.count * barWidth * 2,
          height: widget.height,
          child: CustomPaint(
            painter: _WaveformPainter(
              animation: _controller,
              color: widget.color,
              count: widget.count,
              height: widget.height,
              minimal: widget.minimal,
            ),
          ),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.animation,
    required this.color,
    required this.count,
    required this.height,
    required this.minimal,
  })  : _hs = List.generate(count, (i) {
          final t = i / count;
          return minimal
              ? 0.5 + 0.5 * math.sin(t * math.pi)
              : 0.25 + 0.75 * (math.sin(t * math.pi * 1.7 + 0.3)).abs();
        }),
        _delay = List.generate(count, (i) => (i * 0.09) % 1.1),
        super(repaint: animation);

  final Animation<double> animation;
  final Color color;
  final int count;
  final double height;
  final bool minimal;

  /// Per-bar static envelope heights (React `hs`), computed once.
  final List<double> _hs;

  /// Per-bar animation delays (React `delay`), computed once.
  final List<double> _delay;

  @override
  void paint(Canvas canvas, Size size) {
    final barWidth = minimal ? 2.0 : 3.0;
    final paint = Paint();
    final progress = animation.value;

    for (var i = 0; i < count; i++) {
      final hs = _hs[i];
      final delay = _delay[i];
      final phase = (progress - delay / 1.1) % 1.0;
      final wave = (math.sin(phase * 2 * math.pi) + 1) / 2;
      final scaleY = 0.15 + 0.85 * wave;
      final barHeight = (height * hs * scaleY).clamp(2.0, height);
      final opacity = minimal ? 0.6 + hs * 0.4 : 0.7 + hs * 0.3;

      paint.color = color.withValues(alpha: opacity);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            i * barWidth * 2 + barWidth / 2,
            height - barHeight,
            barWidth,
            barHeight,
          ),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.count != count ||
      oldDelegate.height != height ||
      oldDelegate.minimal != minimal;
}
