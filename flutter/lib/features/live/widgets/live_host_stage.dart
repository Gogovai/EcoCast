import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../home/home_data.dart';
import 'live_room_hud.dart';

/// The centered host stage section — the visual focus of the upper-middle
/// portion of the live room. Shows a large circular host avatar with a
/// speaking ring, the host name, and a "Host" role label.
///
/// Matches the reference layout where the host occupies the visual center
/// with a prominent avatar (~100px) and clear identification.
class LiveHostStageSection extends StatelessWidget {
  const LiveHostStageSection({
    super.key,
    required this.host,
    required this.speaking,
    required this.micActive,
  });

  /// The room's host creator data.
  final Creator host;

  /// Whether the host is currently speaking (real LiveKit state).
  final bool speaking;

  /// Whether the host's microphone is active.
  final bool micActive;

  static const double _avatarSize = 100;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Large centered host avatar with speaking ring ──────
            LiveHostAvatar(
              host: host,
              size: _avatarSize,
              speaking: speaking,
              micGlow: micActive,
            ),
            const SizedBox(height: AppSpacing.s),

            // ── Host name (truncated) ─────────────────────────────
            SizedBox(
              width: 160,
              child: Text(
                host.name,
                textAlign: TextAlign.center,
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
            const SizedBox(height: 4),

            // ── "Host" role label ─────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(AppRadius.xs),
                border: Border.all(
                  color: AppColors.eco.withValues(alpha: 0.4),
                ),
              ),
              child: const Text(
                'Host',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w800,
                  letterSpacing: AppTypography.trackingWide,
                  color: AppColors.ecoLight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
