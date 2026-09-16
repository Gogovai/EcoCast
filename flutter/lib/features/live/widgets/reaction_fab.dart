import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../live_reaction.dart';
import '../live_reaction_provider.dart';

/// Podbean-style reaction button for the live room.
///
/// Positioned beside the host stage. Tapping sends a heart immediately;
/// long-pressing opens the expanded heart / love / thumbs-up tray.
class LiveReactionFloatingButton extends ConsumerStatefulWidget {
  const LiveReactionFloatingButton({super.key, required this.roomId});

  final int roomId;

  @override
  ConsumerState<LiveReactionFloatingButton> createState() =>
      _LiveReactionFloatingButtonState();
}

class _LiveReactionFloatingButtonState
    extends ConsumerState<LiveReactionFloatingButton>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  bool _pressed = false;
  late final AnimationController _expandController;
  late final Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _expandAnimation = CurvedAnimation(
      parent: _expandController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    HapticFeedback.lightImpact();
    setState(() {
      _expanded = !_expanded;
    });
    if (_expanded) {
      _expandController.forward();
    } else {
      _expandController.reverse();
    }
  }

  void _send(ReactionType type) {
    HapticFeedback.selectionClick();
    ref.read(liveReactionProvider.notifier).send(type);
    if (_expanded) {
      setState(() => _expanded = false);
      _expandController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final heartIcon = ReactionType.heart.icon.material;
    final loveIcon = ReactionType.love.icon.material;
    final thumbsUpIcon = ReactionType.thumbsUp.icon.material;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // ── Expanded reaction tray ──────────────────────────────
        AnimatedBuilder(
          animation: _expandAnimation,
          builder: (context, child) {
            return Opacity(
              opacity: _expandAnimation.value,
              child: Transform.scale(
                scale: 0.5 + (_expandAnimation.value * 0.5),
                alignment: Alignment.bottomRight,
                child: child,
              ),
            );
          },
          child: _expanded
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ReactionOption(
                        iconData: heartIcon,
                        color: ReactionType.heart.color,
                        label: ReactionType.heart.label,
                        onTap: () => _send(ReactionType.heart),
                      ),
                      const SizedBox(width: 8),
                      _ReactionOption(
                        iconData: loveIcon,
                        color: ReactionType.love.color,
                        label: ReactionType.love.label,
                        onTap: () => _send(ReactionType.love),
                      ),
                      const SizedBox(width: 8),
                      _ReactionOption(
                        iconData: thumbsUpIcon,
                        color: ReactionType.thumbsUp.color,
                        label: ReactionType.thumbsUp.label,
                        onTap: () => _send(ReactionType.thumbsUp),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),

        // ── Main reaction button ────────────────────────────────
        Semantics(
          label: 'Reactions',
          button: true,
          child: GestureDetector(
            onTap: () => _send(ReactionType.heart),
            onLongPress: _toggleExpanded,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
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
                  color: _expanded
                      ? AppColors.eco.withValues(alpha: 0.28)
                      : _pressed
                      ? AppColors.coralHot.withValues(alpha: 0.28)
                      : AppColors.coral.withValues(alpha: 0.16),
                  border: Border.all(
                    color: _expanded
                        ? AppColors.eco.withValues(alpha: 0.6)
                        : AppColors.coral.withValues(alpha: 0.45),
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  child: Icon(
                    _expanded ? Icons.close_rounded : Icons.favorite_rounded,
                    key: ValueKey(_expanded),
                    size: 21,
                    color: _expanded
                        ? AppColors.eco
                        : _pressed
                        ? AppColors.coralHot
                        : AppColors.coral,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Individual reaction option in the expanded tray.
class _ReactionOption extends StatefulWidget {
  const _ReactionOption({
    required this.iconData,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData iconData;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  State<_ReactionOption> createState() => _ReactionOptionState();
}

class _ReactionOptionState extends State<_ReactionOption> {
  bool _tapped = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label,
      button: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _tapped = true),
        onTapUp: (_) {
          setState(() => _tapped = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _tapped = false),
        child: AnimatedScale(
          scale: _tapped ? 1.3 : 1,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withValues(alpha: 0.18),
              border: Border.all(color: widget.color.withValues(alpha: 0.5)),
            ),
            child: Icon(widget.iconData, size: 20, color: widget.color),
          ),
        ),
      ),
    );
  }
}

/// Top-level function to show the reaction picker from the HUD.
///
/// Used by the HUD's reaction button in the top-right area.
void showReactionPicker(BuildContext context, int roomId) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) => _ReactionPickerSheet(roomId: roomId),
  );
}

/// Podbean-style reaction picker sheet at the bottom.
class _ReactionPickerSheet extends ConsumerWidget {
  const _ReactionPickerSheet({required this.roomId});

  final int roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.darkCard,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _SheetReactionButton(
              iconData: ReactionType.heart.icon.material,
              color: ReactionType.heart.color,
              label: ReactionType.heart.label,
              onTap: () {
                ref
                    .read(liveReactionProvider.notifier)
                    .send(ReactionType.heart);
                Navigator.of(context).pop();
              },
            ),
            _SheetReactionButton(
              iconData: ReactionType.love.icon.material,
              color: ReactionType.love.color,
              label: ReactionType.love.label,
              onTap: () {
                ref.read(liveReactionProvider.notifier).send(ReactionType.love);
                Navigator.of(context).pop();
              },
            ),
            _SheetReactionButton(
              iconData: ReactionType.thumbsUp.icon.material,
              color: ReactionType.thumbsUp.color,
              label: ReactionType.thumbsUp.label,
              onTap: () {
                ref
                    .read(liveReactionProvider.notifier)
                    .send(ReactionType.thumbsUp);
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Reaction button inside the picker sheet.
class _SheetReactionButton extends StatefulWidget {
  const _SheetReactionButton({
    required this.iconData,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData iconData;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  State<_SheetReactionButton> createState() => _SheetReactionButtonState();
}

class _SheetReactionButtonState extends State<_SheetReactionButton> {
  bool _tapped = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _tapped = true),
      onTapUp: (_) {
        setState(() => _tapped = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _tapped = false),
      child: AnimatedScale(
        scale: _tapped ? 1.25 : 1,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: 0.2),
                border: Border.all(color: widget.color.withValues(alpha: 0.5)),
              ),
              child: Icon(widget.iconData, size: 28, color: widget.color),
            ),
            const SizedBox(height: 6),
            Text(
              widget.label,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                color: AppColors.onImageSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
