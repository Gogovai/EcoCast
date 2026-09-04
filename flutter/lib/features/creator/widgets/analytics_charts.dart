library;

/// Custom chart painters for Creator Analytics.
///
/// All charts are built with CustomPainter — no external charting packages.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../analytics_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Chart draw-in animation constants
// ═══════════════════════════════════════════════════════════════════

/// Duration of the draw-in animation when a chart first appears.
const _chartAnimDuration = Duration(milliseconds: 900);

/// Wraps a chart in a draw-in animation (0 → 1) that replays when [data] or
/// [animSeed] changes (e.g. switching analytics ranges). Respects the
/// user's reduced-motion preference.
class _AnimatedChart extends StatelessWidget {
  const _AnimatedChart({
    required this.data,
    required this.builder,
    this.animSeed,
  });

  final List<Object> data;
  final Widget Function(double progress) builder;
  final Object? animSeed;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.of(context).disableAnimations;
    return KeyedSubtree(
      key: ValueKey([data, animSeed]),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reducedMotion ? 1 : 0, end: 1),
        duration: _chartAnimDuration,
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => builder(value),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Line Chart
// ═══════════════════════════════════════════════════════════════════

class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.data,
    this.color = AppColors.eco,
    this.height = 180,
    this.showLabels = true,
    this.showDots = true,
    this.fill = false,
    this.animSeed,
  });

  final List<AnalyticsDataPoint> data;
  final Color color;
  final double height;
  final bool showLabels;
  final bool showDots;
  final bool fill;
  final Object? animSeed;

  @override
  Widget build(BuildContext context) {
    final labelColor = AppColors.textSecondary;
    return _AnimatedChart(
      data: data,
      animSeed: animSeed,
      builder: (progress) => SizedBox(
        height: height,
        child: CustomPaint(
          size: Size.infinite,
          painter: _LineChartPainter(
            data: data,
            color: color,
            labelColor: labelColor,
            showLabels: showLabels,
            showDots: showDots,
            fill: fill,
            progress: progress,
          ),
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.data,
    required this.color,
    required this.labelColor,
    required this.showLabels,
    required this.showDots,
    required this.fill,
    required this.progress,
  });

  final List<AnalyticsDataPoint> data;
  final Color color;
  final Color labelColor;
  final bool showLabels;
  final bool showDots;
  final bool fill;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2 || progress <= 0) return;

    final maxVal = data.map((d) => d.value).reduce(math.max);
    final minVal = 0.0;
    final range = maxVal - minVal;
    if (range == 0) return;

    // Left-to-right wipe reveal.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));

    final padding = EdgeInsets.only(
      left: 4,
      right: 4,
      top: showLabels ? 20 : 8,
      bottom: showLabels ? 30 : 8,
    );
    final chartW = size.width - padding.left - padding.right;
    final chartH = size.height - padding.top - padding.bottom;

    final path = Path();
    final points = <Offset>[];

    for (var i = 0; i < data.length; i++) {
      final x = padding.left + (i / (data.length - 1)) * chartW;
      final y = padding.top + chartH - ((data[i].value - minVal) / range) * chartH;
      points.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        // Smooth curve
        final prev = points[i - 1];
        final cp1 = Offset(prev.dx + (x - prev.dx) * 0.4, prev.dy);
        final cp2 = Offset(x - (x - prev.dx) * 0.4, y);
        path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, x, y);
      }
    }

    // Fill
    if (fill) {
      final fillPath = Path.from(path);
      fillPath.lineTo(points.last.dx, padding.top + chartH);
      fillPath.lineTo(points.first.dx, padding.top + chartH);
      fillPath.close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.3), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
      canvas.drawPath(fillPath, fillPaint);
    }

    // Line
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // Dots
    if (showDots) {
      final dotPaint = Paint()..color = color;
      final dotBgPaint = Paint()..color = Colors.white;
      for (final p in points) {
        canvas.drawCircle(p, 4, dotBgPaint);
        canvas.drawCircle(p, 3, dotPaint);
      }
    }

    // Labels
    if (showLabels) {
      final labelPainter = TextPainter(textDirection: TextDirection.ltr);
      final skip = data.length > 12 ? 3 : data.length > 7 ? 2 : 1;
      for (var i = 0; i < data.length; i += skip) {
        final x = padding.left + (i / (data.length - 1)) * chartW;
        labelPainter.text = TextSpan(
          text: data[i].label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.micro,
            color: labelColor,
          ),
        );
        labelPainter.layout();
        labelPainter.paint(
          canvas,
          Offset(x - labelPainter.width / 2, padding.top + chartH + 8),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter old) =>
      data != old.data ||
      color != old.color ||
      labelColor != old.labelColor ||
      showLabels != old.showLabels ||
      showDots != old.showDots ||
      fill != old.fill ||
      progress != old.progress;
}

// ═══════════════════════════════════════════════════════════════════
// Bar Chart
// ═══════════════════════════════════════════════════════════════════

class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.data,
    this.color = AppColors.eco,
    this.height = 180,
    this.showLabels = true,
    this.gradient,
    this.animSeed,
  });

  final List<AnalyticsDataPoint> data;
  final Color color;
  final double height;
  final bool showLabels;
  final Gradient? gradient;
  final Object? animSeed;

  @override
  Widget build(BuildContext context) {
    final labelColor = AppColors.textSecondary;
    return _AnimatedChart(
      data: data,
      animSeed: animSeed,
      builder: (progress) => SizedBox(
        height: height,
        child: CustomPaint(
          size: Size.infinite,
          painter: _BarChartPainter(
            data: data,
            color: color,
            labelColor: labelColor,
            showLabels: showLabels,
            gradient: gradient,
            progress: progress,
          ),
        ),
      ),
    );
  }
}

class _BarChartPainter extends CustomPainter {
  _BarChartPainter({
    required this.data,
    required this.color,
    required this.labelColor,
    required this.showLabels,
    this.gradient,
    required this.progress,
  });

  final List<AnalyticsDataPoint> data;
  final Color color;
  final Color labelColor;
  final bool showLabels;
  final Gradient? gradient;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty || progress <= 0) return;

    final maxVal = data.map((d) => d.value).reduce(math.max);
    if (maxVal == 0) return;

    final padding = EdgeInsets.only(
      left: 4,
      right: 4,
      top: showLabels ? 12 : 8,
      bottom: showLabels ? 30 : 8,
    );
    final chartW = size.width - padding.left - padding.right;
    final chartH = size.height - padding.top - padding.bottom;

    final barWidth = (chartW / data.length) * 0.6;
    final gap = (chartW / data.length) * 0.4;

    // Value labels fade in as their bars near full height.
    final labelAlpha = (progress * 2 - 0.6).clamp(0.0, 1.0).toDouble();

    for (var i = 0; i < data.length; i++) {
      // Bars grow up from the baseline as progress → 1.
      final fullBarH = (data[i].value / maxVal) * chartH;
      final barH = fullBarH * progress;
      final x = padding.left + i * (barWidth + gap) + gap / 2;
      final y = padding.top + chartH - barH;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barWidth, barH),
        const Radius.circular(AppRadius.tiny),
      );

      final paint = Paint();
      if (gradient != null) {
        paint.shader = gradient!.createShader(Rect.fromLTWH(x, y, barWidth, barH));
      } else {
        paint.color = color.withValues(alpha: 0.8);
      }
      canvas.drawRRect(rect, paint);
      final valPainter = TextPainter(textDirection: TextDirection.ltr);
      valPainter.text = TextSpan(
        text: _formatValue(data[i].value),
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro - 1,
          fontWeight: FontWeight.w700,
          color: color.withValues(alpha: labelAlpha),
        ),
      );
      valPainter.layout();
      valPainter.paint(canvas, Offset(x + barWidth / 2 - valPainter.width / 2, y - 14));

      // Bottom label — fades in with the chart.
      if (showLabels) {
        final labelPainter = TextPainter(textDirection: TextDirection.ltr);
        labelPainter.text = TextSpan(
          text: data[i].label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.micro,
            color: labelColor.withValues(alpha: labelAlpha),
          ),
        );
        labelPainter.layout();
        labelPainter.paint(
          canvas,
          Offset(x + barWidth / 2 - labelPainter.width / 2, padding.top + chartH + 8),
        );
      }
    }
  }

  String _formatValue(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}K';
    return v.toInt().toString();
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter old) =>
      data != old.data ||
      color != old.color ||
      labelColor != old.labelColor ||
      showLabels != old.showLabels ||
      gradient != old.gradient ||
      progress != old.progress;
}

// ═══════════════════════════════════════════════════════════════════
// Donut Chart
// ═══════════════════════════════════════════════════════════════════

class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.segments,
    this.size = 160,
    this.strokeWidth = 24,
    this.centerLabel,
    this.centerValue,
    this.animSeed,
  });

  final List<AnalyticsSegment> segments;
  final double size;
  final double strokeWidth;
  final String? centerLabel;
  final String? centerValue;
  final Object? animSeed;

  @override
  Widget build(BuildContext context) {
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;
    return _AnimatedChart(
      data: segments,
      animSeed: animSeed,
      builder: (progress) {
        return Opacity(
          opacity: progress,
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _DonutChartPainter(
                segments: segments,
                strokeWidth: strokeWidth,
                progress: progress,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (centerValue != null)
                      Text(
                        centerValue!,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.titleM,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                    if (centerLabel != null)
                      Text(
                        centerLabel!,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          color: textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  _DonutChartPainter({
    required this.segments,
    required this.strokeWidth,
    required this.progress,
  });

  final List<AnalyticsSegment> segments;
  final double strokeWidth;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final total = segments.fold<double>(0, (sum, s) => sum + s.value);
    if (total == 0 || progress <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Arcs sweep around the ring as progress → 1.
    var startAngle = -math.pi / 2;
    for (final seg in segments) {
      final fullSweep = (seg.value / total) * 2 * math.pi;
      final sweep = fullSweep * progress;
      paint.color = seg.color;
      if (sweep > 0.02) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          startAngle,
          sweep - 0.04, // small gap
          false,
          paint,
        );
      }
      startAngle += fullSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter old) =>
      segments != old.segments ||
      strokeWidth != old.strokeWidth ||
      progress != old.progress;
}

// ═══════════════════════════════════════════════════════════════════
// Horizontal Bar Chart
// ═══════════════════════════════════════════════════════════════════

class HorizontalBarChart extends StatelessWidget {
  const HorizontalBarChart({
    super.key,
    required this.segments,
    this.height,
    this.barHeight = 28,
    this.animSeed,
  });

  final List<AnalyticsSegment> segments;
  final double? height;
  final double barHeight;
  final Object? animSeed;

  @override
  Widget build(BuildContext context) {
    final labelColor = AppColors.textPrimary;
    return _AnimatedChart(
      data: segments,
      animSeed: animSeed,
      builder: (progress) => SizedBox(
        height: height ?? (segments.length * (barHeight + 10)),
        child: CustomPaint(
          size: Size.infinite,
          painter: _HorizontalBarChartPainter(
            segments: segments,
            barHeight: barHeight,
            labelColor: labelColor,
            progress: progress,
          ),
        ),
      ),
    );
  }
}

class _HorizontalBarChartPainter extends CustomPainter {
  _HorizontalBarChartPainter({
    required this.segments,
    required this.barHeight,
    required this.labelColor,
    required this.progress,
  });

  final List<AnalyticsSegment> segments;
  final double barHeight;
  final Color labelColor;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (segments.isEmpty || progress <= 0) return;

    final maxVal = segments.map((s) => s.value).reduce(math.max);
    if (maxVal == 0) return;

    final labelWidth = size.width * 0.35;
    final barAreaWidth = size.width - labelWidth - 10;

    for (var i = 0; i < segments.length; i++) {
      final y = i * (barHeight + 10);
      final seg = segments[i];
      final barW = (seg.value / maxVal) * barAreaWidth;

      // Label — fades in with the chart
      final labelPainter = TextPainter(textDirection: TextDirection.ltr, maxLines: 1);
      labelPainter.text = TextSpan(
        text: seg.label,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.meta,
          fontWeight: FontWeight.w600,
          color: labelColor.withValues(alpha: progress),
        ),
      );
      labelPainter.layout(maxWidth: labelWidth - 8);
      labelPainter.paint(canvas, Offset(0, y + barHeight / 2 - labelPainter.height / 2));

      // Bar background
      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(labelWidth, y + 4, barAreaWidth, barHeight - 8),
        const Radius.circular(AppRadius.tiny),
      );
      canvas.drawRRect(bgRect, Paint()..color = Colors.white.withValues(alpha: 0.06));

      // Bar fill — grows right from the label as progress → 1
      final fillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(labelWidth, y + 4, barW * progress, barHeight - 8),
        const Radius.circular(AppRadius.tiny),
      );
      final fillPaint = Paint()..color = seg.color.withValues(alpha: 0.85);
      canvas.drawRRect(fillRect, fillPaint);

      // Value label — fades in with the bar
      final valAlpha = (progress * 2 - 0.4).clamp(0.0, 1.0).toDouble();
      final valPainter = TextPainter(textDirection: TextDirection.ltr);
      valPainter.text = TextSpan(
        text: _formatValue(seg.value),
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w700,
          color: seg.color.withValues(alpha: valAlpha),
        ),
      );
      valPainter.layout();
      valPainter.paint(
        canvas,
        Offset(labelWidth + barW * progress + 6, y + barHeight / 2 - valPainter.height / 2),
      );
    }
  }

  String _formatValue(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}K';
    return v.toInt().toString();
  }

  @override
  bool shouldRepaint(covariant _HorizontalBarChartPainter old) =>
      segments != old.segments ||
      labelColor != old.labelColor ||
      barHeight != old.barHeight ||
      progress != old.progress;
}

// ═══════════════════════════════════════════════════════════════════
// Shared chart card wrapper
// ═══════════════════════════════════════════════════════════════════

class ChartCard extends StatelessWidget {
  const ChartCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(AppSpacing.l),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.l),
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          child,
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Ranked list
// ═══════════════════════════════════════════════════════════════════

class RankedList extends StatelessWidget {
  const RankedList({super.key, required this.items, this.limit = 5});

  final List<RankedItem> items;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;
    final display = items.take(limit).toList();

    return Column(
      children: List.generate(display.length, (i) {
        final item = display[i];
        final rankColor = item.color ?? textSecondary;

        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s),
          child: Row(
            children: [
              // Rank badge
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: item.color != null
                      ? item.color!.withValues(alpha: 0.15)
                      : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04)),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: item.icon != null
                      ? Icon(item.icon!, size: 14, color: rankColor)
                      : Text(
                          '${item.rank}',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            fontWeight: FontWeight.w800,
                            color: rankColor,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      item.subtitle,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        color: textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              // Value
              Text(
                item.value,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: item.color ?? AppColors.eco,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
