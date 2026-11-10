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
import 'bible/bible.dart';
import 'creator/creator_live_room_layout.dart';
import 'live_data.dart';
import 'live_host_data.dart';
import 'live_host_provider.dart';
import 'live_reaction_provider.dart';
import 'live_recorder.dart';
import 'live_recording_result.dart';
import 'live_room_telemetry_provider.dart';
import 'live_room_session.dart';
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
  bool _ending = false;
  bool _exitPromptOpen = false;
  bool _allowPop = false;
  bool _recordingRecoveryNeeded = false;
  ({List<int> bytes, int durationSeconds, String mimeType})?
  _pendingLocalRecording;
  bool _effectiveIsHost = false;
  bool _stageCanPublish = false;
  int? _stageStatusSyncRoomId;
  int _stageAudioSyncGeneration = 0;
  int _entryGeneration = 0;
  int _membershipAttemptGeneration = 0;
  String? _membershipFailureMessage;
  String? _voiceFailureMessage;
  String _failureMessage = 'Could not connect to the live room.';
  Timer? _heartbeat;
  Timer? _sessionWarningTimer;
  Timer? _sessionEndTimer;
  bool _sessionWarningShown = false;
  late final LiveVoiceNotifier _voice;
  late final LiveRepository _repo;
  late final LiveHostRepository _hostRepo;
  late final LiveCommentNotifier _comments;
  late final LiveReactionNotifier _reactions;
  late final LiveHostNotifier _host;
  late final LiveRoomTelemetryNotifier _telemetry;
  late final ScriptureBroadcastNotifier _scripture;
  late final LiveRoomSessions _sessions;
  final Object _roomLease = Object();
  String? _sessionUserId;
  LiveRoom? get _room => widget.room ?? _resolvedRoom;

  bool _entryIsCurrent(int roomId, int generation) =>
      mounted &&
      generation == _entryGeneration &&
      _sessions.owns(roomId, _roomLease) &&
      ref.read(currentUserProvider)?.id == _sessionUserId;

  @override
  void initState() {
    super.initState();
    _voice = ref.read(liveVoiceProvider.notifier);
    _repo = ref.read(liveRepositoryProvider);
    _hostRepo = ref.read(liveHostRepositoryProvider);
    _comments = ref.read(liveCommentProvider.notifier);
    _reactions = ref.read(liveReactionProvider.notifier);
    _host = ref.read(liveHostProvider.notifier);
    _telemetry = ref.read(liveRoomTelemetryProvider.notifier);
    _scripture = ref.read(scriptureBroadcastProvider.notifier);
    _sessions = ref.read(liveRoomSessionsProvider);
    _sessions.register(_roomLease);
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolveAndEnter());
  }

  Future<void> _resolveAndEnter() async {
    if (!mounted || _roomEnded) return;
    final generation = ++_entryGeneration;
    final entryUserId = ref.read(currentUserProvider)?.id;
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
      await _repo
          .authorizeRoomEntry(liveRoom.id)
          .timeout(_roomOperationTimeout);
      if (!mounted || generation != _entryGeneration) return;
      if (ref.read(currentUserProvider)?.id != entryUserId) return;
      _sessionUserId = entryUserId;
      if (!_sessions.claim(liveRoom.id, _roomLease)) return;
      setState(() {
        _resolvedRoom = liveRoom;
        _roomVisible = true;
        _membershipJoined = false;
        _membershipPending = true;
        _membershipFailureMessage = null;
        _effectiveIsHost = false;
        _resolving = false;
      });

      // Never trust a route argument to grant creator controls. Resolve the
      // actual owner from the persisted room record for every entry path.
      // If the lookup fails (RLS denial, transient error), default to listener
      // mode. The access check above has already authorized the viewer to see
      // the room, so a failed role lookup cannot blank its interface.
      String? ownerId;
      try {
        ownerId = await _repo
            .hostUserId(liveRoom.id)
            .timeout(_roomOperationTimeout);
      } catch (e) {
        debugPrint(
          '[live_room] ownership lookup failed (defaulting to listener): $e',
        );
        ownerId = null;
      }
      if (!_entryIsCurrent(liveRoom.id, generation)) return;
      final user = ref.read(currentUserProvider);
      _effectiveIsHost = user?.id != null && ownerId == user?.id;

      if (_effectiveIsHost) {
        setState(() => _membershipPending = false);
        _heartbeat?.cancel();
        try {
          await _repo.heartbeatRoom(liveRoom.id).timeout(_roomOperationTimeout);
        } catch (error) {
          debugPrint('[live_room] heartbeat failed: $error');
        }
        if (!_entryIsCurrent(liveRoom.id, generation)) return;
        _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
          if (_entryIsCurrent(liveRoom.id, generation) && !_roomEnded) {
            _repo.heartbeatRoom(liveRoom.id).catchError((_) {});
          }
        });
        _startSessionTimers();
      } else {
        await _joinListenerRoom(liveRoom, generation);
        return;
      }
      if (!_entryIsCurrent(liveRoom.id, generation)) return;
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
    if (!_entryIsCurrent(room.id, entryGeneration) ||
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

    final joinRequest = _sessions.writeMembership(
      room.id,
      _roomLease,
      () => _repo.joinRoom(room.id),
    );
    try {
      await joinRequest.timeout(_roomOperationTimeout);
    } catch (error) {
      debugPrint('[live_room] membership join failed: $error');
      if (error is TimeoutException) {
        unawaited(
          joinRequest.then(
            (_) async {
              _membershipMayExist = true;
              if (!_entryIsCurrent(room.id, entryGeneration)) {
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
    if (!_entryIsCurrent(room.id, entryGeneration)) {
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
    if (!_entryIsCurrent(room.id, entryGeneration)) {
      await _leaveRoomSafely(room.id);
      return;
    }
    _membershipAttemptInProgress = false;
    setState(() {
      _membershipPending = false;
      _membershipFailureMessage = null;
      _membershipJoined = true;
    });

    try {
      await _hostRepo
          .cancelRequestToSpeak(room.id)
          .timeout(_roomOperationTimeout);
    } catch (error) {
      debugPrint('[live_room] stale stage request cleanup failed: $error');
    }
    if (!_entryIsCurrent(room.id, entryGeneration)) return;
    _startRoomSubscriptions(room);
    await _connectVoice(room);
  }

  void _startRoomSubscriptions(LiveRoom room) {
    if (!_entryIsCurrent(room.id, _entryGeneration)) return;
    _comments.startListening(room.id, lease: _roomLease);
    _reactions.startListening(room.id, lease: _roomLease);
    _host.startListening(room.id, lease: _roomLease);
    _telemetry.startListening(room.id, lease: _roomLease);
    _scripture.subscribe(room.id, lease: _roomLease);
  }

  Future<void> _leaveRoomSafely(int roomId) async {
    // A repository uses the current JWT. Late cleanup from the old account
    // must not leave the replacement account's membership in the same room.
    final client = SupabaseConfig.tryResolveClient();
    if (client != null && client.auth.currentUser?.id != _sessionUserId) return;
    try {
      await _sessions.writeMembership(
        roomId,
        _roomLease,
        () async {
          if (client != null && client.auth.currentUser?.id != _sessionUserId) {
            return;
          }
          await _repo.leaveRoom(roomId);
        },
      );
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
    if (!_entryIsCurrent(room.id, _entryGeneration) || _roomEnded) return;
    final generation = _entryGeneration;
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
        lease: _roomLease,
      );
      if (!_entryIsCurrent(room.id, generation) || _roomEnded) return;
      final voiceState = ref.read(liveVoiceProvider);
      if (voiceState.status == LiveVoiceStatus.error)
        throw StateError(voiceState.error ?? 'Live audio connection failed');
      if (mounted) setState(() => _voiceFailureMessage = null);
    } catch (e) {
      debugPrint('[live_room] voice connection failed: $e');
      if (mounted && generation == _entryGeneration && !_roomEnded)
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
    if (!mounted ||
        !_roomVisible ||
        _roomEnded ||
        _ending ||
        !_membershipJoined ||
        !_sessions.owns(_room?.id ?? 0, _roomLease) ||
        _effectiveIsHost) {
      return;
    }

    final current = ref.read(liveVoiceProvider);
    final target = _stageCanPublish;
    // Do not skip stage recovery just because the participant has a
    // publish grant. A real speaker must also have an enabled, published mic
    // track; otherwise setPublishEnabled must reconnect and publish it.
    if (current.isReadyForPublishRole(
      target,
      hasRoom: _voice.room != null,
      microphoneWanted: _voice.microphoneWanted,
    )) {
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

  Future<void> _retryVoice() async {
    final room = _room;
    if (room == null ||
        _resolving ||
        _roomEnded ||
        _ending ||
        (!_effectiveIsHost && !_membershipJoined)) {
      return;
    }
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
    _entryGeneration++;
    _membershipAttemptGeneration++;
    _heartbeat?.cancel();
    _sessionWarningTimer?.cancel();
    _sessionEndTimer?.cancel();
    final roomId = _room?.id;
    // Cache handles while mounted; WidgetRef is invalid after dispose.
    // Run state resets after this tree update, and require this route's lease
    // so cleanup cannot disconnect a replacement route (even the same room).
    scheduleMicrotask(() async {
      if (roomId == null || roomId == 0) {
        _sessions.release(0, _roomLease);
        return;
      }
      unawaited(
        _voice.disconnect(expectedRoomId: roomId, expectedLease: _roomLease),
      );
      _comments.stopListening(
        expectedRoomId: roomId,
        expectedLease: _roomLease,
      );
      _reactions.stopListening(
        expectedRoomId: roomId,
        expectedLease: _roomLease,
      );
      _host.stopListening(expectedRoomId: roomId, expectedLease: _roomLease);
      _telemetry.stopListening(
        expectedRoomId: roomId,
        expectedLease: _roomLease,
      );
      _scripture.unsubscribe(expectedRoomId: roomId, expectedLease: _roomLease);
      if (!_effectiveIsHost) await _leaveRoomSafely(roomId);
      _sessions.release(roomId, _roomLease);
    });
    super.dispose();
  }

  Future<void> _handleExitRequest() async {
    if (!mounted || _ending || _exitPromptOpen) return;
    if (!_effectiveIsHost) {
      _leaveScreen();
      return;
    }

    _exitPromptOpen = true;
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

    _exitPromptOpen = false;
    if (!mounted || action == null) return;
    if (action == 'leave') {
      _leaveScreen();
      return;
    }

    _exitPromptOpen = true;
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
    _exitPromptOpen = false;
    if (!mounted || confirmed != true) return;
    await _endHostRoom();
  }

  /// Stops server-side Egress and finalizes its mixed audio before the room is
  /// ended. A 409 means no server recording exists, so local fallback handling
  /// can continue normally.
  Future<int?> _finalizeServerRecordingBeforeEnd(int roomId) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return null;

    dynamic response;
    Object? stopError;
    var stopped = false;
    // Egress may need time to finish writing the MP3 after StopEgress. The
    // function returns HTTP 202 with the retained path while upload is pending,
    // so retry the idempotent stop/status check rather than timing out the call.
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        response = await client.functions
            .invoke(
              'livekit-room-recording',
              body: {'action': 'stop', 'room_id': roomId},
            )
            .timeout(_roomOperationTimeout);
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
        final result = await client.functions
            .invoke(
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
            )
            .timeout(_roomOperationTimeout);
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
          .from('live_audio_rooms')
          .select('"RecordingMetadata"')
          .eq('PublicId', roomId)
          .maybeSingle()
          .timeout(_roomOperationTimeout);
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
          .maybeSingle()
          .timeout(_roomOperationTimeout);
      return episode == null ? null : id;
    } catch (error) {
      debugPrint('[live_room] saved draft lookup failed: $error');
      return null;
    }
  }

  Future<void> _stopBackgroundAudioBeforeEnd(int roomId) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;
    try {
      await client.functions
          .invoke(
            'livekit-background-audio',
            body: {
              'room_id': roomId,
              'url': null,
              'volume': 0.35,
              'is_playing': false,
            },
          )
          .timeout(_roomOperationTimeout);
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
        await client.functions
            .invoke(
              'livekit-room-recording',
              body: {'action': 'end', 'room_id': roomId},
            )
            .timeout(_roomOperationTimeout);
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
    if (roomId == null ||
        !_entryIsCurrent(roomId, _entryGeneration) ||
        !_effectiveIsHost ||
        _roomEnded ||
        _ending) return;
    setState(() => _ending = true);

    // Closing the persisted room is the first critical operation. Recording
    // uploads, music workers, and another host-control request must not keep
    // fresh listeners/tokens entering while the host is trying to end.
    try {
      await _hostRepo.endLive(roomId).timeout(_roomOperationTimeout);
    } catch (error) {
      debugPrint('[live_room] end live failed: $error');
      if (mounted) {
        setState(() => _ending = false);
        _toast(
          'Could not confirm the room ended. Check your connection and retry.',
        );
      }
      if (automatic && mounted) {
        _sessionEndTimer = Timer(const Duration(seconds: 30), () {
          if (mounted && !_roomEnded) unawaited(_endHostRoom(automatic: true));
        });
      }
      return;
    }

    if (!_entryIsCurrent(roomId, _entryGeneration)) return;

    _roomEnded = true;
    _heartbeat?.cancel();
    _sessionWarningTimer?.cancel();
    _sessionEndTimer?.cancel();

    // Snapshot a developer-only local fallback before asynchronous network
    // cleanup. Never stop a newer room's singleton recorder after navigation.
    final recordingRoom = _voice.room;
    if (_sessions.owns(roomId, _roomLease) &&
        recordingRoom != null &&
        identical(LiveRecorder.instance.recordingRoom, recordingRoom)) {
      try {
        _pendingLocalRecording = await LiveRecorder.instance.stop(
          expectedRoom: recordingRoom,
        );
      } catch (error) {
        debugPrint('[live_room] local recording stop failed: $error');
      }
    }

    // DeleteRoom disconnects existing participants promptly; Egress retains
    // its private path and can be stopped/finalized after the room is ended.
    final liveKitRoomClosed = await _closeLiveKitRoom(roomId);
    await _voice.disconnect(expectedRoomId: roomId, expectedLease: _roomLease);
    await _stopBackgroundAudioBeforeEnd(roomId);
    if (!liveKitRoomClosed) {
      _toast(
        'The room ended, but listener disconnection could not be confirmed.',
      );
    }
    await _finishEndedRoomRecording(roomId);
  }

  Future<void> _finishEndedRoomRecording(int roomId) async {
    int? reviewEpisodeId;
    try {
      reviewEpisodeId = await _finalizeServerRecordingBeforeEnd(roomId);
      // A mixed recording always takes precedence over a local mic fallback.
      if (reviewEpisodeId == null && _pendingLocalRecording != null) {
        final recording = _pendingLocalRecording!;
        reviewEpisodeId = await _uploadRecording(
          recording.bytes,
          recording.durationSeconds,
          recording.mimeType,
        );
      }
      _pendingLocalRecording = null;
      reviewEpisodeId ??= await _existingRoomDraftForReview(roomId);
      _recordingRecoveryNeeded = false;
    } catch (error) {
      debugPrint('[live_room] ended-room recording recovery failed: $error');
      _recordingRecoveryNeeded = true;
    }
    if (!mounted) return;
    setState(() => _ending = false);
    if (_recordingRecoveryNeeded) return;
    final reviewPath = recordingReviewPath(reviewEpisodeId);
    if (reviewPath != null) {
      context.pushReplacement(reviewPath);
    } else {
      _leaveScreen();
    }
  }

  Future<void> _retryRecordingRecovery() async {
    final roomId = _room?.id;
    if (!mounted || roomId == null || _ending) return;
    setState(() => _ending = true);
    await _finishEndedRoomRecording(roomId);
  }

  void _leaveScreen() {
    if (!mounted) return;
    _allowPop = true;
    Navigator.of(context).pop();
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
      if (!_effectiveIsHost || userId != _sessionUserId) {
        throw StateError('The recording owner session has changed.');
      }
      final storagePath =
          '$userId/${roomId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      // Record locally into the owner-only bucket from the beginning.
      // No public audio URL exists until the creator chooses Publish.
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
      final result = await client.functions
          .invoke(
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
          )
          .timeout(_roomOperationTimeout);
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
    ref.listen(currentUserProvider, (previous, next) {
      if (previous?.id == next?.id) return;
      _entryGeneration++;
      _stageAudioSyncGeneration++;
      _heartbeat?.cancel();
      _sessionWarningTimer?.cancel();
      _sessionEndTimer?.cancel();
      scheduleMicrotask(_leaveScreen);
    });
    final room = _room;
    if (_roomEnded && _recordingRecoveryNeeded) {
      return PopScope(
        canPop: !_ending,
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: const Text('Live room ended')),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.audio_file_outlined, size: 48),
                    const SizedBox(height: 16),
                    const Text(
                      'Your room has ended. The recording still needs recovery.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 20),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'The saved audio has been kept. Retry here to finish creating your private draft before leaving.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _ending ? null : _retryRecordingRecovery,
                      icon: _ending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      label: Text(
                        _ending
                            ? 'Recovering recording…'
                            : 'Retry recording recovery',
                      ),
                    ),
                    TextButton(
                      onPressed: _ending ? null : _leaveScreen,
                      child: const Text('Leave ended room'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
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
    if (!_roomVisible) {
      // Room resolved but not yet visible (defensive: should not normally happen).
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
    // Auto-close when host ends room
    {
      ref.listen<AsyncValue<String?>>(liveRoomStatusProvider(room.id), (
        prev,
        next,
      ) {
        if (!mounted) return;
        next.whenData((status) {
          if (!_ending &&
              !_roomEnded &&
              (status == 'ended' || status == 'ended_by_host')) {
            _roomEnded = true;
            _toast('The host has ended the live room.');
            _leaveScreen();
          }
        });
      });
    }
    // While listener membership is still pending, show a lightweight status
    // bar so the room content is visible instead of a spinner that hides it.
    final membershipRequired = !_effectiveIsHost && !_membershipJoined;
    return PopScope(
      canPop: _allowPop || (!_effectiveIsHost && !_ending),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_handleExitRequest());
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: AbsorbPointer(
              absorbing: membershipRequired || _ending || _roomEnded,
              child: _effectiveIsHost
                  ? CreatorLiveRoomLayout(
                      room: room,
                      isEnding: _ending,
                      onExitRequest: _handleExitRequest,
                      onEndRequest: () => _endHostRoom(),
                    )
                  : PodbeanLiveRoomLayout(
                      room: room,
                      isHost: false,
                      onExitRequest: _handleExitRequest,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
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
                    onPressed: () =>
                        setState(() => _sessionWarningShown = false),
                    child: const Text(
                      'DISMISS',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
          if (!_effectiveIsHost &&
              !membershipRequired &&
              !_roomEnded &&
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
          if (_ending)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: Semantics(
                    liveRegion: true,
                    child: const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 16),
                            Text('Ending live room and saving recording…'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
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
