import 'skeleton.dart';
import '../config/supabase_config.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/follow_repository.dart';
import '../animations/app_animations.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

class FollowButton extends ConsumerStatefulWidget {
  const FollowButton({
    super.key,
    this.following,
    this.onPressed,
    this.userId,
    this.podcastId,
    this.onChanged,
    this.compact = false,
  }) : assert(
         userId != null ||
             podcastId != null ||
             (following != null && onPressed != null),
       ),
       assert(userId == null || podcastId == null);
  final bool? following;
  final VoidCallback? onPressed;
  final String? userId;
  final int? podcastId;
  final ValueChanged<bool>? onChanged;
  final bool compact;
  @override
  ConsumerState<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends ConsumerState<FollowButton> {
  int _loadGeneration = 0;
  bool? _following;
  bool _loadFailed = false;
  bool _busy = false;
  StreamSubscription<bool>? _statusSubscription;

  int? get _adapterPodcastId {
    final id = widget.userId;
    return id != null && id.startsWith('podcast:')
        ? int.tryParse(id.substring(8))
        : null;
  }

  bool get _managed => widget.userId != null || widget.podcastId != null;
  bool get _value => _managed ? (_following ?? false) : widget.following!;

  @override
  void initState() {
    super.initState();
    if (_managed) _load();
  }

  @override
  void didUpdateWidget(covariant FollowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.userId != oldWidget.userId ||
        widget.podcastId != oldWidget.podcastId) {
      _statusSubscription?.cancel();
      _statusSubscription = null;
      _following = null;
      _loadGeneration++;
      if (_managed) _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    _loadFailed = false;
    final repo = ref.read(followRepositoryProvider);
    try {
      final adapterId = _adapterPodcastId;
      final value = adapterId != null
          ? await repo.isFollowing(adapterId)
          : widget.userId != null
          ? await repo.isFollowingUser(widget.userId!)
          : await repo.isFollowing(widget.podcastId!);
      if (!mounted || generation != _loadGeneration || _busy) return;
      setState(() => _following = value);
      if (widget.userId != null && adapterId == null)
        _statusSubscription = repo.followStatusStream(widget.userId!).listen((
          value,
        ) {
          if (mounted && !_busy && generation == _loadGeneration)
            setState(() => _following = value);
        });
    } catch (_) {
      if (mounted && generation == _loadGeneration && !_busy)
        setState(() => _loadFailed = true);
    }
  }

  Future<void> _toggleReal() async {
    if (_busy) return;
    final next = !_value;
    setState(() {
      _following = next;
      _busy = true;
    });
    try {
      final repo = ref.read(followRepositoryProvider);
      final adapterId = _adapterPodcastId;
      if (adapterId != null) {
        next ? await repo.follow(adapterId) : await repo.unfollow(adapterId);
      } else if (widget.userId != null) {
        next
            ? await repo.followUser(widget.userId!)
            : await repo.unfollowUser(widget.userId!);
      } else {
        next
            ? await repo.follow(widget.podcastId!)
            : await repo.unfollow(widget.podcastId!);
      }
      if (mounted) ref.invalidate(followRevisionProvider);
      widget.onChanged?.call(next);
    } catch (_) {
      if (mounted) {
        setState(() => _following = !next);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update follow status. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _statusSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.userId != null &&
        widget.userId ==
            SupabaseConfig.tryResolveClient()?.auth.currentUser?.id) {
      return const SizedBox.shrink();
    }
    if (_managed)
      ref.listen(followRevisionProvider, (_, _) {
        if (!_busy) {
          _statusSubscription?.cancel();
          _load();
        }
      });
    final following = _value;
    final height = widget.compact ? 38.0 : 44.0;
    final minWidth = widget.compact ? 78.0 : 88.0;
    if (_managed && _loadFailed) {
      return TextButton(
        onPressed: () {
          setState(() => _loadFailed = false);
          _load();
        },
        child: const Text('Retry'),
      );
    }
    if (_managed && _following == null) {
      return SkeletonBlock(
        width: minWidth,
        height: height,
        radius: AppRadius.button,
      );
    }
    final foreground = following
        ? AppColors.evergreenBright
        : AppColors.background;
    return Semantics(
      label: following ? 'Unfollow' : 'Follow',
      button: true,
      enabled: !_busy,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _busy || (_managed && _following == null)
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
              color: following ? Colors.transparent : AppColors.evergreen,
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: Border.all(color: AppColors.evergreenBright),
            ),
            child: AnimatedSwitcher(
              duration: AppAnimations.toggle,
              child: _busy
                  ? SizedBox(
                      key: const ValueKey('busy'),
                      width: 16,
                      height: 16,
                      child: SkeletonBusy(),
                    )
                  : Row(
                      key: ValueKey(following),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          following ? 'Unfollow' : 'Follow',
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
