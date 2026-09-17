import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../animations/app_animations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../../repositories/follow_repository.dart';
import 'ecocast_icon.dart';

/// Reusable EcoCast follow control.
///
/// Pass [userId] when the button should own its real Supabase follow state.
/// The legacy [following]/[onPressed] mode remains available for callers that
/// already manage their own state.
class FollowButton extends ConsumerStatefulWidget {
  const FollowButton({
    super.key,
    this.following,
    this.onPressed,
    this.userId,
    this.onChanged,
    this.compact = false,
  }) : assert(
          userId != null || (following != null && onPressed != null),
          'Provide userId for a real follow button or following + onPressed.',
        );

  final bool? following;
  final VoidCallback? onPressed;
  final String? userId;
  final ValueChanged<bool>? onChanged;
  final bool compact;

  @override
  ConsumerState<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends ConsumerState<FollowButton> {
  bool? _following;
  bool _busy = false;

  bool get _managed => widget.userId != null;
  bool get _value => _managed ? (_following ?? false) : widget.following!;

  @override
  void initState() {
    super.initState();
    if (_managed) _load();
  }

  @override
  void didUpdateWidget(covariant FollowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.userId != oldWidget.userId && _managed) _load();
  }

  Future<void> _load() async {
    final userId = widget.userId;
    if (userId == null) return;
    try {
      final value = await ref.read(followRepositoryProvider).isFollowingUser(userId);
      if (mounted) setState(() => _following = value);
    } catch (_) {
      if (mounted) setState(() => _following = false);
    }
  }

  Future<void> _toggleReal() async {
    final userId = widget.userId;
    if (userId == null || _busy) return;

    final next = !_value;
    setState(() {
      _following = next;
      _busy = true;
    });
    try {
      final repo = ref.read(followRepositoryProvider);
      if (next) {
        await repo.followUser(userId);
      } else {
        await repo.unfollowUser(userId);
      }
      widget.onChanged?.call(next);
    } catch (_) {
      if (mounted) {
        setState(() => _following = !next);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update follow status. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final following = _value;
    final label = following ? 'Following' : 'Follow';
    final foreground = following
        ? AppColors.textSecondary
        : const Color(0xFF231803);
    final height = widget.compact ? 38.0 : 44.0;
    final minWidth = widget.compact ? 78.0 : 88.0;

    return Semantics(
      label: following ? 'Unfollow' : 'Follow',
      button: true,
      enabled: !_busy,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _busy
              ? null
              : (_managed ? _toggleReal : widget.onPressed),
          borderRadius: BorderRadius.circular(AppRadius.button),
          child: AnimatedContainer(
            duration: AppAnimations.toggle,
            curve: Curves.easeOutCubic,
            constraints: BoxConstraints(minHeight: height, minWidth: minWidth),
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact ? AppSpacing.m : AppSpacing.l,
            ),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: following ? AppColors.surfaceSoft : AppColors.amber,
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: Border.all(
                color: following ? AppColors.border : Colors.transparent,
              ),
            ),
            child: AnimatedSwitcher(
              duration: AppAnimations.toggle,
              child: _busy
                  ? SizedBox(
                      key: const ValueKey('busy'),
                      width: widget.compact ? 15 : 17,
                      height: widget.compact ? 15 : 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: foreground,
                      ),
                    )
                  : Row(
                      key: ValueKey(following),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (following) ...[
                          EcoCastIcon(
                            EcoCastIconType.check,
                            size: 15,
                            color: foreground,
                          ),
                          const SizedBox(width: AppSpacing.xsPlus),
                        ],
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            fontWeight: FontWeight.w700,
                            color: foreground,
                          ),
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
