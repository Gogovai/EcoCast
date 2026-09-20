import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';

/// A pickable playback output.
@immutable
class CastDevice {
  const CastDevice({
    required this.id,
    required this.name,
    required this.icon,
    this.detail,
    this.available = true,
  });

  final String id;
  final String name;
  final IconData icon;
  final String? detail;
  final bool available;
}

/// Output devices offered by the player's Cast button.
///
/// Podbean 2025 exposes AirPlay (iOS) and Chromecast (Android) from the
/// player, plus the platform's own output routes. EcoCast has no cast plugin
/// wired up, so the sheet is an honest device picker: this device is always
/// selectable, and the wireless sinks are listed with their availability
/// state rather than pretending to connect.
List<CastDevice> defaultCastDevices() => const [
      CastDevice(
        id: 'this-device',
        name: 'This phone',
        icon: Icons.smartphone_rounded,
        detail: 'Speaker',
      ),
      CastDevice(
        id: 'airplay',
        name: 'AirPlay',
        icon: Icons.airplay_rounded,
        detail: 'No AirPlay device found',
        available: false,
      ),
      CastDevice(
        id: 'chromecast',
        name: 'Chromecast',
        icon: Icons.cast_rounded,
        detail: 'No Chromecast device found',
        available: false,
      ),
      CastDevice(
        id: 'bluetooth',
        name: 'Bluetooth',
        icon: Icons.bluetooth_audio_rounded,
        detail: 'Pair a speaker in system settings',
        available: false,
      ),
    ];

/// Opens the output picker. [selectedId] marks the current route; [onSelect]
/// is called with the chosen device when it is available.
Future<void> showCastSheet(
  BuildContext context, {
  String selectedId = 'this-device',
  List<CastDevice>? devices,
  ValueChanged<CastDevice>? onSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => _CastSheet(
      devices: devices ?? defaultCastDevices(),
      selectedId: selectedId,
      onSelect: onSelect,
    ),
  );
}

class _CastSheet extends StatelessWidget {
  const _CastSheet({
    required this.devices,
    required this.selectedId,
    this.onSelect,
  });

  final List<CastDevice> devices;
  final String selectedId;
  final ValueChanged<CastDevice>? onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.group),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSpacing.s),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.l),
              child: Row(
                children: [
                  Icon(Icons.cast_connected_rounded,
                      size: 18, color: AppColors.textSecondary),
                  SizedBox(width: AppSpacing.s),
                  Text(
                    'Play on',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleM,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            for (final device in devices)
              _DeviceRow(
                device: device,
                selected: device.id == selectedId,
                onTap: device.available
                    ? () {
                        Navigator.of(context).pop();
                        onSelect?.call(device);
                        if (onSelect == null) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text('Playing on ${device.name}'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                        }
                      }
                    : () {
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                '${device.name} is not available right now.',
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                      },
              ),
            const SizedBox(height: AppSpacing.l),
          ],
        ),
      ),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.device,
    required this.selected,
    required this.onTap,
  });

  final CastDevice device;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = device.available
        ? AppColors.textPrimary
        : AppColors.textTertiary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.l,
          vertical: AppSpacing.m,
        ),
        child: Row(
          children: [
            Icon(device.icon, size: 22, color: color),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  if (device.detail != null)
                    Text(
                      device.detail!,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        color: AppColors.textTertiary,
                      ),
                    ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_rounded,
                  size: 20, color: AppColors.amber),
          ],
        ),
      ),
    );
  }
}
