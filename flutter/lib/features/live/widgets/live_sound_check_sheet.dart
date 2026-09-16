import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_blur.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../live_data.dart';
import '../live_voice_service.dart';
import 'mic_device_sheet.dart';

/// Opens the sound check — a pre-flight microphone test for hosts.
Future<void> showLiveSoundCheckSheet(
  BuildContext context, {
  required LiveRoom room,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (context) => LiveSoundCheckSheet(room: room),
  );
}

/// Microphone check before (or during) a session.
///
/// The meter is driven by the **real** microphone level reported by the audio
/// transport, not a simulated animation — if the microphone is muted, blocked
/// or not publishing, the meter stays flat and the sheet says so.
class LiveSoundCheckSheet extends ConsumerStatefulWidget {
  const LiveSoundCheckSheet({super.key, required this.room});

  final LiveRoom room;

  @override
  ConsumerState<LiveSoundCheckSheet> createState() =>
      _LiveSoundCheckSheetState();
}

class _LiveSoundCheckSheetState extends ConsumerState<LiveSoundCheckSheet> {
  Timer? _poll;
  double _level = 0;
  double _peak = 0;

  static const int _segments = 22;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(milliseconds: 120), (_) {
      final room = ref.read(liveVoiceProvider.notifier).room;
      final level = room?.localParticipant?.audioLevel ?? 0;
      if (!mounted) return;
      setState(() {
        _level = level.clamp(0.0, 1.0);
        if (_level > _peak) _peak = _level;
      });
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// Plain-language verdict for the current peak level.
  (String, Color) get _verdict {
    if (!_connected) {
      return ('Microphone is not connected yet', AppColors.onImageTertiary);
    }
    if (_peak < 0.02) {
      return ('No sound detected — check your microphone', AppColors.coral);
    }
    if (_peak < 0.18) {
      return ('A little quiet — move closer to the mic', AppColors.amber);
    }
    if (_peak > 0.95) {
      return ('Too loud — you are clipping', AppColors.coral);
    }
    return ('Levels look good', AppColors.ecoLight);
  }

  bool get _connected {
    final voice = ref.read(liveVoiceProvider);
    return voice.status == LiveVoiceStatus.connected && voice.micEnabled;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(liveVoiceProvider);
    final voice = ref.read(liveVoiceProvider);
    final (verdict, verdictColor) = _verdict;
    final label = voice.selectedInputDevice?.label.trim() ?? '';
    final deviceName =
        label.isNotEmpty ? label : 'System default microphone';

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.xxl),
      ),
      child: BackdropFilter(
        filter: AppBlur.blur(AppBlur.nav),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xF20A0A19),
            border: Border(top: BorderSide(color: Color(0x26FFFFFF))),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.s,
                AppSpacing.xl,
                AppSpacing.l,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: AppSpacing.m),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(AppRadius.micro),
                      ),
                    ),
                  ),
                  const Text(
                    'Sound check',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.section,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: AppColors.onImage,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Say a few words in your normal voice — the meter shows '
                    'your live microphone level.',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      color: AppColors.onImageSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.l),

                  // ── Level meter ───────────────────────────────────
                  _LevelMeter(level: _level, peak: _peak, segments: _segments),
                  const SizedBox(height: AppSpacing.s),
                  Row(
                    children: [
                      Icon(
                        verdictColor == AppColors.ecoLight
                            ? Icons.check_circle_rounded
                            : Icons.info_outline_rounded,
                        size: 14,
                        color: verdictColor,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          verdict,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            fontWeight: FontWeight.w700,
                            color: verdictColor,
                          ),
                        ),
                      ),
                      if (_peak > 0)
                        GestureDetector(
                          onTap: () => setState(() => _peak = 0),
                          behavior: HitTestBehavior.opaque,
                          child: const Text(
                            'Reset peak',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.caption,
                              fontWeight: FontWeight.w700,
                              color: AppColors.onImageTertiary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.l),

                  // ── Input device ──────────────────────────────────
                  _InfoRow(
                    icon: Icons.mic_rounded,
                    label: 'Microphone',
                    value: deviceName,
                    actionLabel: 'Change',
                    onAction: () => showMicDeviceSheet(context),
                  ),
                  const SizedBox(height: AppSpacing.s),
                  _InfoRow(
                    icon: Icons.headphones_rounded,
                    label: 'Output',
                    value: 'Use headphones to avoid echo',
                  ),
                  const SizedBox(height: AppSpacing.s),
                  _InfoRow(
                    icon: Icons.volume_off_rounded,
                    label: 'Room',
                    value: 'Quiet space, mic a hand-span away',
                  ),
                  const SizedBox(height: AppSpacing.l),

                  if (!_connected)
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.m),
                      decoration: BoxDecoration(
                        color: AppColors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadius.m),
                        border: Border.all(
                          color: AppColors.amber.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Text(
                        'Your microphone is not publishing yet. Unmute from the '
                        'dock, then run the check again.',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          height: 1.4,
                          color: AppColors.onImageSecondary,
                        ),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.m),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.eco,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(
                        AppSpacing.secondaryButtonHeight,
                      ),
                    ),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented level meter with a peak-hold indicator.
class _LevelMeter extends StatelessWidget {
  const _LevelMeter({
    required this.level,
    required this.peak,
    required this.segments,
  });

  final double level;
  final double peak;
  final int segments;

  @override
  Widget build(BuildContext context) {
    final lit = (level * segments).round();
    final peakIndex = (peak * segments).round().clamp(0, segments - 1);
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          for (var i = 0; i < segments; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 110),
                height: i < lit ? 46 : 22,
                decoration: BoxDecoration(
                  color: i < lit ? _colorFor(i) : const Color(0x1FFFFFFF),
                  borderRadius: BorderRadius.circular(AppRadius.micro),
                  border: i == peakIndex && peak > 0
                      ? Border.all(color: AppColors.onImage, width: 1.2)
                      : null,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Green through most of the range, amber near the top, red at the ceiling.
  Color _colorFor(int index) {
    final ratio = index / segments;
    if (ratio > 0.88) return AppColors.red;
    if (ratio > 0.7) return AppColors.amber;
    return AppColors.eco;
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.onImageTertiary),
        const SizedBox(width: AppSpacing.s),
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w600,
              color: AppColors.onImageTertiary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w600,
              color: AppColors.onImage,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          GestureDetector(
            onTap: onAction,
            behavior: HitTestBehavior.opaque,
            child: Text(
              actionLabel!,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w800,
                color: AppColors.sky,
              ),
            ),
          ),
      ],
    );
  }
}
