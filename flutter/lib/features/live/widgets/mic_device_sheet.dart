import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../live_voice_service.dart';

/// Opens the microphone picker for the current voice room. Lists every mic
/// connected to the device; selecting one re-publishes the local track on
/// that device immediately (desktop platforms). On platforms without device
/// enumeration (most mobile/web setups) the OS default microphone is used
/// and the sheet explains that.
Future<void> showMicDeviceSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _MicDeviceSheet(),
  );
}

class _MicDeviceSheet extends ConsumerWidget {
  const _MicDeviceSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = ref.watch(liveVoiceProvider);
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;
    final devices = voice.inputDevices;
    final selected = voice.selectedInputDevice;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xl),
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.s,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(AppRadius.micro),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.m),
              Row(
                children: [
                  const Icon(
                    Icons.mic_rounded,
                    size: 20,
                    color: AppColors.ecoLight,
                  ),
                  const SizedBox(width: AppSpacing.s),
                  Expanded(
                    child: Text(
                      'Microphone',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.titleS,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                devices.isEmpty
                    ? 'Your device routes audio through its default microphone, which is active now.'
                    : 'Choose which microphone is heard in this room.',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              if (devices.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.m),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(AppRadius.m),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Text(
                    voice.micEnabled
                        ? 'Mic is live on the default device.'
                        : 'Mic is off — unmute to start speaking.',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                )
              else
                for (final device in devices)
                  _buildDeviceTile(
                    context,
                    ref,
                    device,
                    isSelected: device.deviceId == selected?.deviceId,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
              const SizedBox(height: AppSpacing.m),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: ref.read(liveVoiceProvider.notifier).reduceDistantVoices,
                onChanged: voice.canPublish
                    ? (enabled) => ref
                        .read(liveVoiceProvider.notifier)
                        .setReduceDistantVoices(enabled)
                    : null,
                title: const Text(
                  'Reduce distant voices',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'Limits automatic amplification of distant speech. '
                  'Keep the mic close and use headphones for best clarity. '
                  'Other voices may still be audible.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceTile(
    BuildContext context,
    WidgetRef ref,
    MediaDevice device, {
    required bool isSelected,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return GestureDetector(
      onTap: () {
        ref.read(liveVoiceProvider.notifier).selectInputDevice(device);
        Navigator.of(context).pop();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: AppSpacing.s),
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.ecoLight.withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: isSelected
                ? AppColors.ecoLight.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Icon(
              isSelected ? Icons.mic_rounded : Icons.mic_none_rounded,
              size: 20,
              color: isSelected ? AppColors.ecoLight : textSecondary,
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Text(
                _label(device),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? AppColors.ecoLight : textPrimary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Icon(
              isSelected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 20,
              color: isSelected ? AppColors.ecoLight : textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  /// A readable name: the device label when present, else a generic one
  /// based on its id (labels can be empty until permission is granted on
  /// some platforms).
  static String _label(MediaDevice device) {
    final label = device.label.trim();
    if (label.isNotEmpty) return label;
    final id = device.deviceId;
    return id.length >= 8 ? 'Microphone ·${id.substring(id.length - 4)}' : 'Microphone';
  }
}
