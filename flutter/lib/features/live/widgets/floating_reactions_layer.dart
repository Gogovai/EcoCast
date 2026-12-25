import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/platform_icon.dart';
import '../live_reaction.dart';
import '../live_reaction_provider.dart';

// ═══════════════════════════════════════════════════════════════════
// Floating reactions layer — the reaction bubble animation.
//
// One repeating AnimationController drives EVERY bubble, so rapid taps only
// add a lightweight entry to a capped list — no per-bubble controllers,
// timers or streams. Each bubble pops in (elastic scale), drifts on a sine
// path (random horizontal movement), rises up the layer and fades out.
// The layer ignores pointers and semantics entirely (pure decoration).
//
// Note: no sparkle / burst particles are spawned here — the reaction is
// represented purely by the rising hearts.
// ═══════════════════════════════════════════════════════════════════

class FloatingReactionsLayer extends ConsumerStatefulWidget {
  const FloatingReactionsLayer({
    super.key,
    required this.roomId,
    this.maxBubbles = 16,
    this.lifetime = const Duration(milliseconds: 2200),
    this.trayY = 0.86,
    this.minSize = 22,
    this.maxSize = 34,
  });

  final int roomId;

  /// Hard cap on concurrent bubbles — oldest drops when exceeded.
  final int maxBubbles;

  /// Full flight time of one bubble.
  final Duration lifetime;

  /// Fraction of the layer height where bubbles start (near the reaction tray).
  final double trayY;

  final double minSize;
  final double maxSize;

  @override
  ConsumerState<FloatingReactionsLayer> createState() =>
      _FloatingReactionsLayerState();
}

class _Bubble {
  _Bubble({
    required this.type,
    required this.spawnAt,
    required this.x,
    required this.phase,
    required this.freq,
    required this.amp,
    required this.size,
    required this.scale,
  });

  final ReactionType type;

  /// Wall-clock spawn time — age is always exact, even across controller cycles.
  final DateTime spawnAt;

  /// Horizontal spawn position as a fraction of layer width.
  final double x;

  final double phase;
  final double freq;
  final double amp;
  final double size;
  final double scale;
}

class _FloatingReactionsLayerState extends ConsumerState<FloatingReactionsLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final List<_Bubble> _bubbles = [];
  final math.Random _rng = math.Random();
  bool _initialized = false;
  bool _animationStartScheduled = false;
  final Set<int> _seenReactionIds = <int>{};

  @override
  void initState() {
    super.initState();
    // No animation frames while idle. On mobile Web the previous always-
    // running controller repainted the overlay over the room backdrop,
    // including when no one had reacted.
    _controller = AnimationController(vsync: this, duration: widget.lifetime)
      ..addListener(_pruneExpired);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Consumes newly arrived reactions from the provider, spawning one bubble
  /// per reaction. Batches are drained by id — each bubble exactly once.
  void _consume(List<LiveReaction> pending) {
    if (!_initialized) {
      // Initialize even when pending is empty: otherwise the first real
      // reaction after mounting is mistakenly treated as stale and hidden.
      _initialized = true;
      if (pending.isNotEmpty) {
        // On remount, suppress only reactions queued before this layer existed.
        _seenReactionIds.addAll(pending.map((r) => r.id));
        return;
      }
    }
    if (pending.isEmpty) return;
    for (final r in pending) {
      if (!_seenReactionIds.add(r.id)) continue;
      _spawn(r.type);
    }
    if (_seenReactionIds.length > 200) {
      _seenReactionIds.removeAll(
        _seenReactionIds.take(_seenReactionIds.length - 100).toList(),
      );
    }
  }

  void _spawn(ReactionType type) {
    _bubbles.add(
      _Bubble(
        type: type,
        spawnAt: DateTime.now(),
        x: 0.54 + _rng.nextDouble() * 0.12,
        phase: _rng.nextDouble() * math.pi * 2,
        freq: 0.8 + _rng.nextDouble() * 1.2,
        amp: 6 + _rng.nextDouble() * 10,
        size:
            widget.minSize +
            _rng.nextDouble() * (widget.maxSize - widget.minSize),
        scale: 0.75 + _rng.nextDouble() * 0.55,
      ),
    );
    if (_bubbles.length > widget.maxBubbles) {
      _bubbles.removeAt(0);
    }
    // Reactions arrive through Riverpod while this widget is building.
    // Starting a ticker synchronously inside build can mark AnimatedBuilder
    // dirty mid-frame and cause Android Web's overlay to flash.
    if (!_controller.isAnimating && !_animationStartScheduled) {
      _animationStartScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _animationStartScheduled = false;
        if (mounted && _bubbles.isNotEmpty && !_controller.isAnimating) {
          _controller.repeat();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(
      liveReactionProvider.select((state) => state.pending),
    );
    _consume(pending);

    return RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              final startY = h * widget.trayY;
              return AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      for (final b in _bubbles) _buildBubble(b, w, startY),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _pruneExpired() {
    final now = DateTime.now();
    _bubbles.removeWhere((b) => now.difference(b.spawnAt) >= widget.lifetime);
    // Stop repainting immediately once the last floating icon disappears.
    if (_bubbles.isEmpty && _controller.isAnimating) _controller.stop();
  }

  double _age(_Bubble b) {
    final ms = DateTime.now().difference(b.spawnAt).inMilliseconds;
    final t = ms / widget.lifetime.inMilliseconds;
    return t.clamp(0.0, 1.0).toDouble();
  }

  Widget _buildBubble(_Bubble b, double w, double startY) {
    final t = _age(b);
    if (t >= 1) return const SizedBox.shrink();
    // Rise from the tray line toward the top.
    final rise = startY - t * (startY - 30);
    // Random horizontal movement along a sine path.
    final drift = math.sin(t * math.pi * 2 * b.freq + b.phase) * b.amp;
    return Positioned(
      left: w * b.x - b.size / 2 + drift,
      top: rise - b.size / 2,
      child: Transform.scale(
        scale: _bubbleScale(t) * b.scale,
        child: Opacity(
          opacity: _bubbleOpacity(t),
          child: PlatformIcon(
            icon: b.type.icon,
            size: b.size,
            color: b.type.color,
          ),
        ),
      ),
    );
  }

  /// Fade in over the first 8% of the flight, hold, fade out over the last 18%.
  double _bubbleOpacity(double t) {
    if (t < 0.08) return t / 0.08;
    if (t > 0.82) return (1 - t) / 0.18;
    return 1;
  }

  /// Elastic pop-in on the first 14% of the flight.
  double _bubbleScale(double t) {
    if (t >= 0.14) return 1;
    final p = (t / 0.14).clamp(0.0, 1.0).toDouble();
    return Curves.elasticOut.transform(p).clamp(0.0, 1.4).toDouble();
  }
}
