import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/cover.dart';
import '../../../core/widgets/ecocast_icon.dart';
import '../../../core/widgets/waveform_bars.dart';
import '../../player/player_provider.dart';

/// Compact global player docked above the primary navigation.
///
/// The component stays visually lightweight: artwork, title/creator, real
/// progress, waveform, play/pause and dismiss. It adapts its density to the
/// available width instead of allowing controls to collide on small screens.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key, required this.onOpen, required this.onClose});

  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final podcast = player.podcast;
    if (podcast == null) return const SizedBox.shrink();

    final isPlaying = player.isPlaying;
    final engineSeconds = player.engineDurationSeconds ?? 0;
    final totalSeconds = engineSeconds > 0 ? engineSeconds : player.durationSeconds;
    final progress = totalSeconds > 0
        ? (player.positionSeconds / totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.96, end: 1.0),
      duration: AppAnimations.slideUp,
      curve: AppAnimations.springOut,
      builder: (context, scale, child) => Transform.scale(
        scale: scale,
        alignment: Alignment.bottomCenter,
        child: child,
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onOpen,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.navBarBackground,
              border: Border(
                top: BorderSide(color: AppColors.divider),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: AppColors.surfaceSoft),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          child: const ColoredBox(color: AppColors.amber),
                        ),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: SizedBox(
                    height: 64,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final compact = constraints.maxWidth < 420;
                          return Row(
                            children: [
                              Cover(
                                photoId: podcast.cover,
                                size: compact ? 42 : 46,
                                radius: AppRadius.control,
                              ),
                              const SizedBox(width: AppSpacing.m),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      podcast.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: AppTypography.fontFamily,
                                        fontSize: AppTypography.meta,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      podcast.creator,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: AppTypography.fontFamily,
                                        fontSize: AppTypography.micro,
                                        color: AppColors.textTertiary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!compact) ...[
                                const SizedBox(width: AppSpacing.m),
                                WaveformBars(
                                  count: 8,
                                  height: 20,
                                  minimal: true,
                                  playing: isPlaying,
                                ),
                              ],
                              const SizedBox(width: AppSpacing.m),
                              _PlayerAction(
                                tooltip: isPlaying ? 'Pause' : 'Play',
                                background: AppColors.amber,
                                foreground: const Color(0xFF231803),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  ref.read(playerProvider.notifier).togglePlay();
                                },
                                child: EcoCastIcon(
                                  isPlaying
                                      ? EcoCastIconType.pause
                                      : EcoCastIconType.play,
                                  size: 18,
                                  color: const Color(0xFF231803),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xsPlus),
                              _PlayerAction(
                                tooltip: 'Close player',
                                background: AppColors.surfaceSoft,
                                foreground: AppColors.textSecondary,
                                onTap: onClose,
                                child: EcoCastIcon(
                                  EcoCastIconType.close,
                                  size: 16,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerAction extends StatelessWidget {
  const _PlayerAction({
    required this.tooltip,
    required this.background,
    required this.foreground,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
