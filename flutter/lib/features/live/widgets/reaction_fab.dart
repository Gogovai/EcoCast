import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../live_reaction.dart';
import '../live_reaction_provider.dart';

/// Floating heart-reaction control for the live room.
///
/// Deliberately OUTSIDE the bottom interaction row (Comment → Raise Hand →
/// Mic → Gift): it floats on the right edge, vertically beside the composer,
/// Podbean/TikTok-live style. Each tap sends exactly one heart through the
/// existing [liveReactionProvider] (server-authoritative `send_live_reaction`
/// RPC) and spawns a floating heart — no new backend path.
class LiveReactionFloatingButton extends ConsumerStatefulWidget {
  const LiveReactionFloatingButton({super.key, required this.roomId});

  final int roomId;

  @override
  ConsumerState<LiveReactionFloatingButton> createState() =>
      _LiveReactionFloatingButtonState();
}

class _LiveReactionFloatingButtonState
    extends ConsumerState<LiveReactionFloatingButton> {
  bool _pressed = false;

  void _tap() {
    HapticFeedback.selectionClick();
    ref.read(liveReactionProvider.notifier).send(ReactionType.heart);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Send a heart reaction',
      button: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          _tap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: _pressed ? 0.82 : 1,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _pressed
                  ? AppColors.coralHot.withValues(alpha: 0.28)
                  : AppColors.coral.withValues(alpha: 0.16),
              border: Border.all(
                color: AppColors.coral.withValues(alpha: 0.45),
              ),
            ),
            child: Icon(
              Icons.favorite_rounded,
              size: 21,
              color: _pressed ? AppColors.coralHot : AppColors.coral,
            ),
          ),
        ),
      ),
    );
  }
}
