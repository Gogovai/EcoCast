import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_gradients.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../repositories/gift_repository.dart';
import '../gift_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Gift animation overlay — full-screen celebration when a gift is sent.
//
// Displays the gift icon scaling up with particles radiating outward,
// the gift name + sender, and any combo multiplier. Auto-dismisses
// after the animation completes or on tap.
// ═══════════════════════════════════════════════════════════════════

/// Shows the gift animation overlay for the given [event].
/// Returns a Future that completes when the overlay is dismissed.
Future<void> showGiftAnimation(
  BuildContext context, {
  required GiftEvent event,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Gift animation',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, animation, secondaryAnimation) {
      return _GiftAnimationOverlay(event: event);
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      );
    },
  );
}

class _GiftAnimationOverlay extends StatefulWidget {
  const _GiftAnimationOverlay({required this.event});

  final GiftEvent event;

  @override
  State<_GiftAnimationOverlay> createState() => _GiftAnimationOverlayState();
}

class _GiftAnimationOverlayState extends State<_GiftAnimationOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _mainController;
  late final AnimationController _particleController;

  @override
  void initState() {
    super.initState();
    _mainController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _mainController.forward();
    _particleController.repeat();

    // Auto-dismiss after animation.
    _mainController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        Navigator.of(context).maybePop();
      }
    });
  }

  @override
  void dispose() {
    _mainController.dispose();
    _particleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gift = widget.event.gift;
    final t = _mainController.value;

    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          alignment: Alignment.center,
          children: [
            // ── Particle ring ────────────────────────────────
            _ParticleRing(
              controller: _particleController,
              color: gift.color,
            ),

            // ── Central gift icon ────────────────────────────
            _GiftIcon(
              gift: gift,
              scale: Curves.elasticOut.transform(t.clamp(0.0, 1.0)),
              opacity: t < 0.1 ? t / 0.1 : (t > 0.85 ? (1 - t) / 0.15 : 1),
            ),

            // ── Gift name + sender ───────────────────────────
            Positioned(
              bottom: MediaQuery.of(context).size.height * 0.32,
              child: _GiftInfo(
                event: widget.event,
                opacity: (t * 3).clamp(0.0, 1.0).toDouble() *
                    ((1 - t) * 4).clamp(0.0, 1.0).toDouble(),
              ),
            ),

            // ── Combo multiplier badge ───────────────────────
            if (widget.event.comboMultiplier != null)
              Positioned(
                top: MediaQuery.of(context).size.height * 0.25,
                child: _ComboBadge(
                  multiplier: widget.event.comboMultiplier!,
                  opacity: (t * 2.5).clamp(0.0, 1.0).toDouble(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Sub-widgets
// ═══════════════════════════════════════════════════════════════════

/// Central gift icon with elastic scale animation.
class _GiftIcon extends StatelessWidget {
  const _GiftIcon({
    required this.gift,
    required this.scale,
    required this.opacity,
  });

  final Gift gift;
  final double scale;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: scale,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                gift.color.withValues(alpha: 0.4),
                gift.color.withValues(alpha: 0),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: gift.color.withValues(alpha: 0.5),
                blurRadius: 40,
                spreadRadius: 10,
              ),
            ],
          ),
          child: Icon(
            gift.icon,
            size: 56,
            color: gift.color,
          ),
        ),
      ),
    );
  }
}

/// Radiating particle ring.
class _ParticleRing extends StatelessWidget {
  const _ParticleRing({
    required this.controller,
    required this.color,
  });

  final AnimationController controller;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return CustomPaint(
          size: Size.infinite,
          painter: _ParticlePainter(
            progress: controller.value,
            color: color,
          ),
        );
      },
    );
  }
}

/// Custom painter for radiating sparkle particles.
class _ParticlePainter extends CustomPainter {
  _ParticlePainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  static const int _count = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final maxRadius = math.min(size.width, size.height) * 0.38;

    for (var i = 0; i < _count; i++) {
      final angle = (i / _count) * math.pi * 2 + progress * math.pi * 0.5;
      final radius = maxRadius * (0.3 + 0.7 * progress);
      final x = cx + math.cos(angle) * radius;
      final y = cy + math.sin(angle) * radius;

      // Particle fades out as it travels.
      final particleOpacity = (1 - progress).clamp(0.0, 1.0);
      final particleSize = 3.0 + (1 - progress) * 4;

      final paint = Paint()
        ..color = color.withValues(alpha: particleOpacity * 0.7)
        ..style = PaintingStyle.fill;

      canvas.drawCircle(Offset(x, y), particleSize, paint);

      // Tiny sparkle trail.
      if (progress < 0.8) {
        final trailPaint = Paint()
          ..color = color.withValues(alpha: particleOpacity * 0.3)
          ..style = PaintingStyle.fill;
        final trailX = cx + math.cos(angle) * (radius * 0.7);
        final trailY = cy + math.sin(angle) * (radius * 0.7);
        canvas.drawCircle(Offset(trailX, trailY), particleSize * 0.5, trailPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter old) => old.progress != progress;
}

/// Gift name + sender text.
class _GiftInfo extends StatelessWidget {
  const _GiftInfo({required this.event, required this.opacity});

  final GiftEvent event;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            event.gift.name,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleL,
              fontWeight: FontWeight.w800,
              color: event.gift.color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'from ${event.senderName}',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w500,
              color: AppColors.onImageSecondary,
            ),
          ),
          if (event.quantity > 1) ...[
            const SizedBox(height: 4),
            Text(
              '×${event.quantity}',
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                fontWeight: FontWeight.w700,
                color: AppColors.onImageTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Combo multiplier floating badge.
class _ComboBadge extends StatelessWidget {
  const _ComboBadge({required this.multiplier, required this.opacity});

  final double multiplier;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          gradient: AppGradients.giftButton,
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: AppColors.gold.withValues(alpha: 0.5),
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.gold.withValues(alpha: 0.3),
              blurRadius: 12,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.bolt_rounded,
              size: 16,
              color: AppColors.gold,
            ),
            const SizedBox(width: 4),
            Text(
              '${multiplier.toStringAsFixed(1)}× COMBO',
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                fontWeight: FontWeight.w800,
                color: AppColors.gold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
