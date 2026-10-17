import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/theme/app_colors.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_host_repository.dart';
import '../../repositories/live_repository.dart';
import 'comments/comments.dart';
import 'creator/creator_live_room_layout.dart';
import 'live_data.dart';
import 'live_host_provider.dart';
import 'live_reaction_provider.dart';
import 'live_recorder.dart';
import 'live_room_telemetry_provider.dart';
import 'live_stage_provider.dart';
import 'live_voice_service.dart';
import 'widgets/gift_room_event_layer.dart';
import 'widgets/podbean_live_room_layout.dart';
import 'widgets/reaction_fab.dart';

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

class LiveRoomScreen extends ConsumerStatefulWidget {
  const LiveRoomScreen({
    super.key,
    this.room,
    this.isHost = false,
    this.roomId,
  });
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
  bool _membershipJoined = false;
  bool _roomEnded = false;
  bool _effectiveIsHost = false;
  String? _voiceFailureMessage;
  String? _membershipFailureMessage;
  String _failureMessage = 'Could not connect to the live room.';
  Timer? _heartbeat;
  Timer? _sessionWarningTimer;
  Timer? _sessionEndTimer;
  bool _sessionWarningShown = false;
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
      if (room == null && widget.roomId != null)
        room = await _repo.getLiveRoom(widget.roomId!);
      // Only resolve the current user's hosted room when no room was requested.
      // A stale/invalid deep link must never silently open a different room.
      if (room == null && widget.roomId == null) {
        room = await _repo.getActiveHostedRoom();
      }
      final liveRoom = room;
      if (liveRoom == null || liveRoom.id == 0) {
        if (mounted)
          setState(() {
            _failed = true;
            _resolving = false;
            _failureMessage = 'This live room is unavailable or has ended.';
          });
        return;
      }
      // Never trust a route argument to grant creator controls. Resolve the
      // actual owner from the persisted room record for every entry path.
      // If the lookup fails (RLS denial, transient error), default to listener
      // mode and continue rendering the room — a failed ownership check must
      // not blank the entire live room for a valid listener.
      String? ownerId;
      try {
        ownerId = await _repo.hostUserId(liveRoom.id);
      } catch (e) {
        debugPrint(
          '[live_room] ownership lookup failed (defaulting to listener): $e',
        );
        ownerId = null;
      }
      final user = ref.read(currentUserProvider);
      _effectiveIsHost = user?.id != null && ownerId == user?.id;
      if (!mounted) return;
      // Render the real room immediately. Joining membership and LiveKit are
      // transport work and must not block the visual room from appearing.
      setState(() {
        _resolvedRoom = liveRoom;
        _joined = false;
        _resolving = false;
      });
      if (_effectiveIsHost) {
        _heartbeat?.cancel();
        await _repo.heartbeatRoom(liveRoom.id);
        _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
          if (mounted && !_roomEnded) {
            _repo.heartbeatRoom(liveRoom.id).catchError((_) {});
          }
        });
        _startSessionTimers();
      } else {
        try {
          // Membership is a prerequisite for listener transport. Do not let a
          // failed join continue into a seemingly connected but unauthorized room.
          await _repo.joinRoom(liveRoom.id);
        } catch (error) {
          debugPrint('[live_room] membership join failed: $error');
          if (mounted) {
            setState(() {
              // Keep the resolved room visible even when membership fails. The
              // room shell is independent of membership/LiveKit transport state.
              _membershipFailureMessage =
                  'You could not join this live room. Check your access and connection, then retry.';
              _joined = false;
            });
          }
          return;
        }
        // Clearing a stale raise-hand request is best-effort and must not block
        // a valid room membership.
        try {
          await ref
              .read(liveHostRepositoryProvider)
              .cancelRequestToSpeak(liveRoom.id);
        } catch (error) {
          debugPrint('[live_room] stale stage request cleanup failed: $error');
        }
      }
      if (!mounted) return;
      setState(() {
        _joined = true;
        _membershipJoined = !_effectiveIsHost;
        _membershipFailureMessage = null;
      });
      ref.read(liveCommentProvider.notifier).startListening(liveRoom.id);
      ref.read(liveReactionProvider.notifier).startListening(liveRoom.id);
      ref.read(liveHostProvider.notifier).startListening(liveRoom.id);
      ref.read(liveRoomTelemetryProvider.notifier).startListening(liveRoom.id);
      await _connectVoice(liveRoom);
    } catch (e) {
      debugPrint('[live_room] entry failed: $e');
      if (mounted)
        setState(() {
          _failed = true;
          _resolving = false;
          _joined = false;
          _failureMessage = e.toString().replaceFirst('Bad state: ', '');
        });
    }
  }

  Future<void> _retryEntry() async {
    if (!mounted || _resolving) return;
    final previousRoomId = _room?.id;
    if (_membershipJoined && previousRoomId != null && previousRoomId != 0) {
      try {
        await _repo.leaveRoom(previousRoomId);
      } catch (error) {
        debugPrint('[live_room] cleanup before retry failed: $error');
      }
    }
    if (!mounted) return;
    setState(() {
      _failed = false;
      _resolving = true;
      _joined = false;
      _membershipFailureMessage = null;
      _resolvedRoom = null;
    });
    await _resolveAndEnter();
  }

  Future<void> _connectVoice(LiveRoom room) async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      if (mounted)
        setState(
          () => _voiceFailureMessage =
              'Sign in to listen to the live audio. The room is still open.',
        );
      return;
    }
    try {
      await _voice.connect(room.id, canPublish: _effectiveIsHost, user: user);
      final voiceState = ref.read(liveVoiceProvider);
      if (voiceState.status == LiveVoiceStatus.error)
        throw StateError(voiceState.error ?? 'Live audio connection failed');
      if (mounted) setState(() => _voiceFailureMessage = null);
    } catch (e) {
      debugPrint('[live_room] voice connection failed: $e');
      if (mounted)
        setState(
          () => _voiceFailureMessage =
              'Live audio is unavailable. The room is still open.',
        );
    }
  }

  Future<void> _retryVoice() async {
    final room = _room;
    if (room == null || _resolving) return;
    setState(() => _voiceFailureMessage = null);
    await _connectVoice(room);
  }

  void _startSessionTimers() {
    _sessionWarningTimer?.cancel();
    _sessionEndTimer?.cancel();

    _sessionWarningTimer = Timer(const Duration(minutes: 115), () {
      if (mounted && !_roomEnded) {
        setState(() => _sessionWarningShown = true);
        _toast('5 minutes remaining in this live session');
      }
    });

    _sessionEndTimer = Timer(const Duration(minutes: 120), () {
      if (mounted && !_roomEnded) {
        _toast('The 2-hour live session limit has been reached.');
        unawaited(_endHostRoom(automatic: true));
      }
    });
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _sessionWarningTimer?.cancel();
    _sessionEndTimer?.cancel();
    final roomId = _room?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _voice.disconnect();
      } catch (_) {}
      try {
        ref.read(liveCommentProvider.notifier).stopListening();
      } catch (_) {}
      try {
        ref.read(liveReactionProvider.notifier).stopListening();
      } catch (_) {}
      try {
        ref.read(liveHostProvider.notifier).stopListening();
      } catch (_) {}
      try {
        ref.read(liveRoomTelemetryProvider.notifier).stopListening();
      } catch (_) {}
      if (roomId != null && roomId != 0 && _membershipJoined)
        _repo.leaveRoom(roomId).catchError((_) {});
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
      backgroundColor: AppColors.surface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              title: const Text(
                'Leave live room',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'The room stays live for listeners',
                style: TextStyle(color: Colors.white54),
              ),
              onTap: () => Navigator.pop(context, 'leave'),
            ),
            ListTile(
              title: const Text(
                'End live room',
                style: TextStyle(color: AppColors.red),
              ),
              subtitle: const Text(
                'Ends the session for everyone',
                style: TextStyle(color: Colors.white54),
              ),
              onTap: () => Navigator.pop(context, 'end'),
            ),
            ListTile(
              title: const Text(
                'Cancel',
                style: TextStyle(color: Colors.white70),
              ),
              onTap: () => Navigator.pop(context),
            ),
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
        backgroundColor: AppColors.surface,
        title: const Text(
          'End live room?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'The live room will close for every listener.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _endHostRoom();
  }

  /// Stops server-side Egress and finalizes its mixed audio before the room is
  /// ended. A 409 means no server recording exists, so local fallback handling
  /// can continue normally.
  Future<bool> _finalizeServerRecordingBeforeEnd(int roomId) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return false;

    dynamic response;
    Object? stopError;
    var stopped = false;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        response = await client.functions.invoke(
          'livekit-room-recording',
          body: {'action': 'stop', 'room_id': roomId},
        );
        stopped = true;
        break;
      } on FunctionException catch (error) {
        if (error.status == 409) return false;
        stopError = error;
      } catch (error) {
        stopError = error;
      }
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
    if (!stopped) {
      throw StateError('Server recording stop failed after retry: $stopError');
    }

    final data = response.data;
    final storagePath = data is Map ? data['storage_path'] as String? : null;
    if (storagePath == null || storagePath.isEmpty) {
      // A successful stop must identify the uploaded file; otherwise we must
      // not silently discard the recording when the room closes.
      throw StateError('Server recording did not return a storage path.');
    }

    final mimeType = data is Map && data['mime_type'] is String
        ? (data['mime_type'] as String).split(';').first.trim().toLowerCase()
        : 'audio/mpeg';
    final durationSeconds = data is Map && data['duration_seconds'] is num
        ? (data['duration_seconds'] as num).round()
        : 0;
    Object? finalizationError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await client.functions.invoke(
          'finalize-live-recording',
          body: {
            'room_id': roomId,
            'storage_path': storagePath,
            'duration': durationSeconds,
            'mime_type': mimeType,
            'markers': LiveRecorder.instance.markers
                .map((m) => m.toJson())
                .toList(growable: false),
          },
        );
        return true;
      } catch (error) {
        finalizationError = error;
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
    }
    throw StateError(
      'Server recording finalization failed after retries: $finalizationError',
    );
  }

  Future<void> _stopBackgroundAudioBeforeEnd(int roomId) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;
    try {
      await client.functions.invoke(
        'livekit-background-audio',
        body: {
          'room_id': roomId,
          'url': null,
          'volume': 0.35,
          'is_playing': false,
        },
      );
    } catch (error) {
      // Ending a room must not be blocked by an already-disconnected music agent.
      debugPrint(
        '[live_room] background audio stop during room end failed: $error',
      );
    }
  }

  Future<bool> _closeLiveKitRoom(int roomId) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return false;
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await client.functions.invoke(
          'livekit-room-recording',
          body: {'action': 'end', 'room_id': roomId},
        );
        return true;
      } catch (error) {
        lastError = error;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
    }
    debugPrint('[live_room] LiveKit room shutdown failed: $lastError');
    return false;
  }

  Future<void> _endHostRoom({bool automatic = false}) async {
    final roomId = _room?.id ?? widget.roomId;
    if (roomId == null || _roomEnded) return;

    var serverRecordingFinalized = false;
    var serverRecordingRecoveryNeeded = false;
    try {
      serverRecordingFinalized = await _finalizeServerRecordingBeforeEnd(
        roomId,
      );
    } catch (error) {
      debugPrint(
        '[live_room] server recording finalization before room end failed: $error',
      );
      if (!automatic) {
        _toast(
          'The mixed recording could not be finalized. Try ending the room again.',
        );
        return;
      }
      _toast(
        'The session limit was reached, but the server recording may need recovery.',
      );
      serverRecordingRecoveryNeeded = true;
    }

    await _stopBackgroundAudioBeforeEnd(roomId);
    _roomEnded = true;
    _heartbeat?.cancel();
    _sessionWarningTimer?.cancel();
    _sessionEndTimer?.cancel();

    // Server Egress is the mixed room recording. Do not also publish the
    // local host-microphone capture as a second, incomplete episode.
    if (!serverRecordingFinalized &&
        !serverRecordingRecoveryNeeded &&
        LiveRecorder.instance.isRecording) {
      final recording = await LiveRecorder.instance.stop();
      if (recording != null) {
        await _uploadRecording(
          recording.bytes,
          recording.durationSeconds,
          recording.mimeType,
        );
      }
    }

    await ref.read(liveHostProvider.notifier).endLive();
    final endError = ref.read(liveHostProvider).error;
    if (endError != null) {
      debugPrint('[live_room] end live failed: $endError');
      _roomEnded = false;
      _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted && !_roomEnded) {
          final activeRoomId = _room?.id;
          if (activeRoomId != null)
            _repo.heartbeatRoom(activeRoomId).catchError((_) {});
        }
      });
      if (automatic) {
        _sessionEndTimer = Timer(const Duration(seconds: 30), () {
          if (mounted && !_roomEnded) unawaited(_endHostRoom(automatic: true));
        });
      } else {
        _startSessionTimers();
      }
      if (mounted) {
        _toast(
          'Could not end the live room. Check your connection and try again.',
        );
      }
      return;
    }

    // Marking the room ended first blocks fresh tokens; then deleting the
    // LiveKit room disconnects participants who were already connected.
    final liveKitRoomClosed = await _closeLiveKitRoom(roomId);
    if (!liveKitRoomClosed) {
      _toast(
        'The room ended, but LiveKit could not confirm listener disconnection.',
      );
    }
    if (serverRecordingRecoveryNeeded) {
      // The room has now ended and LiveKit shutdown has been attempted. Retry
      // the retained Egress path while the host session is still available.
      try {
        await _finalizeServerRecordingBeforeEnd(roomId);
      } catch (error) {
        debugPrint('[live_room] post-end recording recovery failed: $error');
        _toast(
          'The room ended, but its recording still needs recovery from Creator Studio.',
        );
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _uploadRecording(
    List<int> bytes,
    int duration,
    String mimeType,
  ) async {
    try {
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) throw StateError('Supabase unavailable');
      final roomId = _room?.id ?? widget.roomId;
      if (roomId == null) throw StateError('Live room is unavailable.');
      final normalizedMimeType = mimeType.split(';').first.trim().toLowerCase();
      final ext = switch (normalizedMimeType) {
        'audio/webm' => 'webm',
        'audio/ogg' => 'ogg',
        'audio/mp4' => 'm4a',
        'audio/aac' => 'aac',
        _ => 'webm',
      };
      final userId = client.auth.currentUser?.id;
      if (userId == null) throw StateError('User not authenticated');
      final storagePath =
          '$userId/${roomId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await client.storage
          .from('audio')
          .uploadBinary(
            storagePath,
            Uint8List.fromList(bytes),
            fileOptions: FileOptions(
              upsert: false,
              contentType: normalizedMimeType.isEmpty
                  ? 'audio/webm'
                  : normalizedMimeType,
            ),
          );
      final result = await client.functions.invoke(
        'finalize-live-recording',
        body: {
          'room_id': roomId,
          'storage_path': storagePath,
          'duration': duration,
          'mime_type': normalizedMimeType.isEmpty
              ? 'audio/webm'
              : normalizedMimeType,
          'markers': LiveRecorder.instance.markers
              .map((m) => m.toJson())
              .toList(growable: false),
        },
      );
      debugPrint('[live_room] recording finalization: ${result.data}');
      if (!mounted) return;
      dynamic idValue;
      final data = result.data;
      if (data is Map) {
        idValue =
            data['episode_public_id'] ??
            data['episode_id'] ??
            data['episodeId'] ??
            data['public_id'] ??
            data['publicId'];
        final nested = data['episode'];
        if (idValue == null && nested is Map)
          idValue = nested['PublicId'] ?? nested['publicId'];
      }
      final episodeId = idValue is num
          ? idValue.toInt()
          : int.tryParse(idValue?.toString() ?? '');
      if (episodeId != null && episodeId > 0) {
        await context.push('/live-recording/$episodeId');
      } else {
        _toast('Recording saved. Open Creator Studio to finish its metadata.');
      }
    } catch (error) {
      debugPrint('[live_room] recording finalization failed: $error');
      if (mounted)
        _toast(
          'Recording could not be finalized. Please try again from Creator Studio.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    if (_failed) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 42,
                  color: Colors.white54,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Could not join this live room',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _failureMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _retryEntry,
                  child: const Text('Retry'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    // Once the room record is resolved, render its UI immediately. Membership
    // and LiveKit can take time; neither is a visual-render prerequisite.
    if (_resolving || room == null) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFFE63946),
            strokeWidth: 2.5,
          ),
        ),
      );
    }
    // Auto-close when host ends room
    if (!_effectiveIsHost) {
      ref.listen<AsyncValue<String?>>(liveRoomStatusProvider(room.id), (
        prev,
        next,
      ) {
        if (!mounted) return;
        next.whenData((status) {
          if (status == 'ended' || status == 'ended_by_host') {
            _toast('The host has ended the live room.');
            Navigator.of(context).pop();
          }
        });
      });
    }
    return Stack(
      children: [
        Positioned.fill(
          child: _effectiveIsHost
              ? CreatorLiveRoomLayout(
                  room: room,
                  onExitRequest: _handleExitRequest,
                )
              : PodbeanLiveRoomLayout(
                  room: room,
                  isHost: false,
                  onExitRequest: _handleExitRequest,
                ),
        ),
        if (_membershipFailureMessage != null)
          Positioned(
            top: MediaQuery.paddingOf(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Material(
              color: const Color(0xFF32191B),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _membershipFailureMessage!,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    TextButton(
                      onPressed: _retryEntry,
                      child: const Text('Retry join'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_voiceFailureMessage != null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            right: 12,
            child: Material(
              color: const Color(0xFF32191B),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.headset_off_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _voiceFailureMessage!,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    TextButton(
                      onPressed: _retryVoice,
                      child: const Text('Retry audio'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_effectiveIsHost && _sessionWarningShown)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: MaterialBanner(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              backgroundColor: AppColors.red,
              content: const Text(
                '5 minutes remaining in this live session',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              leading: const Icon(Icons.timer_off, color: Colors.white),
              actions: [
                TextButton(
                  onPressed: () => setState(() => _sessionWarningShown = false),
                  child: const Text(
                    'DISMISS',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    _startSessionTimers();
                    _toast('Session extended by 2 hours');
                    setState(() => _sessionWarningShown = false);
                  },
                  child: const Text(
                    'EXTEND',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (!_effectiveIsHost)
          Positioned(
            right: 14,
            bottom: 92,
            child: LiveReactionFloatingButton(
              key: const ValueKey('live-reaction-fab'),
              roomId: room.id,
            ),
          ),
        Positioned.fill(child: GiftRoomEventLayer(roomId: room.id)),
      ],
    );
  }

  void _toast(String message) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
        );
  }
}
