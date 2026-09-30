import 'package:flutter/material.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/live_badge.dart';
import '../live_discovery_data.dart';
import 'live_hud_widgets.dart' show formatCompact;

// ═══════════════════════════════════════════════════════════════════
// Unified live room cards — consistent size and style.
//
// Both variants share identical visual language:
//   • Solid dark surface background (#16213E)
//   • 8px border radius
//   • 12px internal padding
//   • 40×40px host avatar with green mic badge
//   • Same text sizes, weights, and colors
//   • Same meta row layout
//
// Variants:
//   • [LiveRoomCard] — horizontal scroll card (fixed width)
//   • [LiveRoomGridCard] — 2-column grid card (fills available width)
// ═══════════════════════════════════════════════════════════════════

const Color _cardBg = AppColors.surface;
const Color _cardBgTrending = Color(0xFF2A2412);

// ─── Shared builders ─────────────────────────────────────────────

Widget _buildCardHeader(DiscoveryRoom room) {
  return Row(
    children: [
      Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFE63946), width: 1.5),
            ),
            child: Avatar(photoId: room.host.avatar, size: 40),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFE63946),
              ),
              child: const Icon(Icons.mic_rounded, color: Colors.white, size: 9),
            ),
          ),
        ],
      ),
      const Spacer(),
      const LiveBadge(),
    ],
  );
}

Widget _buildCardTitle(DiscoveryRoom room) {
  return Text(
    room.title,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: Colors.white,
      height: 1.3,
    ),
  );
}

Widget _buildCardHost(DiscoveryRoom room) {
  return Row(
    children: [
      Flexible(
        child: Text(
          room.host.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 12,
            fontWeight: FontWeight.w400,
            color: AppColors.textSecondary,
          ),
        ),
      ),
      if (room.isVerified) ...[
        const SizedBox(width: 3),
        const Icon(Icons.verified_rounded, size: 12, color: Color(0xFFE63946)),
      ],
    ],
  );
}

Widget _buildCardMeta(DiscoveryRoom room) {
  return Row(
    children: [
      const Icon(Icons.people_outline_rounded, size: 12, color: AppColors.textTertiary),
      const SizedBox(width: 3),
      Text(
        formatCompact(room.listeners),
        style: const TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: AppColors.textTertiary,
        ),
      ),
      const Spacer(),
      const Icon(Icons.schedule_rounded, size: 12, color: AppColors.textTertiary),
      const SizedBox(width: 3),
      Text(
        room.duration,
        style: const TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: AppColors.textTertiary,
        ),
      ),
    ],
  );
}

// ─── Cover image ─────────────────────────────────────────────────

class _RoomCover extends StatelessWidget {
  const _RoomCover({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            color: AppColors.surfaceSubtle,
            child: const Center(
              child: Icon(Icons.live_tv_rounded, color: AppColors.textDim, size: 24),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Card metrics — shared constants for consistent sizing across
// horizontal and grid layouts.
// ═══════════════════════════════════════════════════════════════════

abstract final class LiveRoomCardMetrics {
  static const double width = 160;
  static const double height = 240;
  static const double padding = 12;
  static const double radius = 8;
}

// ═══════════════════════════════════════════════════════════════════
// Horizontal-scroll room card
// ═══════════════════════════════════════════════════════════════════

class LiveRoomCard extends StatefulWidget {
  const LiveRoomCard({
    super.key,
    required this.room,
    required this.onTap,
    this.width = 160,
  });

  final DiscoveryRoom room;
  final VoidCallback onTap;
  final double width;

  @override
  State<LiveRoomCard> createState() => _LiveRoomCardState();
}

class _LiveRoomCardState extends State<LiveRoomCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: AppAnimations.press,
        child: Container(
          width: widget.width,
          decoration: BoxDecoration(
            color: room.isTrending ? _cardBgTrending : _cardBg,
            borderRadius: BorderRadius.circular(AppRadius.s),
          ),
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (room.coverUrl?.isNotEmpty == true) ...[
                _RoomCover(url: room.coverUrl!),
                const SizedBox(height: AppSpacing.s),
              ],
              _buildCardHeader(room),
              const SizedBox(height: AppSpacing.s),
              _buildCardTitle(room),
              const SizedBox(height: 4),
              _buildCardHost(room),
              const SizedBox(height: AppSpacing.s),
              _buildCardMeta(room),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Grid room card — 2-column layout
// ═══════════════════════════════════════════════════════════════════

class LiveRoomGridCard extends StatefulWidget {
  const LiveRoomGridCard({
    super.key,
    required this.room,
    required this.onTap,
  });

  final DiscoveryRoom room;
  final VoidCallback onTap;

  @override
  State<LiveRoomGridCard> createState() => _LiveRoomGridCardState();
}

class _LiveRoomGridCardState extends State<LiveRoomGridCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: AppAnimations.press,
        child: Container(
          decoration: BoxDecoration(
            color: room.isTrending ? _cardBgTrending : _cardBg,
            borderRadius: BorderRadius.circular(AppRadius.s),
          ),
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (room.coverUrl?.isNotEmpty == true) ...[
                _RoomCover(url: room.coverUrl!),
                const SizedBox(height: AppSpacing.s),
              ],
              _buildCardHeader(room),
              const SizedBox(height: AppSpacing.s),
              _buildCardTitle(room),
              const SizedBox(height: 4),
              _buildCardHost(room),
              const Spacer(),
              _buildCardMeta(room),
            ],
          ),
        ),
      ),
    );
  }
}
