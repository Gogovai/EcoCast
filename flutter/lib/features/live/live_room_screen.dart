import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_repository.dart';
import 'gift_provider.dart';
import 'live_data.dart';
import 'live_host_provider.dart';
import 'live_reaction_provider.dart';
import 'live_recorder.dart';
import 'live_stage_provider.dart';
import 'live_voice_service.dart';
import 'widgets/gift_animation_overlay.dart';
import 'widgets/podbean_live_room_layout.dart';

class LiveRoomRouteArgs {
  const LiveRoomRouteArgs({required this.room, this.isHost = false});
  final LiveRoom room;
  final bool isHost;
}

class LiveRoomDeepLinkArgs {
  const LiveRoomDeepLinkArgs({required this.roomId, this.isHost = false});
  final int roomId;
  final bool isHost;
}

/// Live-room state shell. The visual layer is delegated to
/// [PodbeanLiveRoomLayout], while room-scoped realtime providers are started
/// only after the listener/host has entered the room.
class LiveRoomScreen extends ConsumerStatefulWidget {
  const LiveRoomScreen({super.key, this.room, this.isHost = false, this.roomId});
  final LiveRoom? room;
  final bool isHost;
  final int? roomId;

  @override
  ConsumerState<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends ConsumerState<LiveRoomScreen> {
  LiveRoom? _resolvedRoom;
  bool _resolving = true;
  bool _failed = false;
  bool _joined = false;
  bool _roomEnded = false;
  bool _effectiveIsHost = false;
  Timer? _heartbeat;
  late final LiveVoiceNotifier _voice;
  late final LiveRepository _repo;

  LiveRoom? get _room => widget.room ?? _resolvedRoom;

  @override
  void initState() {
    super.initState();
    _effectiveIsHost = widget.isHost;
    _voice = ref.read(liveVoiceProvider.notifier);
    _repo = ref.read(liveRepositoryProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolveAndEnter());
  }

  Future<void> _resolveAndEnter() async {
    try {
      var room = widget.room;
      if (room == null && widget.roomId != null) {
        room = await _repo.getLiveRoom(widget.roomId!);
      }
      room ??= await _repo.getActiveHostedRoom();
      if (room == null || room.id == 0) {
        if (mounted) setState(() { _failed = true; _resolving = false; });
        return;
      }

      if (!_effectiveIsHost) {
        final user = ref.read(currentUserProvider);
        final ownerId = await _repo.hostUserId(room.id);
        _effectiveIsHost = user != null && ownerId == user.id;
      }

      if (!mounted) return;
      setState(() {
        _resolvedRoom = room;
        _resolving = false;
      });

      if (_effectiveIsHost) {
        await _repo.heartbeatRoom(room.id);
        _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
          if (!mounted || _roomEnded) return;
          _repo.heartbeatRoom(room.id).catchError((_) {});
        });
      } else {
        await _repo.joinRoom(room.id);
      }

      if (!mounted) return;
      setState(() => _joined = true);

      // Start all room-scoped realtime feeds after membership exists.
      ref.read(liveCommentProvider.notifier).startListening(room.id);
      ref.read(liveReactionProvider.notifier).startListening(room.id);
      ref.read(liveHostProvider.notifier).startListening(room.id);
      _connectVoice(room);
    } catch (e) {
      debugPrint('[live_room] entry failed: $e');
      if (mounted) setState(() { _failed = true; _resolving = false; });
    }
  }

  Future<void> _connectVoice(LiveRoom room) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    try {
      await _voice.connect(room.id, canPublish: _effectiveIsHost, user: user);
      if (_effectiveIsHost && mounted) {
        final voiceRoom = _voice.room;
        if (voiceRoom != null) {
          final ok = await LiveRecorder.instance.start(voiceRoom);
          if (!ok) _toast('Live audio is active, but recording could not be started.');
        }
      }
    } catch (e) {
      debugPrint('[live_room] voice connection failed: $e');
      if (mounted) _toast('Could not connect the live audio session.');
    }
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    final roomId = _room?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try { _voice.disconnect(); } catch (_) {}
      try { ref.read(liveCommentProvider.notifier).stopListening(); } catch (_) {}
      try { ref.read(liveReactionProvider.notifier).stopListening(); } catch (_) {}
      try { ref.read(liveHostProvider.notifier).stopListening(); } catch (_) {}
      if (roomId != null && roomId != 0) _repo.leaveRoom(roomId).catchError((_) {});
    });
    super.dispose();
  }

  Future<void> _handleExitRequest() async {
    if (!_effectiveIsHost) {
      Navigator.of(context).pop();
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF252525),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              title: const Text('Leave live room', style: TextStyle(color: Colors.white)),
              subtitle: const Text('The room stays live for listeners', style: TextStyle(color: Colors.white54)),
              onTap: () => Navigator.pop(context, 'leave'),
            ),
            ListTile(
              title: const Text('End live room', style: TextStyle(color: Color(0xFFFF624E))),
              subtitle: const Text('Ends the session for everyone', style: TextStyle(color: Colors.white54)),
              onTap: () => Navigator.pop(context, 'end'),
            ),
            ListTile(title: const Text('Cancel', style: TextStyle(color: Colors.white70)), onTap: () => Navigator.pop(context)),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'leave') {
      Navigator.of(context).pop();
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF252525),
        title: const Text('End live room?', style: TextStyle(color: Colors.white)),
        content: const Text('The live room will close for every listener.', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('End')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    _roomEnded = true;
    _heartbeat?.cancel();
    if (LiveRecorder.instance.isRecording) {
      final recording = await LiveRecorder.instance.stop();
      if (recording != null) await _uploadRecording(recording.bytes, recording.durationSeconds, recording.mimeType);
    }
    await ref.read(liveHostProvider.notifier).endLive();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _uploadRecording(List<int> bytes, int duration, String mimeType) async {
    try {
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) return;
      final result = await client.functions.invoke(
        'finalize-live-recording',
        body: {
          'room_id': _room?.id ?? widget.roomId,
          'audio': base64Encode(bytes),
          'duration': duration,
          'mime_type': mimeType,
          'markers': LiveRecorder.instance.markers.map((m) => m.toJson()).toList(growable: false),
        },
      );
      debugPrint('[live_room] recording finalization: ${result.data}');
    } catch (e) {
      debugPrint('[live_room] recording finalization failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;

    ref.listen(giftProvider, (previous, next) {
      if (!mounted || !next.showAnimation || next.lastSentGift == null) return;
      showGiftAnimation(context, event: next.lastSentGift!);
      Future.delayed(const Duration(milliseconds: 2500), () {
        if (mounted) ref.read(giftProvider.notifier).dismissAnimation();
      });
    });

    if (room != null) {
      ref.listen(liveRoomStatusProvider(room.id), (previous, next) {
        if (next.value == 'ended' && mounted && !_roomEnded) {
          _roomEnded = true;
          _toast('This live room has ended.');
          Future.delayed(const Duration(milliseconds: 900), () {
            if (mounted) Navigator.of(context).pop();
          });
        }
      });
      ref.listen(liveStageStatusProvider(room.id), (previous, next) {
        if (!mounted || _effectiveIsHost) return;
        final status = next.value?.status;
        if (status == StageStatus.speaker) {
          _voice.setPublishEnabled(true);
        } else if (status == StageStatus.listener || status == StageStatus.rejected) {
          _voice.setPublishEnabled(false);
        }
      });
    }

    if (_resolving || room == null || !_joined) {
      return const Scaffold(
        backgroundColor: Color(0xFF151515),
        body: Center(child: CircularProgressIndicator(color: Color(0xFFA6D51C), strokeWidth: 2.5)),
      );
    }

    if (_failed) {
      return Scaffold(
        backgroundColor: const Color(0xFF151515),
        body: Center(child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Go Back'))),
      );
    }

    return PodbeanLiveRoomLayout(room: room, isHost: _effectiveIsHost, onExitRequest: _handleExitRequest);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }
}
