import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_blur.dart';
import '../../../core/theme/app_borders.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../core/widgets/platform_icon.dart';
import '../../../core/widgets/waveform_bars.dart';
import '../../home/home_data.dart';
import '../../../repositories/live_host_repository.dart';
import '../../../repositories/follow_repository.dart';
import '../../../repositories/live_repository.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import '../live_reaction_provider.dart';
import '../live_room_telemetry_provider.dart';
import '../live_stage_provider.dart';
import '../live_voice_service.dart';
import 'reaction_fab.dart' show showReactionPicker;
import 'daily_ranking_pill.dart';
import 'gift_progress_pill.dart';
import 'mic_device_sheet.dart';

// ═══════════════════════════════════════════════════════════════════
// Number helpers
// ═══════════════════════════════════════════════════════════════════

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

/// The glass recipe used by HUD overlays inside the (always dark) live room.
GlassSpec hudGlassSpec(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark
      ? const GlassSpec(
          background: Color(0x14FFFFFF),
          blurSigma: AppBlur.glass,
          saturation: AppBlur.saturationGlass,
          borderColor: Color(0x2BFFFFFF),
        )
      : const GlassSpec(
          background: Color(0x1F000000),
          blurSigma: AppBlur.glass,
          saturation: AppBlur.saturationGlass,
          borderColor: Color(0x2EFFFFFF),
        );
}

const GlassSpec _hudGlassActive = GlassSpec(
  background: Color(0x33FF3B30),
  blurSigma: AppBlur.glass,
  saturation: AppBlur.saturationGlass,
  borderColor: Color(0x66FF3B30),
);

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

/// Cosmetic live count for the room preview: gently drifts up with a small
/// wobble via a repeating ticker (no timers / streams — test-safe).
class LivingCountText extends StatefulWidget {
  const LivingCountText({
    super.key,
    required this.base,
    required this.style,
    required this.formatter,
  });

  final int base;
  final TextStyle style;
  final String Function(int value) formatter;

  @override
  State<LivingCountText> createState() => _LivingCountTextState();
}

class _LivingCountTextState extends State<LivingCountText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final v = _controller.value;
            final wobble = (math.sin(v * 2 * math.pi) * 2.5).round();
            final drift = (v * 6).round();
            return Text(
              widget.formatter(widget.base + wobble + drift),
              maxLines: 1,
              style: widget.style,
            );
          },
        ),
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
    NetworkQuality.excellent => AppColors.ecoLight,
    NetworkQuality.good => AppColors.sky,
    NetworkQuality.fair => AppColors.amber,
    NetworkQuality.poor => AppColors.coral,
  };

  int get _level => switch (quality) {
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

/// Glass pill: wifi glyph + signal bars (+ optional label).
class NetworkQualityChip extends StatelessWidget {
  const NetworkQualityChip({
    super.key,
    required this.quality,
    this.label = false,
  });

  final NetworkQuality quality;
  final bool label;

  static String labelOf(NetworkQuality quality) => switch (quality) {
    NetworkQuality.excellent => 'Excellent',
    NetworkQuality.good => 'Good',
    NetworkQuality.fair => 'Fair',
    NetworkQuality.poor => 'Poor',
  };

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      spec: hudGlassSpec(context),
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
// Speaking visuals — pulsing rings, mic activity glow
// ═══════════════════════════════════════════════════════════════════

/// Pulsing ring that surrounds an avatar while its mic is active.
class SpeakingRing extends StatefulWidget {
  const SpeakingRing({
    super.key,
    required this.size,
    required this.speaking,
    this.color = AppColors.eco,
    this.width = AppBorders.divider,
    this.child,
  });

  final double size;
  final bool speaking;
  final Color color;
  final double width;
  final Widget? child;

  @override
  State<SpeakingRing> createState() => _SpeakingRingState();
}

class _SpeakingRingState extends State<SpeakingRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppAnimations.liveGlow,
    );
    _sync();
  }

  @override
  void didUpdateWidget(covariant SpeakingRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speaking != widget.speaking) _sync();
  }

  void _sync() {
    if (widget.speaking) {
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
    final ringSize = widget.size + 8;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              final active = widget.speaking;
              return Transform.scale(
                scale: active ? 1 + 0.06 * t : 1,
                child: Opacity(
                  opacity: active ? 0.4 + 0.5 * t : 0.3,
                  child: Container(
                    width: ringSize,
                    height: ringSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.color.withValues(
                          alpha: active ? 0.95 : 0.5,
                        ),
                        width: widget.width,
                      ),
                      boxShadow: active
                          ? [
                              BoxShadow(
                                color: widget.color.withValues(
                                  alpha: 0.3 + 0.35 * t,
                                ),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
              );
            },
          ),
          widget.child ?? const SizedBox.shrink(),
        ],
      ),
    );
  }
}

/// Breathing radial glow behind a mic badge while the mic is hot.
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

/// Host avatar with a coral speaking ring + live mic badge (audience HUD).
class LiveHostAvatar extends StatelessWidget {
  const LiveHostAvatar({
    super.key,
    required this.host,
    required this.size,
    this.speaking = false,
    this.micGlow = false,
  });

  final Creator host;
  final double size;
  final bool speaking;
  final bool micGlow;

  @override
  Widget build(BuildContext context) {
    final showBadge = size > 40 || micGlow;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        SpeakingRing(
          size: size,
          speaking: speaking,
          color: AppColors.eco,
          width: AppBorders.accentRing,
          child: Container(
            width: size,
            height: size,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: size > 40
                  ? [
                      BoxShadow(
                        color: AppColors.eco.withValues(alpha: 0x20 / 255),
                        spreadRadius: 8,
                      ),
                    ]
                  : null,
            ),
            child: Avatar(photoId: host.avatar, size: size),
          ),
        ),
        if (showBadge)
          Positioned(
            right: size > 40 ? 2 : -1,
            bottom: size > 40 ? 2 : -1,
            child: MicActivityGlow(
              active: micGlow,
              color: AppColors.eco,
              size: size > 40 ? 30 : 24,
              child: Container(
                width: size > 40 ? 22 : 18,
                height: size > 40 ? 22 : 18,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.eco,
                ),
                child: Icon(
                  Icons.mic_rounded,
                  color: Colors.white,
                  size: size > 40 ? 12 : 10,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Speaker avatar in the strip: ring + live waveform, or a muted badge.
class SpeakingAvatar extends StatelessWidget {
  const SpeakingAvatar({
    super.key,
    required this.avatar,
    required this.speaking,
    this.isHost = false,
    this.size = 28,
  });

  final String avatar;
  final bool speaking;
  final bool isHost;
  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = isHost ? AppColors.eco : AppColors.ecoDark;
    return SizedBox(
      width: size + 6,
      height: size + 10,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          SpeakingRing(
            size: size,
            speaking: speaking,
            color: accent,
            width: isHost ? AppBorders.accentRing : AppBorders.divider,
            child: Container(
              width: size,
              height: size,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(shape: BoxShape.circle),
              child: Avatar(photoId: avatar, size: size),
            ),
          ),
          if (speaking)
            Positioned(
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xB30A0A15),
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: WaveformBars(
                  minimal: true,
                  count: 6,
                  height: 6,
                  color: accent,
                ),
              ),
            ),
          if (!speaking && !isHost)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xCC0A0A15),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.mic_off_rounded,
                  size: 8,
                  color: AppColors.onImageTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One speaker in the strip: avatar + name + status.
class SpeakerTile extends StatelessWidget {
  const SpeakerTile({super.key, required this.speaker, this.size = 52});

  final LiveSpeaker speaker;

  /// Avatar diameter — large enough to read facial detail, small enough to
  /// keep the whole stage visible without scrolling.
  final double size;

  @override
  Widget build(BuildContext context) {
    final speaking = speaker.speaking;
    final accent = speaker.isHost ? AppColors.eco : AppColors.ecoDark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SpeakingAvatar(
          avatar: speaker.avatar,
          speaking: speaking,
          isHost: speaker.isHost,
          size: size,
        ),
        const SizedBox(height: 5),
        SizedBox(
          width: 76,
          child: Text(
            speaker.name,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w600,
              color: speaking ? AppColors.onImage : AppColors.onImageTertiary,
            ),
          ),
        ),
        const SizedBox(height: 1),
        Text(
          speaker.isHost ? 'HOST' : (speaking ? 'SPEAKING' : 'MUTED'),
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.micro,
            fontWeight: FontWeight.w700,
            letterSpacing: AppTypography.trackingWide,
            color: speaking ? accent : AppColors.onImageTertiary,
          ),
        ),
      ],
    );
  }
}

/// Horizontally scrollable stage row (host first, then guests).
class SpeakerStrip extends StatelessWidget {
  const SpeakerStrip({super.key, required this.speakers, this.height = 116});

  final List<LiveSpeaker> speakers;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (speakers.isEmpty) return const SizedBox.shrink();
    return RepaintBoundary(
      child: SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
          itemCount: speakers.length,
          separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.mPlus),
          itemBuilder: (context, i) => SpeakerTile(speaker: speakers[i]),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// "Now Speaking" banner — animated name switcher + mic activity glow
// ═══════════════════════════════════════════════════════════════════

class NowSpeakingBanner extends StatelessWidget {
  const NowSpeakingBanner({
    super.key,
    required this.name,
    required this.isHost,
    required this.speaking,
  });

  final String name;
  final bool isHost;
  final bool speaking;

  @override
  Widget build(BuildContext context) {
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
// Listeners row — overlapping avatars with join/leave animations
// ═══════════════════════════════════════════════════════════════════

/// Renders a diff-animated row of listener avatars. New viewers pop in
/// (elastic scale), removed ones shrink away in place while the rest slide.
class ListenersRow extends StatefulWidget {
  const ListenersRow({
    super.key,
    required this.viewers,
    this.countLabel,
    this.avatarSize = 32,
    this.overlap = 24,
  });

  final List<ListenerViewer> viewers;
  final String? countLabel;
  final double avatarSize;
  final double overlap;

  @override
  State<ListenersRow> createState() => _ListenersRowState();
}

class _RowViewer {
  _RowViewer({required this.id, required this.viewer});

  final String id;
  final ListenerViewer viewer;
  int exitIndex = -1;
}

class _ListenersRowState extends State<ListenersRow> {
  final List<_RowViewer> _visible = [];
  final List<_RowViewer> _exiting = [];

  @override
  void initState() {
    super.initState();
    for (final v in widget.viewers) {
      _visible.add(_RowViewer(id: v.id, viewer: v));
    }
  }

  @override
  void didUpdateWidget(covariant ListenersRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.viewers, widget.viewers)) return;
    _applyDiff(oldWidget.viewers, widget.viewers);
  }

  void _applyDiff(List<ListenerViewer> oldList, List<ListenerViewer> newList) {
    final newIds = newList.map((v) => v.id).toSet();
    final current = <String>{for (final v in _visible) v.id};

    // Removals: capture the exit index before removing so leaving avatars
    // shrink away at the position they occupied.
    for (var i = 0; i < _visible.length; i++) {
      final rv = _visible[i];
      if (!newIds.contains(rv.id)) {
        rv.exitIndex = i;
        _exiting.add(rv);
      }
    }
    _visible.removeWhere((rv) => !newIds.contains(rv.id));

    // Additions: append new viewers at the end.
    for (final v in newList) {
      if (!current.contains(v.id)) {
        _visible.add(_RowViewer(id: v.id, viewer: v));
      }
    }
  }

  void _removeExiting(_RowViewer rv) {
    if (!mounted) return;
    setState(() => _exiting.remove(rv));
  }

  @override
  Widget build(BuildContext context) {
    final count = _visible.length;
    final totalWidth = count == 0
        ? 0.0
        : (count - 1) * widget.overlap + widget.avatarSize;
    return RepaintBoundary(
      child: SizedBox(
        height: widget.avatarSize + 4,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: totalWidth,
              height: widget.avatarSize + 4,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < _visible.length; i++)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      left: i * widget.overlap,
                      top: 2,
                      child: _JoinAvatar(
                        avatar: _visible[i].viewer.avatar,
                        size: widget.avatarSize,
                      ),
                    ),
                  for (final ex in _exiting)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      left: math.max(0, ex.exitIndex) * widget.overlap,
                      top: 2,
                      child: _LeaveAvatar(
                        avatar: ex.viewer.avatar,
                        size: widget.avatarSize,
                        onDone: () => _removeExiting(ex),
                      ),
                    ),
                ],
              ),
            ),
            if (widget.countLabel != null) ...[
              const SizedBox(width: AppSpacing.s),
              _CountPill(label: widget.countLabel!, size: widget.avatarSize),
            ],
          ],
        ),
      ),
    );
  }
}

class _CircleAvatar extends StatelessWidget {
  const _CircleAvatar({required this.avatar, required this.size});

  final String avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: AppBorders.divider,
        ),
      ),
      child: Avatar(photoId: avatar, size: size),
    );
  }
}

/// Entrance animation: elastic pop-in.
class _JoinAvatar extends StatefulWidget {
  const _JoinAvatar({required this.avatar, required this.size});

  final String avatar;
  final double size;

  @override
  State<_JoinAvatar> createState() => _JoinAvatarState();
}

class _JoinAvatarState extends State<_JoinAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );
    _scale = Tween(
      begin: 0.4,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.elasticOut));
    _fade = Tween(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Transform.scale(
        scale: _scale.value,
        child: Opacity(
          opacity: _fade.value,
          child: _CircleAvatar(avatar: widget.avatar, size: widget.size),
        ),
      ),
    );
  }
}

/// Exit animation: shrink + fade in place, then report done.
class _LeaveAvatar extends StatefulWidget {
  const _LeaveAvatar({
    required this.avatar,
    required this.size,
    required this.onDone,
  });

  final String avatar;
  final double size;
  final VoidCallback onDone;

  @override
  State<_LeaveAvatar> createState() => _LeaveAvatarState();
}

class _LeaveAvatarState extends State<_LeaveAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _scale = Tween(
      begin: 1.0,
      end: 0.3,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));
    _fade = Tween(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));
    _controller.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Transform.scale(
        scale: _scale.value,
        child: Opacity(
          opacity: _fade.value,
          child: _CircleAvatar(avatar: widget.avatar, size: widget.size),
        ),
      ),
    );
  }
}

/// "+1.2K" pill with a soft green online dot.
class _CountPill extends StatelessWidget {
  const _CountPill({required this.label, required this.size});

  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: size,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(size / 2),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _OnlineDot(),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: AppColors.onImageTertiary,
            ),
          ),
        ],
      ),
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

/// Cosmetic preview simulation: every cycle a viewer pops in, then out,
/// so the avatar row feels alive without any timers or streams.
class LivingListenersRow extends StatefulWidget {
  const LivingListenersRow({
    super.key,
    required this.baseAvatars,
    required this.countLabel,
    this.avatarSize = 36,
    this.overlap = 26,
    this.pool = _defaultPopPool,
  });

  final List<String> baseAvatars;
  final String countLabel;
  final double avatarSize;
  final double overlap;
  final List<String> pool;

  static const List<String> _defaultPopPool = [
    '1534528741775-53994a69daeb',
    '1517841905240-472988babdf9',
    '1524504388940-b1c1722653e1',
    '1438761681033-6461ffad8d80',
  ];

  @override
  State<LivingListenersRow> createState() => _LivingListenersRowState();
}

class _LivingListenersRowState extends State<LivingListenersRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final List<ListenerViewer> _viewers = [];
  int _seq = 0;
  bool _popped = false;
  bool _unpopped = false;
  String? _popId;

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < widget.baseAvatars.length; i++) {
      _viewers.add(
        ListenerViewer(id: 'base-$i', name: '', avatar: widget.baseAvatars[i]),
      );
    }
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
    _controller.addListener(_onTick);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTick() {
    final v = _controller.value;
    var changed = false;
    if (!_popped && v >= 0.04 && v <= 0.06) {
      _popped = true;
      final candidates = widget.pool
          .where((a) => !_viewers.any((x) => x.avatar == a))
          .toList();
      if (candidates.isNotEmpty) {
        _popId = 'pop-${_seq++}';
        _viewers.add(
          ListenerViewer(
            id: _popId!,
            name: '',
            avatar: candidates[_seq % candidates.length],
          ),
        );
        changed = true;
      }
    }
    if (_popped && !_unpopped && v >= 0.55 && v <= 0.57 && _popId != null) {
      _unpopped = true;
      _viewers.removeWhere((x) => x.id == _popId);
      changed = true;
    }
    if (v < 0.02 && _popped && _unpopped) {
      _popped = false;
      _unpopped = false;
      _popId = null;
    }
    if (changed && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListenersRow(
      viewers: List.unmodifiable(_viewers),
      countLabel: widget.countLabel,
      avatarSize: widget.avatarSize,
      overlap: widget.overlap,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Small glass icon button (HUD chrome)
// ═══════════════════════════════════════════════════════════════════

class HudIconButton extends StatelessWidget {
  const HudIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.semanticsLabel,
    this.active = false,
    this.color,
    this.size = 26,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String semanticsLabel;
  final bool active;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: GlassContainer(
          spec: active ? _hudGlassActive : hudGlassSpec(context),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: size <= 26 ? 14 : (size <= 32 ? 18 : 22),
              color: active
                  ? AppColors.accent
                  : (color ?? AppColors.onImageTertiary),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Live room statistics panel — glass overlay with animated stats
// ═══════════════════════════════════════════════════════════════════

class LiveStatsPanel extends ConsumerWidget {
  const LiveStatsPanel({super.key, required this.room, this.onClose});

  final LiveRoom room;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final stats = telemetry.stats ?? fallbackRoomStats(room);
    const valueStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: AppTypography.titleS,
      fontWeight: FontWeight.w800,
      color: AppColors.onImage,
      letterSpacing: -0.4,
    );

    return GlassContainer(
      spec: hudGlassSpec(context),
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
                    style: valueStyle,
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
                    style: valueStyle,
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
                        style: valueStyle,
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
                    style: valueStyle,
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
                'NETWORK · ${NetworkQualityChip.labelOf(stats.network).toUpperCase()}',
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
      width: AppBorders.hairline,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      color: Colors.white.withValues(alpha: 0.08),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Recording indicator — pulsing red dot + REC in a glass pill
// ═══════════════════════════════════════════════════════════════════

/// Glass "REC" chip with a pulsing red dot, shown while the host records.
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
    return GlassContainer(
      spec: hudGlassSpec(context),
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

// ═══════════════════════════════════════════════════════════════════
// Live room HUD — the joined room's premium audience experience
// ═══════════════════════════════════════════════════════════════════

/// The audience HUD column for the joined room: header with live count and
/// network, "Now Speaking" banner, speaker strip, and the animated listeners
/// row. Owns the telemetry subscription while mounted, plus the host-control
/// subscription when [canControl] is true (hosts / co-hosts).
class LiveRoomHud extends ConsumerStatefulWidget {
  const LiveRoomHud({
    super.key,
    required this.room,
    required this.showStats,
    required this.onToggleStats,
    this.canControl = false,
    this.onOpenControls,
    this.onOpenShareSheet,
    this.onExitRequest,
  });

  final LiveRoom room;
  final bool showStats;
  final VoidCallback onToggleStats;

  /// Whether the current user is the host or a co-host (shows the controls
  /// button + recording indicator).
  final bool canControl;

  /// Opens the creator live control panel (hosts / co-hosts only).
  final VoidCallback? onOpenControls;

  /// Opens the premium share sheet.
  final VoidCallback? onOpenShareSheet;

  /// Exits the room (leave / end-room flow for hosts).
  final VoidCallback? onExitRequest;

  @override
  ConsumerState<LiveRoomHud> createState() => _LiveRoomHudState();
}

class _LiveRoomHudState extends ConsumerState<LiveRoomHud> {
  // Notifiers are captured in initState — Riverpod 3 forbids `ref` in
  // dispose (the element is already deactivated by then).
  late final LiveRoomTelemetryNotifier _telemetry;
  late final LiveHostNotifier _host;

  @override
  void initState() {
    super.initState();
    _telemetry = ref.read(liveRoomTelemetryProvider.notifier);
    _host = ref.read(liveHostProvider.notifier);
    _telemetry.startListening(widget.room.id);
    if (widget.canControl) {
      _host.startListening(widget.room.id);
    }
  }

  @override
  void didUpdateWidget(covariant LiveRoomHud oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room.id != widget.room.id) {
      _telemetry.startListening(widget.room.id);
      if (widget.canControl) {
        _host.startListening(widget.room.id);
      }
    }
    if (oldWidget.canControl != widget.canControl) {
      if (widget.canControl) {
        _host.startListening(widget.room.id);
      } else {
        _host.stopListening();
      }
    }
  }

  @override
  void dispose() {
    // Deferred post-frame: stopListening can reset provider state, which
    // Riverpod 3 forbids inside dispose (the element is already deactivated).
    final telemetry = _telemetry;
    final host = _host;
    final canControl = widget.canControl;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      telemetry.stopListening();
      if (canControl) host.stopListening();
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final stats = telemetry.stats ?? fallbackRoomStats(widget.room);
    final host = widget.room.host;
    // Merge real LiveKit speaking events (participant identities = user uuids,
    // matching the speaker ids in the telemetry snapshot) with the simulated
    // telemetry so the HUD reflects actual audio levels.
    final voice = ref.watch(liveVoiceProvider);
    final voiceSpeaking = voice.speaking;
    final hostId = stats.speakers.any((s) => s.isHost)
        ? stats.speakers.firstWhere((s) => s.isHost).id
        : '';
    final hostSpeaking = stats.hostSpeaking || voiceSpeaking.contains(hostId);
    final hostState = widget.canControl ? ref.watch(liveHostProvider) : null;
    final recording = hostState?.host?.isRecording ?? false;
    final reactionCount = ref.watch(liveReactionProvider).total;

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.m,
          AppSpacing.s,
          AppSpacing.m,
          0,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Row 1: Host identity (left) + Listener controls + Close (right)
            _buildHostIdentityRow(
              host,
              stats,
              recording: recording,
              hostSpeaking: hostSpeaking,
              reactionCount: reactionCount,
              listenerCount: stats.listeners,
              viewers: telemetry.listeners,
              hostState: hostState,
            ),

            // ── Listener stage banner (viewers only) ─────────────
            if (!widget.canControl) ...[
              const SizedBox(height: AppSpacing.s),
              _buildStageBanner(context),
            ],

            const SizedBox(height: AppSpacing.s),

            // ── Row 2: Daily Ranking (left) + Gift Progress (right)
            _buildSubHeaderRow(),
          ],
        ),
      ),
    );
  }

  /// Slim glass banner for the listener's stage state: pending request
  /// (with cancel) or on-stage (with leave-stage). Hidden otherwise.
  Widget _buildStageBanner(BuildContext context) {
    final stage = ref.watch(liveStageStatusProvider(widget.room.id)).value;
    if (stage == null) return const SizedBox.shrink();
    final repo = ref.read(liveHostRepositoryProvider);
    final voice = ref.watch(liveVoiceProvider);

    final Widget content;
    switch (stage.status) {
      case StageStatus.pending:
        content = Row(
          children: [
            const Icon(
              Icons.hourglass_top_rounded,
              size: 13,
              color: AppColors.amber,
            ),
            const SizedBox(width: AppSpacing.s),
            const Expanded(
              child: Text(
                'Request sent — waiting for the host',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onImageSecondary,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => repo.cancelRequestToSpeak(widget.room.id),
              behavior: HitTestBehavior.opaque,
              child: const Text(
                'Cancel',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: AppColors.coral,
                ),
              ),
            ),
          ],
        );
      case StageStatus.speaker:
        content = Row(
          children: [
            Icon(
              voice.micEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
              size: 13,
              color: voice.micEnabled
                  ? AppColors.ecoLight
                  : AppColors.onImageTertiary,
            ),
            const SizedBox(width: AppSpacing.s),
            const Expanded(
              child: Text(
                "You're on stage",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onImage,
                ),
              ),
            ),
            GestureDetector(
              onTap: () {
                ref.read(liveVoiceProvider.notifier).setPublishEnabled(false);
                repo.leaveStage(widget.room.id);
              },
              behavior: HitTestBehavior.opaque,
              child: const Text(
                'Leave stage',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ecoLight,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            GestureDetector(
              onTap: () => showMicDeviceSheet(context),
              behavior: HitTestBehavior.opaque,
              child: const Icon(
                Icons.settings_rounded,
                size: 15,
                color: AppColors.sky,
              ),
            ),
          ],
        );
      default:
        return const SizedBox.shrink();
    }

    return GlassContainer(
      spec: stage.status == StageStatus.speaker
          ? _hudGlassActive
          : hudGlassSpec(context),
      borderRadius: BorderRadius.circular(AppRadius.l),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      child: content,
    );
  }

  /// Row 1: Host identity (left) + Listener count/controls + Close (right).
  ///
  /// Matches the reference layout:
  /// ```
  /// [ Avatar ] [ Host Name ]  [ + Follow ]    [ Avatars 12 ] [ v ] [ X ]
  ///            [ ♥ 11.2K  ]
  /// ```
  Widget _buildHostIdentityRow(
    Creator host,
    LiveRoomStats stats, {
    required bool recording,
    required bool hostSpeaking,
    required int reactionCount,
    required int listenerCount,
    required List<ListenerViewer> viewers,
    required LiveHostPanelState? hostState,
  }) {
    return Row(
      children: [
        // The live badge above the host block keeps the viewer HUD clearly
        // framed as a live room instead of a generic social card.
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xxs,
          ),
          decoration: BoxDecoration(
            color: AppColors.coral.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(color: AppColors.coral.withValues(alpha: 0.5)),
          ),
          child: const Text(
            'LIVE',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w800,
              letterSpacing: AppTypography.trackingWide,
              color: AppColors.coral,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s),

        // ── LEFT: Host identity block ────────────────────────────
        // Small host avatar (36px)
        LiveHostAvatar(
          host: host,
          size: 36,
          speaking: hostSpeaking,
          micGlow: hostSpeaking,
        ),
        const SizedBox(width: AppSpacing.s),

        // ── Host name + heart count ──────────────────────────────
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Host name (truncated)
              Text(
                host.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onImage,
                ),
              ),
              const SizedBox(height: 1),
              // Heart / reaction count
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.favorite_rounded,
                    size: 10,
                    color: AppColors.coral,
                  ),
                  const SizedBox(width: 3),
                  AnimatedCountText(
                    value: reactionCount,
                    compact: true,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w600,
                      color: AppColors.onImageSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── Red Follow pill ──────────────────────────────────────
        _FollowButton(host: host),

        const SizedBox(width: AppSpacing.m),

        // ── RIGHT: Listener controls ─────────────────────────────
        // Overlapping listener avatars + count
        _ListenerCountChip(listeners: listenerCount, viewers: viewers),
        const SizedBox(width: AppSpacing.xs),

        // Recording status indicator — pulsing red dot + elapsed timer.
        if (recording)
          _RecordingStatusChip(
            recording: recording,
            duration: hostState?.recordingDuration ?? Duration.zero,
          ),
        const SizedBox(width: AppSpacing.xs),

        // Chevron down (expand / stats toggle)
        HudIconButton(
          icon: Icons.keyboard_arrow_down_rounded,
          size: 30,
          onTap: widget.onToggleStats,
          semanticsLabel: 'Toggle stats',
        ),
        const SizedBox(width: AppSpacing.xs),

        // Share button — opens the premium share sheet.
        if (widget.onOpenShareSheet != null)
          HudIconButton(
            icon: Icons.share_rounded,
            size: 30,
            onTap: widget.onOpenShareSheet!,
            semanticsLabel: 'Share room',
          ),
        const SizedBox(width: AppSpacing.xs),

        // Close button — large touch target, easy to reach.
        // For hosts: opens Leave / End Live confirmation.
        // For listeners: leaves the room.
        GestureDetector(
          onTap: widget.onExitRequest,
          behavior: HitTestBehavior.opaque,
          child: Semantics(
            label: 'Close room',
            button: true,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              child: const Icon(
                Icons.close_rounded,
                size: 22,
                color: AppColors.onImage,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Row 2: Daily Ranking pill (left) + Gift Progress pill (right).
  Widget _buildSubHeaderRow() {
    return Row(
      children: [
        // Daily Ranking pill — uses real data when available
        DailyRankingPill(roomId: widget.room.id),
        const Spacer(),
        // Gift Progress pill — reads from giftProvider
        const GiftProgressPill(),
      ],
    );
  }
}

/// Red pill-shaped Follow button for the host.
///
/// When tapped, triggers the real follow API. Shows "Following" state
/// when the user already follows this creator.
class _FollowButton extends ConsumerStatefulWidget {
  const _FollowButton({required this.host});

  final Creator host;

  @override
  ConsumerState<_FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends ConsumerState<_FollowButton> {
  String? _hostUserId;
  bool _following = false;
  bool _loading = true;
  bool _busy = false;
  StreamSubscription<bool>? _followSub;

  @override
  void initState() {
    super.initState();
    _loadFollowState();
  }

  @override
  void dispose() {
    _followSub?.cancel();
    super.dispose();
  }

  Future<void> _loadFollowState() async {
    try {
      final hostUserId = await ref
          .read(liveRepositoryProvider)
          .hostUserId(widget.host.id);
      if (!mounted) return;
      if (hostUserId == null || hostUserId.isEmpty) {
        setState(() => _loading = false);
        return;
      }
      _hostUserId = hostUserId;
      final repo = ref.read(followRepositoryProvider);
      final following = await repo.isFollowingUser(hostUserId);
      if (!mounted) return;
      setState(() {
        _following = following;
        _loading = false;
      });
      _followSub = repo.followStatusStream(hostUserId).listen((following) {
        if (mounted && !_busy) setState(() => _following = following);
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleFollow() async {
    final hostUserId = _hostUserId;
    if (_busy || _loading || hostUserId == null) return;
    final repo = ref.read(followRepositoryProvider);
    final next = !_following;
    setState(() {
      _following = next;
      _busy = true;
    });
    try {
      if (next) {
        await repo.followUser(hostUserId);
      } else {
        await repo.unfollowUser(hostUserId);
      }
    } catch (_) {
      if (mounted) setState(() => _following = !next);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: _following
          ? 'Unfollow ${widget.host.name}'
          : 'Follow ${widget.host.name}',
      button: true,
      child: GestureDetector(
        onTap: _toggleFollow,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: _loading
                ? Colors.white.withValues(alpha: 0.12)
                : _following
                ? Colors.white.withValues(alpha: 0.12)
                : AppColors.coral,
            borderRadius: BorderRadius.circular(AppRadius.circle),
            border: _following
                ? Border.all(color: Colors.white.withValues(alpha: 0.2))
                : null,
          ),
          child: _loading
              ? const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                )
              : Text(
                  _following ? 'Following' : '+ Follow',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    color: _following
                        ? AppColors.onImageSecondary
                        : Colors.white,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Compact chip showing overlapping listener avatars + count.
///
/// Matches the reference: small overlapping avatars with a count badge
/// (e.g. "12") and a chevron for expand/collapse.
class _ListenerCountChip extends StatelessWidget {
  const _ListenerCountChip({required this.listeners, required this.viewers});

  final int listeners;
  final List<ListenerViewer> viewers;

  @override
  Widget build(BuildContext context) {
    // Show up to 2 overlapping avatars + a count badge.
    final visibleAvatars = viewers.take(2).toList();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Overlapping avatars
          SizedBox(
            width: visibleAvatars.isNotEmpty ? 36 : 0,
            height: 24,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < visibleAvatars.length; i++)
                  Positioned(
                    left: i * 12.0,
                    child: Container(
                      width: 22,
                      height: 22,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF0A0A15),
                          width: 1.5,
                        ),
                      ),
                      child: Avatar(
                        photoId: visibleAvatars[i].avatar,
                        size: 22,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          // Listener count
          Text(
            formatCompact(listeners),
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: AppColors.onImage,
            ),
          ),
        ],
      ),
    );
  }
}

/// Recording status chip — pulsing red dot + elapsed timer.
/// Placed in the HUD header when recording is active.
class _RecordingStatusChip extends StatefulWidget {
  const _RecordingStatusChip({required this.recording, required this.duration});

  final bool recording;
  final Duration duration;

  @override
  State<_RecordingStatusChip> createState() => _RecordingStatusChipState();
}

class _RecordingStatusChipState extends State<_RecordingStatusChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.recording) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s,
            vertical: 3,
          ),
          decoration: BoxDecoration(
            color: AppColors.red.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(color: AppColors.red.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pulsing red dot
              AnimatedContainer(
                duration: const Duration(milliseconds: 800),
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.red.withValues(
                    alpha: 0.4 + (_pulse.value * 0.6),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'REC ${_formatDuration(widget.duration)}',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.red,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = d.inHours;
    if (hours > 0) {
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }
}
