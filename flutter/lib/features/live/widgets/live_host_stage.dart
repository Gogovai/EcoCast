import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../home/home_data.dart';
import 'live_room_hud.dart';

/// Podbean-style centered host stage — large circular avatar (~110px)
/// with yellow "HOST" badge at top-left, green mic badge at bottom-right,
/// host name below, and a "Host" pill label.
///
/// Matches the Podbean reference layout (image-1.png) where the host
/// occupies the visual center with a prominent avatar, yellow HOST badge
/// overlaid at top-left, and clear identification.
class LiveHostStageSection extends StatelessWidget {
  const LiveHostStageSection({
    super.key,
    required this.host,
    required this.speaking,
    required this.micActive,
  });

  final Creator host;
  final bool speaking;
  final bool micActive;

  static const double _avatarSize = 110;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Large centered host avatar with badges ──────────
            SizedBox(
              width: _avatarSize + 16,
              height: _avatarSize + 16,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // Speaking glow ring
                  if (speaking)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.eco.withValues(alpha: 0.35),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Circular avatar with border
                  Container(
                    width: _avatarSize,
                    height: _avatarSize,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: speaking
                            ? AppColors.eco
                            : Colors.white.withValues(alpha: 0.2),
                        width: speaking ? 3 : 2,
                      ),
                    ),
                    child: LiveHostAvatar(
                      host: host,
                      size: _avatarSize,
                      speaking: speaking,
                      micGlow: micActive,
                    ),
                  ),
                  // ── Yellow "HOST" badge (top-left, Podbean style) ──
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B),
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: const Text(
                        'HOST',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  // ── Mic badge (bottom-right) ──────────────────
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: micActive
                            ? AppColors.eco.withValues(alpha: 0.9)
                            : AppColors.coral.withValues(alpha: 0.9),
                        border: Border.all(
                          color: const Color(0xFF15151A),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        micActive ? Icons.mic_rounded : Icons.mic_off_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s),

            // ── Host name (truncated) ─────────────────────────────
            SizedBox(
              width: 180,
              child: Text(
                host.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onImage,
                ),
              ),
            ),
            const SizedBox(height: 4),

            // ── "Host" role label ─────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
