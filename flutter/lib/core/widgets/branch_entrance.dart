import 'package:flutter/material.dart';

import '../animations/app_animations.dart';
import 'shell_scope.dart';

/// Hero-style entrance played every time a shell tab becomes active.
///
/// Mirrors the React screen-transition feel: the incoming tab fades in and
/// rises into place with the spring curve (`cubic-bezier(0.34,1.2,0.64,1)`).
/// Inactive tabs sit at opacity 0 so switching back replays the entrance
/// without the IndexedStack losing per-tab state.
class BranchEntrance extends StatefulWidget {
  const BranchEntrance({super.key, required this.index, required this.child});

  /// Index of this branch within the shell (0 = Home … 4 = Profile).
  final int index;

  final Widget child;

  @override
  State<BranchEntrance> createState() => _BranchEntranceState();
}

class _BranchEntranceState extends State<BranchEntrance>
    with SingleTickerProviderStateMixin {
  static const Duration _entrance = Duration(milliseconds: 380);

  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _entrance);

    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _offset = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: AppAnimations.springOut));

    // Play the entrance immediately when this branch is the initial tab
    // (including deep links that land directly on a non-Home tab).
    if (_isActive) _controller.forward();
  }

  bool get _isActive {
    final scope = context.getInheritedWidgetOfExactType<ShellScope>();
    return scope != null && scope.currentIndex == widget.index;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = ShellScope.of(context).currentIndex == widget.index;

    if (active) {
      if (!_controller.isAnimating && _controller.value == 0) {
        _controller.forward();
      }
    } else if (_controller.value > 0) {
      // Hide the outgoing tab so re-activation replays the entrance.
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _offset, child: widget.child),
    );
  }
}
