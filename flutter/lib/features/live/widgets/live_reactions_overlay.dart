import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

class Reaction {
  final String emoji;
  final double startX;
  final DateTime createdAt;
  final String id;

  Reaction({
    required this.emoji,
    required this.startX,
    required this.createdAt,
    String? id,
  }) : id = id ?? UniqueKey().toString();
}

class LiveReactionsState {
  final List<Reaction> activeReactions;

  const LiveReactionsState({this.activeReactions = const []});

  LiveReactionsState copyWith({List<Reaction>? activeReactions}) {
    return LiveReactionsState(activeReactions: activeReactions ?? this.activeReactions);
  }
}

class LiveReactionsNotifier extends ValueNotifier<LiveReactionsState> {
  LiveReactionsNotifier() : super(const LiveReactionsState());

  static const List<String> emojis = ['❤️', '😂', '👏', '🔥', '💯', '🎉', '😮', '💪'];

  void addReaction(String emoji) {
    final random = Random();
    final reaction = Reaction(
      emoji: emoji,
      startX: 0.7 + random.nextDouble() * 0.25,
      createdAt: DateTime.now(),
    );
    value = value.copyWith(activeReactions: [...value.activeReactions, reaction]);
    _scheduleCleanup();
  }

  void cleanOld() {
    final cutoff = DateTime.now().subtract(const Duration(milliseconds: 2500));
    final filtered = value.activeReactions.where((r) => r.createdAt.isAfter(cutoff)).toList();
    if (filtered.length != value.activeReactions.length) {
      value = value.copyWith(activeReactions: filtered);
    }
  }

  void _scheduleCleanup() {
    Future.delayed(const Duration(milliseconds: 2600), cleanOld);
  }
}

class LiveReactionsOverlay extends StatefulWidget {
  final LiveReactionsNotifier notifier;

  const LiveReactionsOverlay({super.key, required this.notifier});

  @override
  State<LiveReactionsOverlay> createState() => _LiveReactionsOverlayState();
}

class _LiveReactionsOverlayState extends State<LiveReactionsOverlay>
    with TickerProviderStateMixin {
  final Map<String, AnimationController> _controllers = {};
  final Map<String, Animation<double>> _positionAnimations = {};
  final Map<String, Animation<double>> _opacityAnimations = {};

  @override
  void initState() {
    super.initState();
    widget.notifier.addListener(_onReactionsChanged);
  }

  @override
  void dispose() {
    widget.notifier.removeListener(_onReactionsChanged);
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onReactionsChanged() {
    final state = widget.notifier.value;
    final activeIds = state.activeReactions.map((r) => r.id).toSet();

    for (final id in _controllers.keys.toList()) {
      if (!activeIds.contains(id)) {
        _controllers[id]!.dispose();
        _controllers.remove(id);
        _positionAnimations.remove(id);
        _opacityAnimations.remove(id);
      }
    }

    for (final reaction in state.activeReactions) {
      if (!_controllers.containsKey(reaction.id)) {
        _createAnimation(reaction);
      }
    }

    setState(() {});
  }

  void _createAnimation(Reaction reaction) {
    final controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );

    _positionAnimations[reaction.id] = Tween<double>(
      begin: 0.0,
      end: -200.0,
    ).animate(CurvedAnimation(parent: controller, curve: Curves.easeOut));

    _opacityAnimations[reaction.id] = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(parent: controller, curve: Curves.easeIn));

    _controllers[reaction.id] = controller;
    controller.forward();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LiveReactionsState>(
      valueListenable: widget.notifier,
      builder: (context, state, child) {
        return Positioned.fill(
          child: IgnorePointer(
            child: Stack(
              children: state.activeReactions.map((reaction) {
                final controller = _controllers[reaction.id];
                final positionAnim = _positionAnimations[reaction.id];
                final opacityAnim = _opacityAnimations[reaction.id];

                if (controller == null || positionAnim == null || opacityAnim == null) {
                  return const SizedBox.shrink();
                }

                return AnimatedBuilder(
                  animation: controller,
                  builder: (context, child) {
                    return Positioned(
                      right: MediaQuery.of(context).size.width * (1.0 - reaction.startX),
                      bottom: 80.0 + positionAnim.value.abs(),
                      child: Opacity(
                        opacity: opacityAnim.value,
                        child: Text(
                          reaction.emoji,
                          style: const TextStyle(fontSize: 32),
                        ),
                      ),
                    );
                  },
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }
}

class ReactionBar extends StatefulWidget {
  final LiveReactionsNotifier notifier;

  const ReactionBar({super.key, required this.notifier});

  @override
  State<ReactionBar> createState() => _ReactionBarState();
}

class _ReactionBarState extends State<ReactionBar> {
  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 8,
      bottom: 100,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: LiveReactionsNotifier.emojis.map((emoji) {
          return _ReactionButton(
            emoji: emoji,
            onTap: () => widget.notifier.addReaction(emoji),
          );
        }).toList(),
      ),
    );
  }
}

class _ReactionButton extends StatefulWidget {
  final String emoji;
  final VoidCallback onTap;

  const _ReactionButton({required this.emoji, required this.onTap});

  @override
  State<_ReactionButton> createState() => _ReactionButtonState();
}

class _ReactionButtonState extends State<_ReactionButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.3), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 50),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        _controller.forward(from: 0.0);
        widget.onTap();
      },
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          width: 40,
          height: 40,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: const BoxDecoration(
            color: AppColors.surfaceSubtle,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            widget.emoji,
            style: const TextStyle(fontSize: 20),
          ),
        ),
      ),
    );
  }
}
