import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../repositories/gift_repository.dart';
import '../gift_data.dart';
import 'gift_animation_overlay.dart';

/// Subscribes to the room-wide gift stream so every listener/host sees gifts
/// as they arrive, not only the person who pressed Send.
class GiftRoomEventLayer extends ConsumerStatefulWidget {
  const GiftRoomEventLayer({super.key, required this.roomId});
  final int roomId;

  @override
  ConsumerState<GiftRoomEventLayer> createState() => _GiftRoomEventLayerState();
}

class _GiftRoomEventLayerState extends ConsumerState<GiftRoomEventLayer> {
  StreamSubscription<List<GiftEvent>>? _subscription;
  final Set<String> _seen = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final repository = ref.read(giftRepositoryProvider);
      _subscription = repository.giftStream(widget.roomId).listen(_onEvents);
    });
  }

  void _onEvents(List<GiftEvent> events) {
    for (final event in events) {
      if (!_seen.add(event.id)) continue;
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showGiftAnimation(context, event: event);
      });
    }
    // Keep memory bounded during long sessions.
    if (_seen.length > 200) {
      _seen.removeAll(_seen.take(100));
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
