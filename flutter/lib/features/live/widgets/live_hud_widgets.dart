import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/platform_icon.dart';
import '../../../core/widgets/waveform_bars.dart';
import '../live_data.dart';
import 'solid_panel.dart';

/// ═══════════════════════════════════════════════════════════════════
/// Shared live-room HUD primitives.
///
/// Consumed by `PodbeanLiveRoomLayout` (the active room), plus
/// `creator_live_control_panel.dart` and `live_room_card.dart`:
///   • [formatCount] / [formatCompact] — count formatting.
///   • [LiveDurationTimer] — ticking session clock.
///   • [NetworkQualityIndicator] / [NetworkQualityChip] — signal readout.
///   • [RecIndicator] — pulsing "REC" chip shown while the host records.
///   • [NowSpeakingBanner] — who holds the mic right now.
///   • [RoomStatsPanel] — the togglable room-stats HUD.
/// ═══════════════════════════════════════════════════════════════════

/// `1247` → `'1,247'`.
String formatCount(int value) {
  final s = value.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    buf.write(s[i]);
    final remaining = s.length - i - 1;
    if (remaining > 0 && remaining % 3 == 0) buf.write(',');
  }
  return buf.toString();
}

/// `1247` → `'1.2K'`, `2300000` → `'2.3M'`.
String formatCompact(int value) {
  if (value >= 1000000) {
    final m = value / 1000000;
    return '${m >= 10 ? m.round().toString() : m.toStringAsFixed(1)}M';
  }
  if (value >= 1000) {
    final k = value / 1000;
    return '${k >= 10 ? k.round().toString() : k.toStringAsFixed(1)}K';
  }
  return value.toString();
}

// ═══════════════════════════════════════════════════════════════════
// Animated listener count — tweens between integer changes
// ═══════════════════════════════════════════════════════════════════

class AnimatedCountText extends StatelessWidget {
  const AnimatedCountText({
    super.key,
    required this.value,
    this.style,
    this.compact = false,
    this.duration = const Duration(milliseconds: 700),
  });

  final int value;
  final TextStyle? style;
  final bool compact;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final d = AppAnimations.withReducedMotion(context, duration);
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: d,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
        compact ? formatCompact(v) : formatCount(v),
        maxLines: 1,
        style: style,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Live duration timer — ticks every second from the room's start time
// ═══════════════════════════════════════════════════════════════════

class LiveDurationTimer extends StatefulWidget {
  const LiveDurationTimer({super.key, required this.startedAt, this.style});

  final DateTime startedAt;
  final TextStyle? style;

  @override
  State<LiveDurationTimer> createState() => _LiveDurationTimerState();
}

class _LiveDurationTimerState extends State<LiveDurationTimer> {
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  Duration get _elapsedSafe {
    final d = DateTime.now().difference(widget.startedAt);
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _elapsed = _elapsedSafe;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.of(context).disableAnimations;
    if (reduced) {
      _timer?.cancel();
      _timer = null;
      if (_elapsed != _elapsedSafe) setState(() => _elapsed = _elapsedSafe);
    } else {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed = _elapsedSafe);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = _elapsed.inHours;
    final m = (_elapsed.inMinutes % 60).toString().padLeft(2, '0');
    final s = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    final text = h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
    return ExcludeSemantics(
      child: Text(text, maxLines: 1, style: widget.style),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Network quality indicator — 4 signal bars with colored state
// ═══════════════════════════════════════════════════════════════════

class NetworkQualityIndicator extends StatelessWidget {
  const NetworkQualityIndicator({
    super.key,
    required this.quality,
    this.size = 12,
  });

  final NetworkQuality quality;
  final double size;

  static Color colorFor(NetworkQuality quality) => switch (quality) {
    NetworkQuality.unknown => AppColors.onImageTertiary,
    NetworkQuality.excellent => AppColors.ecoLight,
    NetworkQuality.good => AppColors.sky,
    NetworkQuality.fair => AppColors.amber,
    NetworkQuality.poor => AppColors.coral,
  };

  int get _level => switch (quality) {
    NetworkQuality.unknown => 0,
    NetworkQuality.excellent => 4,
    NetworkQuality.good => 3,
    NetworkQuality.fair => 2,
    NetworkQuality.poor => 1,
  };

  @override
  Widget build(BuildContext context) {
    final activeColor = colorFor(quality);
    return Semantics(
      label: 'Network quality: ${quality.name}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            AnimatedContainer(
              duration: AppAnimations.toggle,
              curve: Curves.easeOut,
              width: size * 0.32,
              height: size * (0.4 + 0.2 * i),
              decoration: BoxDecoration(
                color: i < _level
                    ? activeColor
                    : Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Panel pill: wifi glyph + signal bars (+ optional label).
class NetworkQualityChip extends StatelessWidget {
  const NetworkQualityChip({
    super.key,
    required this.quality,
    this.label = false,
  });

  final NetworkQuality quality;
  final bool label;

  static String labelOf(NetworkQuality quality) => switch (quality) {
    NetworkQuality.unknown => 'Unknown',
    NetworkQuality.excellent => 'Excellent',
    NetworkQuality.good => 'Good',
    NetworkQuality.fair => 'Fair',
    NetworkQuality.poor => 'Poor',
  };

  @override
  Widget build(BuildContext context) {
    return SolidPanel(
      borderRadius: BorderRadius.circular(AppRadius.circle),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PlatformIcon(
            icon: const AppIcon(
              Icons.wifi_rounded,
              cupertino: CupertinoIcons.wifi,
            ),
            size: 11,
            color: NetworkQualityIndicator.colorFor(quality),
          ),
          const SizedBox(width: 5),
          NetworkQualityIndicator(quality: quality, size: 11),
          if (label) ...[
            const SizedBox(width: 4),
            Text(
              labelOf(quality),
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w700,
                color: AppColors.onImageSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Mic activity glow — breathing halo behind a mic badge
// ═══════════════════════════════════════════════════════════════════

class MicActivityGlow extends StatefulWidget {
  const MicActivityGlow({
    super.key,
    required this.active,
    this.color = AppColors.eco,
    this.size = 30,
    this.child,
  });

  final bool active;
  final Color color;
  final double size;
  final Widget? child;

  @override
  State<MicActivityGlow> createState() => _MicActivityGlowState();
}

class _MicActivityGlowState extends State<MicActivityGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _sync();
  }

  @override
  void didUpdateWidget(covariant MicActivityGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  void _sync() {
    if (widget.active) {
      _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            return Opacity(
              opacity: active ? 0.55 + 0.45 * t : 0,
              child: Transform.scale(
                scale: active ? 0.9 + 0.2 * t : 0.7,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: 0.35),
                  ),
                ),
              ),
            );
          },
        ),
        widget.child ?? const SizedBox.shrink(),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// "Now Speaking" banner — animated name switcher + mic activity glow
// ═══════════════════════════════════════════════════════════════════

/// Shows the speaker holding the mic right now: first speaker flagged
/// speaking, otherwise the host. Renders nothing when the stage is empty.
class NowSpeakingBanner extends StatelessWidget {
  const NowSpeakingBanner({super.key, required this.speakers});

  final List<LiveSpeaker> speakers;

  LiveSpeaker? get _current {
    if (speakers.isEmpty) return null;
    for (final s in speakers) {
      if (s.speaking) return s;
    }
    for (final s in speakers) {
      if (s.isHost) return s;
    }
    return speakers.first;
  }

  @override
  Widget build(BuildContext context) {
    final speaker = _current;
    if (speaker == null) return const SizedBox.shrink();

    final name = speaker.name;
    final isHost = speaker.isHost;
    final speaking = speaker.speaking;
    final accent = isHost ? AppColors.eco : AppColors.ecoDark;
    final duration = AppAnimations.withReducedMotion(
      context,
      const Duration(milliseconds: 340),
    );

    return RepaintBoundary(
      child: Row(
        children: [
          MicActivityGlow(
            active: speaking,
            color: accent,
            size: 26,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.1),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: Icon(
                speaking ? Icons.mic_rounded : Icons.mic_off_rounded,
                size: 12,
                color: accent,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'NOW SPEAKING',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    letterSpacing: AppTypography.trackingWide,
                    color: accent.withValues(alpha: 0.95),
                  ),
                ),
                const SizedBox(height: 1),
                AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.4),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: Text(
                    name,
                    key: ValueKey(name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onImage,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (speaking) ...[
            const SizedBox(width: AppSpacing.s),
            WaveformBars(minimal: true, count: 10, height: 12, color: accent),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Room stats panel — listeners / peak / online / duration + network
// ═══════════════════════════════════════════════════════════════════

class RoomStatsPanel extends StatelessWidget {
  const RoomStatsPanel({super.key, required this.stats, this.onClose});

  final LiveRoomStats stats;
  final VoidCallback? onClose;

  static const TextStyle _valueStyle = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: AppTypography.titleS,
    fontWeight: FontWeight.w800,
    color: AppColors.onImage,
    letterSpacing: -0.4,
  );

  @override
  Widget build(BuildContext context) {
    return SolidPanel(
      borderRadius: BorderRadius.circular(AppRadius.l),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.mPlus,
        AppSpacing.mPlus,
        AppSpacing.mPlus,
        AppSpacing.m,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'ROOM STATS',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w700,
                  letterSpacing: AppTypography.trackingWidest,
                  color: AppColors.onImageTertiary,
                ),
              ),
              const Spacer(),
              if (onClose != null)
                GestureDetector(
                  onTap: onClose,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: AppColors.onImageTertiary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  label: 'LISTENERS',
                  child: AnimatedCountText(
                    value: stats.listeners,
                    compact: true,
                    style: _valueStyle,
                  ),
                ),
              ),
              const _StatDivider(),
              Expanded(
                child: _StatCell(
                  label: 'PEAK',
                  child: AnimatedCountText(
                    value: stats.peakListeners,
                    compact: true,
                    style: _valueStyle,
                  ),
                ),
              ),
              const _StatDivider(),
              Expanded(
                child: _StatCell(
                  label: 'ONLINE',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _OnlineDot(),
                      const SizedBox(width: 5),
                      AnimatedCountText(
                        value: stats.online,
                        compact: true,
                        style: _valueStyle,
                      ),
                    ],
                  ),
                ),
              ),
              const _StatDivider(),
              Expanded(
                child: _StatCell(
                  label: 'DURATION',
                  child: LiveDurationTimer(
                    startedAt: stats.startedAt,
                    style: _valueStyle,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Row(
            children: [
              NetworkQualityIndicator(quality: stats.network, size: 11),
              const SizedBox(width: AppSpacing.s),
              Text(
                'YOUR NETWORK · ${NetworkQualityChip.labelOf(stats.network).toUpperCase()}',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w700,
                  letterSpacing: AppTypography.trackingWide,
                  color: AppColors.onImageSecondary,
                ),
              ),
              const Spacer(),
              const Text(
                'AUDIENCE LIVE',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w700,
                  letterSpacing: AppTypography.trackingWide,
                  color: AppColors.ecoLight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.micro,
            fontWeight: FontWeight.w600,
            letterSpacing: AppTypography.trackingWide,
            color: AppColors.onImageTertiary,
          ),
        ),
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      color: AppColors.hairline,
    );
  }
}

/// Softly glowing green dot — the audience "online" cue.
class _OnlineDot extends StatelessWidget {
  const _OnlineDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.ecoLight,
        boxShadow: [
          BoxShadow(
            color: AppColors.ecoLight.withValues(alpha: 0.55),
            blurRadius: 5,
            spreadRadius: 1,
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Recording indicator — pulsing red dot + REC in a panel pill
// ═══════════════════════════════════════════════════════════════════

/// Panel "REC" chip with a pulsing red dot, shown while the host records.
class RecIndicator extends StatefulWidget {
  const RecIndicator({super.key});

  @override
  State<RecIndicator> createState() => _RecIndicatorState();
}

class _RecIndicatorState extends State<RecIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SolidPanel(
      borderRadius: BorderRadius.circular(AppRadius.circle),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Opacity(
              opacity: 0.45 + 0.55 * _controller.value,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.coral,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.coral.withValues(alpha: 0.6),
                      blurRadius: 5,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          const Text(
            'REC',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w700,
              letterSpacing: AppTypography.trackingWide,
              color: AppColors.coral,
            ),
          ),
        ],
      ),
    );
  }
}
