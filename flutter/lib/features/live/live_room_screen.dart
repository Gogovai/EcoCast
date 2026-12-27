import 'widgets/floating_reactions_layer.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/router/pending_live_link_stub.dart'
    if (dart.library.js_interop) '../../core/router/pending_live_link_web.dart' as tab;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/live_host_repository.dart';
import '../../repositories/live_repository.dart';
import 'comments/comments.dart';
import 'creator/creator_live_room_layout.dart';
import 'live_data.dart';
import 'live_host_data.dart';
import 'live_host_provider.dart';
import 'live_reaction_provider.dart';
import 'live_recorder.dart';
import '../player/player_provider.dart';
import '../player/audio_engine.dart';
import 'live_recording_result.dart';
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

class _LiveRoomScreenState extends ConsumerState<LiveRoomScreen>
    with WidgetsBindingObserver {
  static const _roomOperationTimeout = Duration(seconds: 20);

  LiveRoom? _resolvedRoom;
  bool _resolving = true;
  bool _failed = false;

  /// Whether the room UI (header, stage, chat, controls) is visible.
  /// This is true as soon as the room is resolved and the viewer is authorized,
  /// even while membership registration, LiveKit, or audio are still pending.
  bool _roomVisible = false;

  /// Whether listener transport membership has been registered.
  /// Hosts bypass membership and set this together with [_roomVisible].
  bool _membershipJoined = false;
  bool _membershipPending = false;
  bool _membershipAttemptInProgress = false;
  bool _membershipMayExist = false;
  bool _roomEnded = false;
  bool _endingRoom = false;
  Future<void>? _recordOperation;
  VoidCallback? _stopRoomSubscriptions;
  bool _effectiveIsHost = false;
  bool _reload = false;
  bool _stageCanPublish = false;
  int? _stageStatusSyncRoomId;
  int _stageAudioSyncGeneration = 0;
  int _entryGeneration = 0;
  int _membershipAttemptGeneration = 0;
  String? _membershipFailureMessage;
  String? _voiceFailureMessage;
  String _failureMessage = 'Could not connect to the live room.';
  Timer? _heartbeat;
  Timer? _audioReconnectTimer;
  int _audioReconnectAttempts = 0;
  int _healthRetries = 0;
  Timer? _healthTimer;
  bool _reporting = false;
  DateTime? _lastReport;

  // Never send audio, names, diagnostic strings or credentials. A delayed
  // sample must not queue behind an earlier one or delay an audio retry.
  Future<void> _reportHealth() async {
    if (!mounted || _endingRoom || _roomEnded || _reporting ||
        !_roomVisible || (!_membershipJoined && !_effectiveIsHost)) return;
    final room = _room;
    final client = SupabaseConfig.tryResolveClient();
    if (room == null || client == null || _voice.sessionReplaced(room.id)) return;
    final now = DateTime.now();
    if (_lastReport != null && now.difference(_lastReport!) < const Duration(seconds: 12)) return;
    final audio = ref.read(liveVoiceProvider);
    if (audio.isSimulated) return;
    _reporting = true;
    _lastReport = now;
    try {
      await client.rpc('report_room_health', params: {
        'p_id': room.id,
        'p_state': audio.needsAudioUnlock || audio.remoteAudioFailed ? 'blocked' : audio.status.name,
        'p_poor': const {'poor', 'fair'}.contains(audio.connectionQuality?.name),
        'p_mic': audio.microphoneBlocked || (audio.micEnabled && !audio.localAudioPublished)
            ? 'failed' : audio.localAudioPublished ? 'publishing' : 'off',
        'p_retries': _healthRetries.clamp(0, 9999),
      }).timeout(const Duration(seconds: 7));
    } catch (_) {
      // Monitoring is optional during an outage. Retry on the normal tick.
    } finally {
      _reporting = false;
    }
  }
  Timer? _sessionWarningTimer;
  Timer? _sessionEndTimer;
  bool _sessionWarningShown = false;
  DateTime? _sessionStartedAt;
  late final LiveVoiceNotifier _voice;
  late final LiveRepository _repo;
  LiveRoom? get _room => _resolvedRoom ?? widget.room;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Suspend podcast playback as soon as a Live Room is entered, before
    // token lookup, membership checks or asynchronous LiveKit connection.
    // Never automatically resume the podcast when leaving the room.
    ref.read(playerProvider.notifier).pauseForLiveRoom();
    _voice = ref.read(liveVoiceProvider.notifier);
    _repo = ref.read(liveRepositoryProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolveAndEnter());
  }

  Future<void> _resolveAndEnter() async {
    if (!mounted) return;
    final generation = ++_entryGeneration;
    _stageCanPublish = false;
    _stageAudioSyncGeneration++;
    try {
      var room = widget.room;
      if (room == null && widget.roomId != null)
        room = await _repo
            .getLiveRoom(widget.roomId!)
            .timeout(_roomOperationTimeout);
      // Only resolve the current user's hosted room when no room was requested.
      // A stale/invalid deep link must never silently open a different room.
      if (room == null && widget.roomId == null) {
        room = await _repo.getActiveHostedRoom().timeout(_roomOperationTimeout);
      }
      final liveRoom = room;
      if (liveRoom == null || liveRoom.id == 0) {
        if (mounted && generation == _entryGeneration)
          setState(() {
            _failed = true;
            _resolving = false;
            _failureMessage = 'This live room is unavailable or has ended.';
          });
        return;
      }
      final ownerId = await _repo
          .authorizeRoomEntry(liveRoom.id)
          .timeout(_roomOperationTimeout);
      if (!mounted || generation != _entryGeneration) return;
      setState(() {
        _resolvedRoom = liveRoom.copyWith(hostUserId:ownerId);
        _roomVisible = true;
        _membershipJoined = false;
        _membershipPending = true;
        _membershipFailureMessage = null;
        _effectiveIsHost = false;
        _resolving = false;
      });

      final user = ref.read(currentUserProvider);
      _reload = tab.consumeReload(liveRoom.id);
      if (_reload) _voice.muteOnResume(liveRoom.id);
      if (user != null) tab.enterRoom(liveRoom.id, user.id);
      _effectiveIsHost = user?.id != null && ownerId == user?.id;

      if (_effectiveIsHost) {
        setState(() => _membershipPending = false);
        _sessionStartedAt ??= liveRoom.startedAt ?? DateTime.now();
        _heartbeat?.cancel();
        unawaited(
          _repo.heartbeatRoom(liveRoom.id).catchError((Object error) {
            debugPrint('[live_room] initial heartbeat failed: $error');
          }),
        );
        _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
          if (mounted && !_roomEnded) {
            _repo.heartbeatRoom(liveRoom.id).catchError((_) {});
          }
        });
        _startSessionTimers();
      } else {
        await _joinListenerRoom(liveRoom, generation);
        return;
      }
      if (!mounted || generation != _entryGeneration) return;
      _startRoomSubscriptions(liveRoom);
      await _connectVoice(liveRoom);
    } catch (e) {
      debugPrint('[live_room] entry failed: $e');
      if (mounted && generation == _entryGeneration)
        setState(() {
          _failed = true;
          _resolving = false;
          _roomVisible = false;
          _membershipJoined = false;
          _membershipPending = false;
          _failureMessage = e is LiveRoomAccessException ? e.message : 'Could not verify access to this live room. Check your connection and retry.';
        });
    }
  }

  Future<void> _joinListenerRoom(LiveRoom room, int entryGeneration) async {
    if (!mounted ||
        entryGeneration != _entryGeneration ||
        _membershipAttemptInProgress ||
        _membershipJoined) {
      return;
    }

    _membershipAttemptInProgress = true;
    final attemptGeneration = ++_membershipAttemptGeneration;
    setState(() {
      _membershipPending = true;
      _membershipFailureMessage = null;
    });

    final repo = _repo;
    final joinRequest = _reload && repo is SupabaseLiveRepository
        ? repo.resumeOrJoin(room.id)
        : repo.joinRoom(room.id);
    try {
      await joinRequest.timeout(_roomOperationTimeout);
    } catch (error) {
      debugPrint('[live_room] membership join failed: $error');
      if (error is TimeoutException) {
        unawaited(
          joinRequest.then(
            (_) async {
              _membershipMayExist = true;
              if (!mounted || entryGeneration != _entryGeneration) {
                await _leaveRoomSafely(room.id);
                return;
              }
              await _completeListenerJoin(room, entryGeneration);
            },
            onError: (Object lateError, StackTrace stackTrace) {
              debugPrint(
                '[live_room] timed-out membership request failed: $lateError',
              );
            },
          ),
        );
      }
      _membershipAttemptInProgress = false;
      if (mounted &&
          entryGeneration == _entryGeneration &&
          attemptGeneration == _membershipAttemptGeneration) {
        if (_isRoomAccessDenied(error)) {
          setState(() {
            _failed = true;
            _roomVisible = false;
            _membershipPending = false;
            _membershipJoined = false;
            _membershipFailureMessage = null;
            _failureMessage =
                'This live room is unavailable or you do not have access.';
          });
        } else {
          setState(() {
            _membershipPending = false;
            _membershipFailureMessage = 'You could not join this live room. Check your access and connection, then retry.';
          });
        }
      }
      return;
    }

    _membershipMayExist = true;
    if (!mounted || entryGeneration != _entryGeneration) {
      await _leaveRoomSafely(room.id);
      return;
    }
    await _completeListenerJoin(room, entryGeneration);
  }

  bool _isRoomAccessDenied(Object error) {
    final message = switch (error) {
      LiveRoomAccessException(:final message) => message,
      PostgrestException(:final message) => message,
      _ => '$error',
    };
    return message.contains('Not authenticated') ||
        message.contains('You are banned from this room') ||
        message.contains('This room is locked') ||
        message.contains('Room not found');
  }

  Future<void> _completeListenerJoin(LiveRoom room, int entryGeneration) async {
    if (_membershipJoined) return;
    if (!mounted || entryGeneration != _entryGeneration) {
      await _leaveRoomSafely(room.id);
      return;
    }
    _membershipAttemptInProgress = false;
    setState(() {
      _membershipPending = false;
      _membershipFailureMessage = null;
      _membershipJoined = true;
    });

    final voiceConnection = _connectVoice(room);
    _startRoomSubscriptions(room);
    try {
      await ref.read(liveHostRepositoryProvider).cancelRequestToSpeak(room.id);
    } catch (error) {
      debugPrint('[live_room] stale stage request cleanup failed: $error');
    }
    await voiceConnection;
  }

  void _startRoomSubscriptions(LiveRoom room) {
    if (SupabaseConfig.tryResolveClient() != null) {
      _healthTimer?.cancel();
      _healthTimer = Timer.periodic(const Duration(seconds: 45), (_) => unawaited(_reportHealth()));
    }
    final comments = ref.read(liveCommentProvider.notifier);
    final reactions = ref.read(liveReactionProvider.notifier);
    final host = ref.read(liveHostProvider.notifier);
    final telemetry = ref.read(liveRoomTelemetryProvider.notifier);
    _stopRoomSubscriptions = () {
      comments.stopListening(roomId: room.id);
      reactions.stopListening(roomId: room.id);
      host.stopListening(roomId: room.id);
      telemetry.stopListening(roomId: room.id);
    };
    comments.startListening(room.id);
    reactions.startListening(room.id);
    host.startListening(room.id, manageRoom: _effectiveIsHost);
    telemetry.startListening(room.id);
  }

  Future<void> _leaveRoomSafely(int roomId) async {
    try {
      await _repo.leaveRoom(roomId);
      _membershipMayExist = false;
    } catch (error) {
      debugPrint('[live_room] membership cleanup failed: $error');
    }
  }

  Future<void> _retryEntry() async {
    if (!mounted || _resolving || _membershipAttemptInProgress) return;
    final room = _room;
    if (_roomVisible && room != null && !_effectiveIsHost) {
      await _joinListenerRoom(room, _entryGeneration);
      return;
    }

    final previousRoomId = _room?.id;
    if (_membershipMayExist && previousRoomId != null && previousRoomId != 0)
      await _leaveRoomSafely(previousRoomId);
    if (!mounted) return;
    setState(() {
      _failed = false;
      _resolving = true;
      _roomVisible = false;
      _membershipJoined = false;
      _membershipPending = false;
      _membershipFailureMessage = null;
      _resolvedRoom = null;
      _voiceFailureMessage = null;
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
      await _voice.connect(
        room.id,
        canPublish: _effectiveIsHost || _stageCanPublish,
        user: user,
      );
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

  /// Keeps the LiveKit publish grant aligned with the authoritative stage
  /// membership. Being promoted in the database alone does not start the
  /// microphone: the participant must reconnect with a publish-capable token
  /// and explicitly publish a local track. A host-enforced mute keeps the
  /// participant connected as a listener until unmuted.
  Future<void> _syncStageAudio(LiveStageStatus stage) async {
    _stageCanPublish = stage.isOnStage && !stage.isMuted;
    if (!mounted || !_roomVisible || !_membershipJoined || _effectiveIsHost) {
      return;
    }

    if (_voice.sessionReplaced(_room!.id)) return;
    final target = _stageCanPublish;
    if (_voice.isReadyForPublishRole(target)) {
      return;
    }

    final generation = ++_stageAudioSyncGeneration;
    try {
      await _voice.setPublishEnabled(target);
      if (!mounted || generation != _stageAudioSyncGeneration) return;
      final next = ref.read(liveVoiceProvider);
      if (next.status == LiveVoiceStatus.error) {
        setState(() {
          _voiceFailureMessage =
              next.error ??
              (target
                  ? 'Stage microphone could not be enabled. Please retry audio.'
                  : 'Stage audio permissions could not be updated. Please retry audio.');
        });
      } else {
        setState(() => _voiceFailureMessage = null);
      }
    } catch (error) {
      if (!mounted || generation != _stageAudioSyncGeneration) return;
      debugPrint('[live_room] stage audio synchronization failed: $error');
      setState(() {
        _voiceFailureMessage = target
            ? 'Could not enable your stage microphone. Check microphone permission and retry audio.'
            : 'Could not update stage audio permissions. Please retry audio.';
      });
    }
  }

  void _recoverListenerAudio() {
    final room = _room;
    if (mounted &&
        room != null &&
        _membershipJoined &&
        !_roomEnded &&
        !_effectiveIsHost &&
        !_endingRoom &&
        ref.read(liveVoiceProvider).status == LiveVoiceStatus.error &&
        _voice.listenerTransportInterrupted(room.id)) {
      unawaited(_retryVoice());
    }
  }

  Future<void> _retryVoice() async {
    _audioReconnectTimer?.cancel();
    final room = _room;
    if (room == null ||
        _endingRoom || _roomEnded ||
        _resolving ||
        (!_effectiveIsHost && !_membershipJoined)) {
      return;
    }
    _healthRetries++;
    setState(() => _voiceFailureMessage = null);
    await _connectVoice(room);
  }

  void _startSessionTimers() {
    _sessionWarningTimer?.cancel();
    _sessionEndTimer?.cancel();

    final startedAt = _sessionStartedAt ??= DateTime.now();
    final remaining = startedAt
        .add(const Duration(hours: 2))
        .difference(DateTime.now());
    final warningDelay = remaining - const Duration(minutes: 5);
    if (warningDelay > Duration.zero) {
      _sessionWarningTimer = Timer(warningDelay, () {
        if (mounted && !_roomEnded) {
          setState(() => _sessionWarningShown = true);
          _toast('5 minutes remaining in this live session');
        }
      });
    } else if (remaining > Duration.zero && !_sessionWarningShown) {
      setState(() => _sessionWarningShown = true);
    }

    _sessionEndTimer = Timer(
      remaining.isNegative ? Duration.zero : remaining,
      () {
        if (mounted && !_roomEnded) {
          _toast('The 2-hour live session limit has been reached.');
          unawaited(_endHostRoom(automatic: true));
        }
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _recoverListenerAudio();
  }

  @override
  void dispose() {
    _audioReconnectTimer?.cancel();
    _healthTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    // Release exclusive Live Room audio focus; the podcast remains paused
    // until the user explicitly presses Play again.
    EcoCastAudioEngine.instance.setLiveRoomActive(false);
    _entryGeneration++;
    _membershipAttemptGeneration++;
    _heartbeat?.cancel();
    _sessionWarningTimer?.cancel();
    _sessionEndTimer?.cancel();
    final roomId = _room?.id;
    final leaveMembership = roomId != null && _membershipMayExist &&
        !_voice.sessionReplaced(roomId);
    if (roomId != null) tab.leaveRoom(roomId);
    final stopRoomSubscriptions = _stopRoomSubscriptions;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      stopRoomSubscriptions?.call();
      if (roomId != null && roomId != 0) {
        unawaited(_voice.disconnectRoom(roomId));
        if (leaveMembership) unawaited(_leaveRoomSafely(roomId));
      }
    });
    super.dispose();
  }

  Future<void> _handleExitRequest() async {
    if (!_effectiveIsHost) {
      _leaveRoomView();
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
      _leaveRoomView();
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

  void _leaveRoomView() {
    final navigator = Navigator.of(context);
    if (ModalRoute.of(context)?.isCurrent == true && navigator.canPop()) {
      navigator.pop();
    } else {
      GoRouter.maybeOf(context)?.go(AppRoutes.live);
    }
  }

  /// Finalize the mixed recording using the retained room metadata. A 409 means no server recording exists, so local fallback handling
  /// can continue normally.
  Future<int?> _finalizeServerRecording(int roomId) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return null;

    // No recording chosen by the host -> End Live must only end the session.
    // The server records Egress metadata only after an explicit Record tap.
    // An already-finalized draft is reviewed separately, never recreated.
    final roomRecording = await client
        .rpc('my_live_room_media', params: {'p_room': roomId})
        .select('"RecordingMetadata"')
        .maybeSingle();
    if (!hasUnfinalizedServerRecording(roomRecording?['RecordingMetadata'])) {
      return null;
    }

    dynamic response;
    Object? stopError;
    var stopped = false;
    // Egress may need time to finish writing the MP3 after StopEgress. The
    // function returns HTTP 202 with the retained path while upload is pending,
    // so retry the idempotent stop/status check rather than timing out the call.
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        response = await client.functions.invoke(
          'livekit-room-recording',
          body: {'action': 'stop', 'room_id': roomId},
        );
        final responseData = response.data;
        if (responseData is Map && responseData['pending'] == true) {
          stopError = StateError(
            'The mixed recording is still uploading '
            '(${responseData['egress_status'] ?? 'status unavailable'}).',
          );
          if (attempt < 3) {
            await Future<void>.delayed(const Duration(seconds: 1));
            continue;
          }
          break;
        }
        stopped = true;
        break;
      } on FunctionException catch (error) {
        if (error.status == 409) return null;
        stopError = error;
      } catch (error) {
        stopError = error;
      }
      if (attempt < 3) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    if (!stopped) {
      throw StateError(
        'Server recording stop failed after retries: $stopError',
      );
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
        final result = await client.functions.invoke(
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
        final resultData = result.data;
        if (resultData is! Map || resultData['ok'] != true) {
          throw StateError(
            resultData is Map && resultData['error'] != null
                ? resultData['error'].toString()
                : 'The recording service did not confirm finalization.',
          );
        }
        final episodeId = finalizedRecordingEpisodeId(resultData);
        if (episodeId == null) {
          throw StateError(
            'The recording service did not return a valid episode ID.',
          );
        }
        return episodeId;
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

  /// A host may have already stopped and finalized a recording before
  /// choosing End Live. In that case StopEgress can return 409 although a
  /// valid draft already exists. Recover only an owner-visible draft linked
  /// to this room; never navigate using unverified metadata alone.
  Future<int?> _existingRoomDraftForReview(int roomId) async {
    final client = SupabaseConfig.tryResolveClient();
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return null;
    try {
      final room = await client
          .rpc('my_live_room_media', params: {'p_room': roomId})
          .select('"RecordingMetadata"')
          .maybeSingle();
      final metadata = room?['RecordingMetadata'];
      if (metadata is! Map) return null;
      final rawId = metadata['episode_public_id'];
      final id = rawId is num
          ? rawId.toInt()
          : int.tryParse(rawId?.toString() ?? '');
      if (id == null || id <= 0) return null;

      final episode = await client
          .from('episodes')
          .select('"PublicId"')
          .eq('PublicId', id)
          .eq('CreatorId', userId)
          .eq('Status', 'draft')
          .eq('IsPublished', false)
          .not('AudioUrl', 'is', null)
          .maybeSingle();
      return episode == null ? null : id;
    } catch (error) {
      debugPrint('[live_room] saved draft lookup failed: $error');
      return null;
    }
  }

  Future<void> _stopBackgroundAudio(int roomId) async {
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
    if (roomId == null || !_effectiveIsHost || _roomEnded || _endingRoom)
      return;
    setState(() => _endingRoom = true);
    _audioReconnectTimer?.cancel();
    // Stop sending microphone audio immediately, even on a slow end request.
    // A rejected end request leaves the mic muted until the host opts back in.
    if (ref.read(liveVoiceProvider).micEnabled) {
      unawaited(_voice.setMicrophoneEnabled(false));
    }
    try {
      await _finishHostRoom(roomId, automatic: automatic);
    } finally {
      if (mounted) {
        setState(() => _endingRoom = false);
        if (!_roomEnded && ref.read(liveVoiceProvider).status == LiveVoiceStatus.error) {
          unawaited(_retryVoice());
        }
      }
    }
  }

  Future<void> _finishHostRoom(int roomId, {required bool automatic}) async {
    // End admission and notify listeners first. The server retains recording
    // metadata after ending, so a slow upload cannot hold the room open.
    try {
      await ref.read(liveHostRepositoryProvider).confirmRoomEnd(roomId);
    } catch (endError) {
      debugPrint('[live_room] end live failed: $endError');
      if (!mounted) return;
      final start = _sessionStartedAt;
      if (automatic ||
          (start != null &&
              DateTime.now().difference(start) >= const Duration(hours: 2))) {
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

    _roomEnded = true;
    _heartbeat?.cancel();
    _sessionWarningTimer?.cancel();
    _sessionEndTimer?.cancel();
    unawaited(_voice.disconnectRoom(roomId));
    unawaited(_stopBackgroundAudio(roomId));
    if (mounted) setState(() {});

    // Record may have been tapped just before End. Wait for its metadata
    // before deciding whether a draft needs to be recovered.
    try {
      await _recordOperation;
    } catch (_) {
      // The retained metadata is authoritative even on a failed response.
    }
    int? reviewEpisodeId;
    var serverRecordingRecoveryNeeded = false;
    try {
      reviewEpisodeId = await _finalizeServerRecording(roomId);
    } catch (error) {
      debugPrint(
        '[live_room] server recording finalization before room end failed: $error',
      );
      // A recording failure must never keep the live room open. Keep the
      // server Egress metadata intact, end the room for all participants, and
      // make a best-effort recovery attempt after LiveKit has been closed.
      serverRecordingRecoveryNeeded = true;
    }

    // Server Egress is the mixed room recording. Do not also publish the
    // local host-microphone capture as a second, incomplete episode.
    if (reviewEpisodeId == null &&
        !serverRecordingRecoveryNeeded &&
        LiveRecorder.instance.isRecording) {
      try {
        final recording = await LiveRecorder.instance.stop();
        if (recording != null) {
          reviewEpisodeId = await _uploadRecording(
            recording.bytes,
            recording.durationSeconds,
            recording.mimeType,
          );
        }
      } catch (error) {
        // Local recording is a fallback only. Never let a failed local stop
        // or upload prevent the room status update and LiveKit disconnection.
        serverRecordingRecoveryNeeded = true;
        debugPrint('[live_room] local recording finalization failed: $error');
        _toast('The recording needs recovery.');
      }
    } else if (LiveRecorder.instance.isRecording) {
      // The server Egress is the authoritative mixed recording. Stop any
      // local capture to release the microphone, but never publish it as a
      // misleading second recording when server recovery is required.
      try {
        await LiveRecorder.instance.stop();
      } catch (error) {
        debugPrint('[live_room] local recording cleanup failed: $error');
      }
    }

    // Stop the mixed recording before deleting its transport. The room is
    // already closed, so draft lookup need not wait for the deletion request.
    final shutdown = _closeLiveKitRoom(roomId);
    if (serverRecordingRecoveryNeeded) {
      await shutdown;
      // The room has now ended and LiveKit shutdown has been attempted. Retry
      // the retained Egress path while the host session is still available.
      try {
        reviewEpisodeId = await _finalizeServerRecording(roomId);
      } catch (error) {
        debugPrint('[live_room] post-end recording recovery failed: $error');
        _toast(
          'The room ended, but its recording still needs recovery from Creator Studio.',
        );
      }
    }
    // A previously finalized draft also needs an editor destination when
    // the host ends the room later, after tapping Stop Recording.
    if (!serverRecordingRecoveryNeeded && reviewEpisodeId == null) {
      reviewEpisodeId = await _existingRoomDraftForReview(roomId);
    }
    if (!mounted) return;
    final reviewPath = recordingReviewPath(reviewEpisodeId);
    if (reviewPath != null) {
      // Replace the ended room with the editor. Popping the room after
      // opening the editor previously dismissed the editor itself.
      context.pushReplacement(reviewPath);
    } else {
      _leaveRoomView();
    }
  }

  Future<int> _uploadRecording(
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
          .from('recording-drafts')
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
      final episodeId = finalizedRecordingEpisodeId(result.data);
      if (episodeId == null) {
        throw StateError('The saved recording has no valid episode ID.');
      }
      return episodeId;
    } catch (error) {
      debugPrint('[live_room] recording finalization failed: $error');
      if (mounted) {
        _toast(
          'Recording could not be finalized. Please try again from Creator Studio.',
        );
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Speaking levels change frequently. Only rebuild the room shell for
    // transitions relevant to recovery.
    ref.watch(liveVoiceProvider.select((v) => (
      v.status, v.microphoneBlocked, v.localAudioPublished, v.remoteAudioPlaying,
    )));
    final voice = ref.read(liveVoiceProvider);
    final audioUnavailable = voice.showAudioRecovery(
      closing: _endingRoom || _roomEnded,
      host: _effectiveIsHost,
      retryPending: _audioReconnectTimer?.isActive ?? false,
      failedAttempt: _voiceFailureMessage != null,
    );
    ref.listen(liveVoiceProvider.select((voice) => voice.status), (_, status) {
      if (status == LiveVoiceStatus.error || status == LiveVoiceStatus.connected) {
        unawaited(_reportHealth());
      }
      if (status == LiveVoiceStatus.connected) {
        _audioReconnectTimer?.cancel();
        _audioReconnectAttempts = 0;
        if (_voiceFailureMessage != null && mounted) {
          setState(() => _voiceFailureMessage = null);
        }
      }
      final room = _room;
      if (status == LiveVoiceStatus.error &&
          !_roomEnded && !_endingRoom && room != null &&
          _audioReconnectAttempts < 9 &&
          !ref.read(liveVoiceProvider).microphoneBlocked &&
          _voice.listenerTransportInterrupted(room.id)) {
        const retryDelays = [1, 2, 4, 8, 8, 8, 12, 15, 20];
        final delay = retryDelays[_audioReconnectAttempts++];
        _audioReconnectTimer?.cancel();
        _audioReconnectTimer = Timer(
          Duration(seconds: delay),
          () {
            if (!mounted || _roomEnded || _endingRoom || _room?.id != room.id ||
                ref.read(liveVoiceProvider).status != LiveVoiceStatus.error) return;
            if (_effectiveIsHost) {
              unawaited(_retryVoice());
            } else {
              _recoverListenerAudio();
            }
          },
        );
      }
    });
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
                  onPressed: _leaveRoomView,
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_resolving || room == null || !_roomVisible) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Semantics(label: 'Loading room', child: const SkeletonPage()),
        ),
      );
    }
    // A listener can be promoted or demoted while this screen remains
    // mounted. Keep LiveKit's actual publish grant and microphone lifecycle
    // synchronized with the realtime stage state instead of connecting once
    // as a listener and never upgrading the transport.
    if (!_effectiveIsHost) {
      ref.listen<AsyncValue<LiveStageStatus>>(
        liveStageStatusProvider(room.id),
        (previous, next) {
          next.whenData((stage) {
            debugPrint(
              '[stage] screen room=${room.id} status=${stage.status} '
              'muted=${stage.isMuted}',
            );
            unawaited(_syncStageAudio(stage));
          });
        },
      );
      // Riverpod 3 removed `ref.listen`'s `fireImmediately`, but an already
      // resolved stage state must still be applied on the first build (for
      // example a promotion that arrived while this screen was mounted).
      // `_syncStageAudio` is idempotent - it exits when the voice transport
      // already matches the stage grant - so applying the current value once
      // per room is safe.
      if (_stageStatusSyncRoomId != room.id) {
        _stageStatusSyncRoomId = room.id;
        ref
            .read(liveStageStatusProvider(room.id))
            .whenData((stage) => unawaited(_syncStageAudio(stage)));
      }
    }
    // Another host device can end this broadcast too. The initiating
    // device keeps control of its own recording and draft review flow.
    ref.listen<AsyncValue<String?>>(liveRoomStatusProvider(room.id), (
      prev,
      next,
    ) {
      if (!mounted || _roomEnded || _endingRoom) return;
      next.whenData((status) {
        if (status != 'ended' && status != 'ended_by_host') return;
        _roomEnded = true;
        // Background tabs may not receive a disposal frame for some time.
        _heartbeat?.cancel();
        _audioReconnectTimer?.cancel();
        unawaited(_voice.disconnectRoom(room.id));
        _showEndedNotice();
        _leaveRoomView();
      });
    });
    // While listener membership is still pending, show a lightweight status
    // bar so the room content is visible instead of a spinner that hides it.
    final membershipRequired = !_effectiveIsHost && !_membershipJoined;
    return Stack(
      children: [
        Positioned.fill(
          child: AbsorbPointer(
            absorbing: membershipRequired || _endingRoom,
            child: _effectiveIsHost
                ? CreatorLiveRoomLayout(
                    room: room,
                    onExitRequest: _handleExitRequest,
                    onEndRequest: () => _endHostRoom(),
                    ending: _endingRoom,
                    onRecordingOperation: (operation) => _recordOperation = operation,
                  )
                : PodbeanLiveRoomLayout(
                    room: room,
                    isHost: false,
                    onExitRequest: _handleExitRequest,
                    audioUnavailable: audioUnavailable,
                  ),
          ),
        ),
        if (_endingRoom)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_roomEnded ? Icons.check_circle_outline : Icons.stop_circle_outlined, size: 36),
                    const SizedBox(height: 12),
                    Text(_roomEnded ? 'Live ended' : 'Ending live…'),
                    if (_roomEnded)
                      TextButton(onPressed: _leaveRoomView, child: const Text('Close')),
                  ],
                ),
              ),
            ),
          ),
        if (membershipRequired)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            right: 12,
            child: Material(
              color: const Color(0xFF25252A),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                child: Row(
                  children: [
                    Icon(
                      _membershipPending
                          ? Icons.hourglass_top_rounded
                          : Icons.lock_outline_rounded,
                      color: Colors.white70,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _membershipPending
                            ? 'Joining the live room…'
                            // Defensive: never force-unwrap the failure
                            // message. A missing message must not crash the
                            // room; fall back to the shared copy.
                            : (_membershipFailureMessage ??
                                  'Could not join this live room'),
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    if (!_membershipPending)
                      TextButton(
                        onPressed: _retryEntry,
                        child: const Text('Retry'),
                      ),
                    IconButton(
                      tooltip: 'Leave live room',
                      onPressed: _handleExitRequest,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (audioUnavailable)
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
                      child: const Text(
                        'Something went wrong. Please try again.',
                        style: TextStyle(color: Colors.white),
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
        if (!_effectiveIsHost && !MediaQuery.disableAnimationsOf(context))
          Positioned(
            right: 0,
            bottom: 108,
            width: 108,
            height: (MediaQuery.sizeOf(context).height * .34)
                .clamp(115.0, 300.0)
                .toDouble(),
            child: FloatingReactionsLayer(
              key: ValueKey(room.id),
              roomId: room.id,
              trayY: .94,
            ),
          ),
        if (!_effectiveIsHost &&
            MediaQuery.viewInsetsOf(context).bottom == 0 &&
            View.of(context).viewInsets.bottom == 0)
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

  void _showEndedNotice() {
    // Keep the status visible across the room pop without blocking navigation.
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.paddingOf(context).top + 12,
        left: 16,
        right: 16,
        child: IgnorePointer(
          child: Center(
            child: Material(
              color: const Color(0xFF203330),
              elevation: 4,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Semantics(
                  liveRegion: true,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.graphic_eq_rounded,
                        size: 18,
                        color: Color(0xFF78E3BF),
                      ),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Live ended',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    Timer(const Duration(seconds: 3), () {
      // A background tab can run this timer before Flutter paints the
      // notice. It still belongs to the overlay even when not mounted.
      entry.remove();
      entry.dispose();
    });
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
