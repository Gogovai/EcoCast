import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'package:livekit_client/livekit_client.dart' show Room;

import '../../../core/config/supabase_config.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/avatar.dart';
import '../../../repositories/authentication_repository.dart';
import '../../creator/live_recording_editor_page.dart';
import '../comments/comment_overlay.dart';
import '../comments/comment_input_widget.dart';
import '../comments/comment_models.dart';
import '../bible/bible.dart';
import '../live_data.dart';
import '../live_host_provider.dart';
import '../live_reaction_provider.dart';
import '../live_recorder.dart';
import '../live_recording_result.dart';
import '../live_room_telemetry_provider.dart';
import '../live_voice_service.dart';
import '../widgets/gift_room_event_layer.dart';
import '../widgets/live_room_background_audio.dart';
import '../widgets/share_sheet.dart';
import 'design_tokens.dart';
import 'call_in_requests_screen.dart';
import 'bible_verse_shield_screen.dart';
import 'listener_count_screen.dart';
import 'live_room_settings_screen.dart';

/// Host live room layout matching UXMagic "Host Live Room" frame.
class CreatorLiveRoomLayout extends ConsumerStatefulWidget {
  const CreatorLiveRoomLayout({
    super.key,
    required this.room,
    required this.onExitRequest,
    required this.onEndRequest,
    this.isEnding = false,
  });

  final LiveRoom room;
  final VoidCallback onExitRequest;

  /// The parent owns the full Egress-finalize → room-end → LiveKit-close flow.
  final Future<void> Function() onEndRequest;
  final bool isEnding;

  @override
  ConsumerState<CreatorLiveRoomLayout> createState() =>
      _CreatorLiveRoomLayoutState();
}

class _CreatorLiveRoomLayoutState extends ConsumerState<CreatorLiveRoomLayout> {
  Timer? _elapsedTimer;
  Duration _elapsed = Duration.zero;
  bool _commentExpanded = false;
  bool _commentFocused = false;
  LiveComment? _replyTo;
  DateTime? _recordingStartedAt;
  bool _serverRecordingActive = false;
  bool _recordOperationPending = false;
  Room? _localRecordingRoom;

  bool get _ownsLocalRecording =>
      _localRecordingRoom != null &&
      identical(LiveRecorder.instance.recordingRoom, _localRecordingRoom);

  void _releaseLocalRecording() {
    final room = _localRecordingRoom;
    _localRecordingRoom = null;
    if (room != null) unawaited(LiveRecorder.instance.stop(expectedRoom: room));
  }

  bool _sameRecordingContext(String? ownerId, int roomId) =>
      mounted &&
      ownerId != null &&
      ref.read(currentUserProvider)?.id == ownerId &&
      widget.room.id == roomId;

  @override
  void initState() {
    super.initState();
    ref.listenManual(currentUserProvider.select((user) => user?.id), (
      previous,
      next,
    ) {
      if (previous == next) return;
      _releaseLocalRecording();
      setState(() {
        _recordingStartedAt = null;
        _serverRecordingActive = false;
        _replyTo = null;
      });
    });
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        final startedAt = ref.read(liveRoomTelemetryProvider).stats?.startedAt;
        if (startedAt != null) {
          setState(() => _elapsed = DateTime.now().difference(startedAt));
        }
        // Tick the recording timer too
        if (_recordingStartedAt != null) {
          setState(() {});
        }
      }
    });
  }

  @override
  void didUpdateWidget(covariant CreatorLiveRoomLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room.id == widget.room.id) return;
    _releaseLocalRecording();
    _recordingStartedAt = null;
    _serverRecordingActive = false;
    _replyTo = null;
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _releaseLocalRecording();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final voice = ref.watch(liveVoiceProvider);
    final hostState = ref.watch(liveHostProvider);
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final scripture = ref.watch(scriptureBroadcastProvider);
    final isMicEnabled = voice.micEnabled;
    final stats = telemetry.stats;
    final listeners = stats?.listeners ?? 0;
    final hearts = ref.watch(liveReactionProvider.select((s) => s.total));
    final host = hostState.host;
    final allStage = host?.stage ?? [];
    // Filter out the host from speakers — the host is always shown as the
    // first seat via _StageGridCard, so including them again duplicates them.
    final stageSpeakers = allStage.where((s) => !s.isHost).toList();
    final requests = hostState.requests;
    final room = widget.room;
    final displayedRoom = host?.title.isNotEmpty == true
        ? room.copyWith(title: host!.title)
        : room;

    return Scaffold(
      backgroundColor: CR.background,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          LiveRoomBackgroundAudio(key: ValueKey(room.id)),
          // Backdrop
          _RoomBackdrop(
            coverUrl: host == null ? room.coverUrl : host.coverImageUrl,
          ),
          // Content
          // Bottom inset is owned by the footer dock / comment bar below —
          // adding SafeArea's bottom padding on top of their own safe-area
          // padding (and the composer's) stacked the inset up to 3×.
          SafeArea(
            bottom: false,
            child: Center(
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) => SingleChildScrollView(
                          child: Column(
                            children: [
                              // Header
                              _HostHeader(
                                room: displayedRoom,
                                hostName: room.host.name,
                                hostAvatar: room.host.avatar,
                                requestsCount: requests.length,
                                hearts: hearts,
                                onInboxTap: () => _navigate(
                                  context,
                                  const CallInRequestsScreen(),
                                ),
                                onShareTap: () => _shareRoom(context),
                                onSettingsTap: () => _openSettings(context),
                              ),
                              // Live status row
                              _LiveStatusRow(
                                listeners: listeners,
                                elapsed: _formatDuration(_elapsed),
                                onListenersTap: () => _navigate(
                                  context,
                                  ListenerCountScreen(room: room),
                                ),
                                onTopFansTap: () => _openTopFans(context),
                              ),
                              // Stage scrolls with the room in short windows.
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  CR.sp3,
                                  CR.sp3,
                                  CR.sp3,
                                  0,
                                ),
                                child: _StageGridCard(
                                  hostName: room.host.name.split(' ').first,
                                  hostAvatar: room.host.avatar,
                                  speakers: stageSpeakers,
                                  onCallInTap: () => _navigate(
                                    context,
                                    const CallInRequestsScreen(),
                                  ),
                                ),
                              ),
                              // Scripture card (only when a passage is displayed).
                              if (scripture != null)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    CR.sp3,
                                    CR.sp2,
                                    CR.sp3,
                                    0,
                                  ),
                                  child: _BibleVerseCard(
                                    passage: scripture,
                                    onPrevious: () => _prevVerse(),
                                    onNext: () => _nextVerse(),
                                    onClose: _clearScripture,
                                  ),
                                ),
                              // Chat keeps its own bounded message viewport inside the
                              // room scroller, so short/keyboard windows retain access.
                              SizedBox(
                                height: constraints.maxHeight.clamp(
                                  240.0,
                                  480.0,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    CR.sp3,
                                    CR.sp2,
                                    CR.sp3,
                                    0,
                                  ),
                                  child: _ChatSection(
                                    roomId: room.id,
                                    isHost: true,
                                    onReply: (comment) => setState(() {
                                      _replyTo = comment;
                                      _commentExpanded = true;
                                    }),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Full-width comment bar when typing (mockup style)
                    if (_commentFocused || _commentExpanded)
                      _CommentBar(
                        roomId: room.id,
                        isHost: true,
                        replyToComment: _replyTo,
                        onCancelReply: () => setState(() => _replyTo = null),
                        onFocusChanged: (focused) {
                          setState(() => _commentFocused = focused);
                          if (!focused && !_commentExpanded) {
                            // Keep expanded state if user tapped Comment button
                          }
                        },
                        onClose: () => setState(() {
                          _commentExpanded = false;
                          _commentFocused = false;
                          _replyTo = null;
                        }),
                      )
                    // Footer dock (hidden when comment input is expanded/focused)
                    else
                      _FooterDock(
                        isMicEnabled: isMicEnabled,
                        isEnding: widget.isEnding,
                        isRecordBusy: _recordOperationPending,
                        // Keep the control in sync with the actual local Egress
                        // lifecycle even if the host-state provider is busy or its
                        // IsRecording update is temporarily rejected.
                        isRecording:
                            (host?.isRecording ?? false) ||
                            _recordingStartedAt != null ||
                            _serverRecordingActive ||
                            _ownsLocalRecording,
                        recordingStartedAt: _recordingStartedAt,
                        onCommentTap: () =>
                            setState(() => _commentExpanded = true),
                        onMicTap: () => _toggleMic(),
                        onBibleTap: () => _navigate(
                          context,
                          BibleVerseShieldScreen(roomId: room.id),
                        ),
                        onRecordTap: () => _toggleRecord(),
                        onEndTap: () => _endRoom(context),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Gift events
          GiftRoomEventLayer(roomId: room.id),
        ],
      ),
    );
  }

  void _navigate(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  void _toggleMic() {
    final voice = ref.read(liveVoiceProvider);
    final next = !voice.micEnabled;
    ref.read(liveVoiceProvider.notifier).setMicrophoneEnabled(next);
  }

  Future<void> _toggleRecord() async {
    // Ignore rapid repeat taps while Egress is starting/stopping or a saved
    // recording is being finalized. Duplicate start calls can orphan Egress
    // jobs and make the UI's recording state diverge from the server.
    if (_recordOperationPending || widget.isEnding) return;
    setState(() => _recordOperationPending = true);
    try {
      await _toggleRecordImpl();
    } finally {
      _recordOperationPending = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _toggleRecordImpl() async {
    final ownerId = ref.read(currentUserProvider)?.id;
    final roomId = widget.room.id;
    if (!_sameRecordingContext(ownerId, roomId)) return;
    final host = ref.read(liveHostProvider).host;
    final wasRecording =
        (host?.isRecording ?? false) ||
        _recordingStartedAt != null ||
        _serverRecordingActive ||
        _ownsLocalRecording;
    final client = SupabaseConfig.tryResolveClient();

    if (wasRecording) {
      final elapsed = _recordingStartedAt == null
          ? 0
          : DateTime.now().difference(_recordingStartedAt!).inSeconds;
      // After a page reload the local Egress flag resets, but the room's
      // persisted IsRecording state can still represent an active Egress job.
      if (_serverRecordingActive ||
          ((host?.isRecording ?? false) && !_ownsLocalRecording)) {
        late final String storagePath;
        late final String mimeType;
        var recordingDurationSeconds = elapsed;
        try {
          if (client == null) throw StateError('Supabase unavailable');
          final response = await client.functions.invoke(
            'livekit-room-recording',
            body: {'action': 'stop', 'room_id': roomId},
          );
          if (!_sameRecordingContext(ownerId, roomId)) return;
          final data = response.data;
          // A 202 response includes a reserved path, not yet a playable file.
          // Keep recording controls active until Storage upload completes.
          if (data is Map && data['pending'] == true) {
            if (mounted &&
                context.mounted &&
                _sameRecordingContext(ownerId, roomId)) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Recording is still uploading. Tap Stop Recording again to finish saving.',
                  ),
                ),
              );
            }
            return;
          }
          if (data is! Map || data['ok'] != true) {
            throw StateError(
              data is Map && data['error'] is String
                  ? data['error'] as String
                  : 'LiveKit Egress did not confirm a completed recording.',
            );
          }
          storagePath = data['storage_path'] as String? ?? '';
          mimeType = data['mime_type'] is String
              ? (data['mime_type'] as String)
                    .split(';')
                    .first
                    .trim()
                    .toLowerCase()
              : 'audio/mpeg';
          if (data['duration_seconds'] is num) {
            recordingDurationSeconds = (data['duration_seconds'] as num)
                .round();
          }
          if (storagePath.isEmpty) {
            throw StateError('Server recording did not return a storage path');
          }
        } catch (e) {
          debugPrint('[creator_live] server recording stop failed: $e');
          if (mounted &&
              context.mounted &&
              _sameRecordingContext(ownerId, roomId)) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Could not finish mixed recording. Check LiveKit Egress and retry End Recording.',
                ),
              ),
            );
          }
          return;
        }
        try {
          await _finalizeRecordingPath(
            storagePath,
            recordingDurationSeconds,
            mimeType,
          );
        } catch (e) {
          // Keep the stop control active: the server file is retained and a
          // second stop request can safely retry episode finalization.
          debugPrint(
            '[creator_live] mixed recording episode finalization failed: $e',
          );
          if (mounted &&
              context.mounted &&
              _sameRecordingContext(ownerId, roomId)) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'The mixed audio is saved but not published yet. Tap Stop Recording again to retry finalization.',
                ),
              ),
            );
          }
          return;
        }
        if (!_sameRecordingContext(ownerId, roomId)) return;
        _serverRecordingActive = false;
        await ref.read(liveHostProvider.notifier).setRecording(false);
        if (!_sameRecordingContext(ownerId, roomId)) return;
        setState(() => _recordingStartedAt = null);
      } else {
        final recordingRoom = _localRecordingRoom;
        if (recordingRoom == null) return;
        final result = await LiveRecorder.instance.stop(
          expectedRoom: recordingRoom,
        );
        _localRecordingRoom = null;
        if (!_sameRecordingContext(ownerId, roomId)) return;
        await ref.read(liveHostProvider.notifier).setRecording(false);
        if (!_sameRecordingContext(ownerId, roomId)) return;
        setState(() => _recordingStartedAt = null);
        if (result != null && _sameRecordingContext(ownerId, roomId)) {
          await _handleRecordingSaved(
            result.bytes,
            result.durationSeconds,
            result.mimeType,
          );
        }
      }
      return;
    }

    // Prefer LiveKit Egress: it mixes the host, stage speakers and published
    // background-music track into one server-side audio file.
    var serverStarted = false;
    Object? serverStartError;
    if (client != null) {
      try {
        final response = await client.functions.invoke(
          'livekit-room-recording',
          body: {'action': 'start', 'room_id': roomId},
        );
        final data = response.data;
        serverStarted = data is Map && data['ok'] == true;
        if (!serverStarted) {
          throw StateError('LiveKit server recording did not start');
        }
      } catch (e) {
        serverStartError = e;
        debugPrint('[creator_live] server recording start failed: $e');
      }
    }

    if (!_sameRecordingContext(ownerId, roomId)) {
      if (serverStarted && client?.auth.currentUser?.id == ownerId) {
        try {
          await client!.functions.invoke(
            'livekit-room-recording',
            body: {'action': 'stop', 'room_id': roomId},
          );
        } catch (error) {
          debugPrint('[creator_live] late recording cleanup failed: $error');
        }
      }
      return;
    }
    if (!serverStarted && kReleaseMode) {
      // Production recordings must include the whole room mix (host, guests,
      // and published music). Never silently save a microphone-only substitute.
      if (mounted &&
          context.mounted &&
          _sameRecordingContext(ownerId, roomId)) {
        final detail = serverStartError?.toString();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              detail == null || detail.isEmpty
                  ? 'Mixed recording could not start. Check the LiveKit Egress service and storage configuration, then try again.'
                  : 'Mixed recording could not start: $detail',
            ),
            duration: const Duration(seconds: 8),
          ),
        );
      }
      return;
    }

    if (!serverStarted) {
      // Local capture remains a development fallback only. It cannot capture
      // remote speakers or the server-published background music track.
      final liveKitRoom = ref.read(liveVoiceProvider.notifier).room;
      if (liveKitRoom != null) {
        _localRecordingRoom = liveKitRoom;
        final started = await LiveRecorder.instance.start(liveKitRoom);
        if (!_sameRecordingContext(ownerId, roomId)) {
          await LiveRecorder.instance.stop(expectedRoom: liveKitRoom);
          return;
        }
        if (!started) {
          _localRecordingRoom = null;
          if (mounted &&
              context.mounted &&
              _sameRecordingContext(ownerId, roomId)) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not start local recording.')),
            );
          }
          return;
        }
      } else {
        if (mounted &&
            context.mounted &&
            _sameRecordingContext(ownerId, roomId)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not start recording: LiveKit room unavailable.',
              ),
            ),
          );
        }
        return;
      }
    }
    if (!_sameRecordingContext(ownerId, roomId)) return;
    _serverRecordingActive = serverStarted;
    await ref.read(liveHostProvider.notifier).setRecording(true);
    if (!_sameRecordingContext(ownerId, roomId)) return;
    setState(() => _recordingStartedAt = DateTime.now());
    if (mounted && context.mounted && _sameRecordingContext(ownerId, roomId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            serverStarted ? 'Mixed room recording started' : 'Local microphone recording started (guests/music may be missing)',
          ),
        ),
      );
    }
  }

  /// Uploads local fallback audio into private storage and creates a draft.
  Future<void> _handleRecordingSaved(
    List<int> bytes,
    int duration,
    String mimeType,
  ) async {
    final ownerId = ref.read(currentUserProvider)?.id;
    final roomId = widget.room.id;
    try {
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) throw StateError('Supabase unavailable');
      final normalizedMime = mimeType.split(';').first.trim().toLowerCase();
      final ext = switch (normalizedMime) {
        'audio/webm' => 'webm',
        'audio/ogg' => 'ogg',
        'audio/mp4' => 'm4a',
        'audio/mpeg' => 'mp3',
        'audio/aac' => 'aac',
        'audio/wav' || 'audio/x-wav' => 'wav',
        _ => throw StateError('Unsupported recording format: $normalizedMime'),
      };
      final userId = client.auth.currentUser?.id;
      if (userId == null ||
          userId != ownerId ||
          !_sameRecordingContext(ownerId, roomId)) {
        throw StateError('The recording account changed.');
      }
      final storagePath =
          '$userId/${roomId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await client.storage
          .from('recording-drafts')
          .uploadBinary(
            storagePath,
            Uint8List.fromList(bytes),
            fileOptions: FileOptions(
              upsert: false,
              contentType: normalizedMime,
            ),
          );
      if (!_sameRecordingContext(ownerId, roomId) ||
          client.auth.currentUser?.id != ownerId)
        return;
      await _finalizeRecordingPath(storagePath, duration, mimeType);
    } catch (e) {
      debugPrint('[creator_live] recording upload failed: $e');
      if (mounted &&
          context.mounted &&
          _sameRecordingContext(ownerId, roomId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recording could not be saved. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _finalizeRecordingPath(
    String storagePath,
    int duration,
    String mimeType,
  ) async {
    final ownerId = ref.read(currentUserProvider)?.id;
    final roomId = widget.room.id;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null ||
        !_sameRecordingContext(ownerId, roomId) ||
        client.auth.currentUser?.id != ownerId) {
      throw StateError('The recording account changed.');
    }
    final result = await client.functions.invoke(
      'finalize-live-recording',
      body: {
        'room_id': roomId,
        'storage_path': storagePath,
        'duration': duration,
        'mime_type': mimeType,
        'markers': LiveRecorder.instance.markers
            .map((m) => m.toJson())
            .toList(growable: false),
      },
    );
    final episodeId = finalizedRecordingEpisodeId(result.data);
    if (episodeId == null) {
      final data = result.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
      throw StateError(
        'The recording server did not return a valid episode ID.',
      );
    }
    if (!mounted || !_sameRecordingContext(ownerId, roomId)) return;
    final mins = duration ~/ 60;
    final secs = duration % 60;
    _navigate(context, LiveRecordingEditorPage(episodeId: episodeId));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Recording saved (${mins}m ${secs}s) — edit and publish'),
      ),
    );
  }

  void _prevVerse() {
    final ownerId = ref.read(currentUserProvider)?.id;
    final roomId = widget.room.id;
    final current = ref.read(scriptureBroadcastProvider);
    if (current == null) return;
    final repo = ref.read(bibleRepositoryProvider);
    repo
        .previousVerse(
          version: current.version,
          book: current.book,
          chapter: current.chapter,
          verse: current.verseStart,
        )
        .then((v) async {
          if (v != null &&
              _sameRecordingContext(ownerId, roomId) &&
              identical(ref.read(scriptureBroadcastProvider), current)) {
            final passage = ScripturePassage(
              version: current.version,
              book: current.book,
              chapter: current.chapter,
              verseStart: v.verse,
              verseEnd: v.verse,
              verses: [v],
            );
            await _broadcastScripture(passage);
          }
        })
        .catchError((Object error) {
          debugPrint('[creator_live] previous verse failed: $error');
        });
  }

  void _nextVerse() {
    final ownerId = ref.read(currentUserProvider)?.id;
    final roomId = widget.room.id;
    final current = ref.read(scriptureBroadcastProvider);
    if (current == null) return;
    final repo = ref.read(bibleRepositoryProvider);
    repo
        .nextVerse(
          version: current.version,
          book: current.book,
          chapter: current.chapter,
          verse: current.verseStart,
        )
        .then((v) async {
          if (v != null &&
              _sameRecordingContext(ownerId, roomId) &&
              identical(ref.read(scriptureBroadcastProvider), current)) {
            final passage = ScripturePassage(
              version: current.version,
              book: current.book,
              chapter: current.chapter,
              verseStart: v.verse,
              verseEnd: v.verse,
              verses: [v],
            );
            await _broadcastScripture(passage);
          }
        })
        .catchError((Object error) {
          debugPrint('[creator_live] next verse failed: $error');
        });
  }

  Future<void> _broadcastScripture(ScripturePassage passage) async {
    final broadcaster = ref.read(scriptureBroadcastProvider.notifier);
    final session = broadcaster.roomSession;
    final submitted = await broadcaster.broadcast(passage);
    if (!mounted || session != broadcaster.roomSession || submitted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not broadcast scripture. Check your connection and retry.',
        ),
      ),
    );
  }

  Future<void> _clearScripture() async {
    final broadcaster = ref.read(scriptureBroadcastProvider.notifier);
    final session = broadcaster.roomSession;
    final submitted = await broadcaster.clear();
    if (!mounted || session != broadcaster.roomSession || submitted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not clear the shared scripture. Check your connection and retry.',
        ),
      ),
    );
  }

  void _endRoom(BuildContext context) {
    if (widget.isEnding || _recordOperationPending) return;
    final ownerId = ref.read(currentUserProvider)?.id;
    final roomId = widget.room.id;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CR.card,
        title: const Text('End live room?', style: CR.h2),
        content: const Text(
          'This will end the session for everyone.',
          style: CR.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: CR.bodyBold),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              // Never end the database room directly here. The parent must
              // save any active mixed recording and close LiveKit first.
              if (_sameRecordingContext(ownerId, roomId) &&
                  !widget.isEnding &&
                  !_recordOperationPending) {
                await widget.onEndRequest();
              }
            },
            child: const Text(
              'End',
              style: TextStyle(
                color: CR.primaryText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openSettings(BuildContext context) {
    _navigate(
      context,
      LiveRoomSettingsScreen(
        room: widget.room,
        onExitRequest: widget.onExitRequest,
        onEndRequest: widget.onEndRequest,
      ),
    );
  }

  void _openTopFans(BuildContext context) {
    // Navigate to listener count which shows the audience list
    _navigate(context, ListenerCountScreen(room: widget.room));
  }

  void _shareRoom(BuildContext context) {
    showShareSheet(
      context,
      roomId: widget.room.id,
      roomTitle: widget.room.title,
    );
  }
}

// ─── Room Backdrop ──────────────────────────────────────────

class _RoomBackdrop extends StatelessWidget {
  const _RoomBackdrop({this.coverUrl});

  final String? coverUrl;

  @override
  Widget build(BuildContext context) {
    if (coverUrl == null || coverUrl!.isEmpty) {
      return Container(color: CR.background);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        AppNetworkImage(url: coverUrl!, fit: BoxFit.cover),
        Container(color: CR.background.withValues(alpha: 0.8)),
      ],
    );
  }
}

// ─── Host Header ────────────────────────────────────────────

class _HostHeader extends StatelessWidget {
  const _HostHeader({
    required this.room,
    required this.hostName,
    required this.hostAvatar,
    required this.requestsCount,
    required this.hearts,
    required this.onInboxTap,
    required this.onShareTap,
    required this.onSettingsTap,
  });

  final LiveRoom room;
  final String hostName;
  final String hostAvatar;
  final int requestsCount;
  final int hearts;
  final VoidCallback onInboxTap;
  final VoidCallback onShareTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(CR.sp3, CR.sp2, CR.sp3, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Host pill
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: CR.card,
                borderRadius: BorderRadius.circular(CR.radiusPill),
                border: Border.all(color: CR.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A000000),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: CR.primary, width: 1.5),
                    ),
                    child: ClipOval(
                      child: Avatar(photoId: hostAvatar, size: 40),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      room.title,
                      style: const TextStyle(
                        fontFamily: CR.font,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CR.cardForeground,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: CR.sp2),
          // Right column
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Icon row
              Row(
                children: [
                  _CircleIconButton(
                    icon: Icons.settings,
                    semanticLabel: 'Live room settings',
                    onTap: onSettingsTap,
                  ),
                  const SizedBox(width: CR.sp1),
                  _CircleIconButton(
                    icon: Icons.inbox,
                    semanticLabel: 'Call-in requests',
                    badge: requestsCount,
                    onTap: onInboxTap,
                  ),
                  const SizedBox(width: CR.sp1),
                  _CircleIconButton(
                    icon: Icons.share,
                    semanticLabel: 'Share live room',
                    onTap: onShareTap,
                  ),
                ],
              ),
              const SizedBox(height: CR.sp1),
              // Stat pills
              Row(
                children: [
                  _StatPill(
                    icon: Icons.favorite,
                    color: CR.primary,
                    value: formatCount(hearts),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Live Status Row ────────────────────────────────────────

class _LiveStatusRow extends StatelessWidget {
  const _LiveStatusRow({
    required this.listeners,
    required this.elapsed,
    required this.onListenersTap,
    required this.onTopFansTap,
  });

  final int listeners;
  final String elapsed;
  final VoidCallback onListenersTap;
  final VoidCallback onTopFansTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(CR.sp3, CR.sp2, CR.sp3, 0),
      child: Wrap(
        spacing: CR.sp1,
        runSpacing: CR.sp1,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Top Fans pill
          _PillButton(
            semanticLabel: 'Top fans',
            onPressed: onTopFansTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '♛',
                  style: TextStyle(fontSize: 12, color: CR.primaryText),
                ),
                const SizedBox(width: 3),
                const Text(
                  'Top Fans',
                  style: TextStyle(
                    fontFamily: CR.font,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: CR.cardForeground,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: CR.sp1),
          // Listener count pill
          _PillButton(
            semanticLabel: 'Listeners in the room',
            onPressed: onListenersTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.people, size: 13, color: CR.primaryText),
                const SizedBox(width: 3),
                Text(
                  formatCount(listeners),
                  style: const TextStyle(
                    fontFamily: CR.font,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: CR.cardForeground,
                  ),
                ),
              ],
            ),
          ),
          // Timer
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: CR.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: CR.sp1),
              Text(
                elapsed,
                style: const TextStyle(
                  fontFamily: CR.font,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: CR.cardForeground,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Stage Grid Card ────────────────────────────────────────

class _StageGridCard extends StatelessWidget {
  const _StageGridCard({
    required this.hostName,
    required this.hostAvatar,
    required this.speakers,
    required this.onCallInTap,
  });

  final String hostName;
  final String hostAvatar;
  final List<LiveSpeaker> speakers;
  final VoidCallback onCallInTap;

  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[
      // Host seat
      _StageSeat(
        avatar: hostAvatar,
        name: hostName,
        isHost: true,
        hasMic: true,
      ),
    ];

    // Speaker seats
    for (final s in speakers) {
      cells.add(
        _StageSeat(
          avatar: s.avatar,
          name: s.name.split(' ').first,
          isHost: false,
          hasMic: true,
        ),
      );
    }

    // Empty seats — all say "Call in", no red styling until someone joins
    final emptyCount = 10 - cells.length;
    for (var i = 0; i < emptyCount; i++) {
      cells.add(_StageSeat(isEmpty: true, name: 'Call in', onTap: onCallInTap));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: CR.sp1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LIVE STAGE',
            style: TextStyle(
              fontFamily: CR.font,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: CR.primaryText,
              letterSpacing: 0.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${speakers.length + 1} voices in conversation',
            style: const TextStyle(
              fontFamily: CR.font,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: CR.cardForeground,
            ),
          ),
          const SizedBox(height: CR.sp1),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: MediaQuery.sizeOf(context).width < 360 ? 4 : 5,
              crossAxisSpacing: 4,
              mainAxisSpacing: 6,
              mainAxisExtent:
                  42 + 18 * MediaQuery.textScalerOf(context).scale(1),
            ),
            itemCount: cells.length,
            itemBuilder: (_, i) => cells[i],
          ),
        ],
      ),
    );
  }
}

class _StageSeat extends StatelessWidget {
  const _StageSeat({
    this.avatar,
    this.name = '',
    this.isHost = false,
    this.hasMic = false,
    this.isEmpty = false,
    this.onTap,
  });

  final String? avatar;
  final String name;
  final bool isHost;
  final bool hasMic;
  final bool isEmpty;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (isEmpty)
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: CR.secondary,
                      shape: BoxShape.circle,
                      border: Border.all(color: CR.border),
                    ),
                    child: const Icon(
                      Icons.mic_none,
                      size: 14,
                      color: CR.mutedForeground,
                    ),
                  )
                else
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: CR.primary, width: 1.5),
                    ),
                    child: ClipOval(
                      child: Avatar(photoId: avatar ?? '', size: 32),
                    ),
                  ),
                // HOST tag
                if (isHost)
                  Positioned(
                    top: -5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: CR.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: const Text(
                        'HOST',
                        style: TextStyle(
                          fontFamily: CR.font,
                          fontSize: 6,
                          fontWeight: FontWeight.w700,
                          color: CR.primaryForeground,
                        ),
                      ),
                    ),
                  ),
                // Mic badge
                if (hasMic && !isEmpty)
                  Positioned(
                    bottom: -2,
                    right: -2,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: const BoxDecoration(
                        color: CR.tertiary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.mic,
                        size: 8,
                        color: CR.tertiaryForeground,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            name,
            style: const TextStyle(
              fontFamily: CR.font,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: CR.cardForeground,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ─── Bible Verse Card ───────────────────────────────────────

class _BibleVerseCard extends StatelessWidget {
  const _BibleVerseCard({
    required this.passage,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
  });

  final ScripturePassage? passage;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CR.sp3),
      decoration: CR.cardShadowDec(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'BIBLE VERSE',
                style: TextStyle(
                  fontFamily: CR.font,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: CR.primaryText,
                  letterSpacing: 0.1,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.menu_book, size: 16, color: CR.primaryText),
                  const SizedBox(width: CR.sp2),
                  GestureDetector(
                    onTap: onClose,
                    child: const Icon(
                      Icons.close,
                      size: 16,
                      color: CR.primaryText,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: CR.sp2),
          if (passage != null) ...[
            Text(
              '"${passage!.fullText}"',
              style: const TextStyle(
                fontFamily: CR.font,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: CR.cardForeground,
                height: 1.4,
              ),
            ),
            const SizedBox(height: CR.sp1),
            Text(passage!.reference, style: CR.caption),
          ] else
            Text('No verse displayed', style: CR.caption),
          const SizedBox(height: CR.sp2),
          Container(
            padding: const EdgeInsets.only(top: CR.sp2),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: CR.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _NavButton(
                    label: 'Previous',
                    icon: Icons.arrow_left,
                    onTap: onPrevious,
                  ),
                ),
                const SizedBox(width: CR.sp2),
                Expanded(
                  child: _NavButton(
                    label: 'Next',
                    icon: Icons.arrow_right,
                    onTap: onNext,
                    iconAfter: true,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Chat Section ───────────────────────────────────────────

class _ChatSection extends ConsumerWidget {
  const _ChatSection({
    required this.roomId,
    required this.isHost,
    required this.onReply,
  });

  final int roomId;
  final bool isHost;
  final ValueChanged<LiveComment> onReply;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'Live chat',
                style: CR.h2,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Moderate live chat'),
                  content: const Text(
                    'Press and hold a chat message to pin or delete it, or to '
                    'mute or block its author.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Got it'),
                    ),
                  ],
                ),
              ),
              child: const Text(
                'Moderate',
                style: TextStyle(
                  fontFamily: CR.font,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: CR.primaryText,
                ),
              ),
            ),
          ],
        ),
        Expanded(
          child: LiveCommentOverlay(
            roomId: roomId,
            currentUserId: user?.id ?? '',
            isHost: isHost,
            isModerator: isHost,
            maxVisible: 0,
            commentLifetime: Duration.zero,
            bottomOffset: 8,
            onReplyToComment: onReply,
          ),
        ),
      ],
    );
  }
}

// ─── Full-width comment bar (mockup style) ─────────────────

class _CommentBar extends ConsumerWidget {
  const _CommentBar({
    required this.roomId,
    required this.isHost,
    required this.replyToComment,
    required this.onCancelReply,
    required this.onFocusChanged,
    required this.onClose,
  });

  final int roomId;
  final bool isHost;
  final LiveComment? replyToComment;
  final VoidCallback onCancelReply;
  final ValueChanged<bool> onFocusChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final keyboardVisible =
        MediaQuery.viewInsetsOf(context).bottom > 0 ||
        View.of(context).viewInsets.bottom > 0;
    return Container(
      // Bottom safe-area: owned by CommentInputWidget (which drops it while
      // the keyboard is open) — do not add MediaQuery's bottom inset again.
      padding: const EdgeInsets.fromLTRB(CR.sp2, CR.sp1, CR.sp2, CR.sp1),
      decoration: const BoxDecoration(
        color: CR.background,
        border: Border(top: BorderSide(color: CR.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: CommentInputWidget(
              roomId: roomId,
              currentUserId: user?.id ?? '',
              currentUserName: user?.displayName ?? '',
              currentUserAvatar: user?.avatarUrl ?? '',
              currentUserRole: isHost
                  ? CommentAuthorRole.host
                  : CommentAuthorRole.viewer,
              replyToComment: replyToComment,
              onCancelReply: onCancelReply,
              roomJoined: true,
              onFocusChanged: onFocusChanged,
            ),
          ),
          if (!keyboardVisible) ...[
            LiveComposerActionButtons(roomId: roomId),
            const SizedBox(width: CR.sp2),
            GestureDetector(
              onTap: onClose,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: CR.secondary,
                  shape: BoxShape.circle,
                  border: Border.all(color: CR.border),
                ),
                child: const Icon(
                  Icons.close,
                  size: 16,
                  color: CR.cardForeground,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Footer Dock ────────────────────────────────────────────

class _FooterDock extends StatelessWidget {
  const _FooterDock({
    required this.isMicEnabled,
    required this.isRecording,
    this.isEnding = false,
    this.isRecordBusy = false,
    this.recordingStartedAt,
    required this.onCommentTap,
    required this.onMicTap,
    required this.onBibleTap,
    required this.onRecordTap,
    required this.onEndTap,
  });

  final bool isMicEnabled;
  final bool isRecording;
  final bool isEnding;
  final bool isRecordBusy;
  final DateTime? recordingStartedAt;
  final VoidCallback onCommentTap;
  final VoidCallback onMicTap;
  final VoidCallback onBibleTap;
  final VoidCallback onRecordTap;
  final VoidCallback onEndTap;

  String _recordingLabel() {
    if (!isRecording || recordingStartedAt == null) return 'Record';
    final d = DateTime.now().difference(recordingStartedAt!);
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        CR.sp2,
        CR.sp2,
        CR.sp2,
        CR.sp2 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: CR.background,
        border: Border(top: BorderSide(color: CR.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _DockButton(
              icon: Icons.message,
              label: 'Comment',
              onTap: onCommentTap,
            ),
          ),
          Expanded(
            child: _DockButton(
              icon: isMicEnabled ? Icons.mic : Icons.mic_off,
              label: isMicEnabled ? 'Mic' : 'Muted',
              isActive: isMicEnabled,
              onTap: onMicTap,
            ),
          ),
          Expanded(
            child: _DockButton(
              icon: Icons.menu_book,
              label: 'Bible',
              onTap: onBibleTap,
            ),
          ),
          Expanded(
            child: _DockButton(
              icon: Icons.circle,
              label: isRecordBusy ? 'Saving…' : _recordingLabel(),
              iconColor: isRecording ? Colors.red : CR.primary,
              isActive: isRecording,
              onTap: isEnding || isRecordBusy ? null : onRecordTap,
            ),
          ),
          Expanded(
            child: _DockButton(
              icon: Icons.power_settings_new,
              label: isEnding ? 'Ending…' : 'End',
              isDestructive: true,
              onTap: isEnding || isRecordBusy ? null : onEndTap,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Shared small widgets ───────────────────────────────────

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String semanticLabel;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Keeps the compact 32pt visual while the tap target is padded out to the
    // 44pt minimum — small icon buttons are the classic mis-tap.
    return SizedBox(
      width: 44,
      height: 44,
      child: Center(
        child: CRCircleButton(
          icon: icon,
          size: 32,
          iconSize: 15,
          semanticLabel: semanticLabel,
          tooltip: semanticLabel,
          badge: badge,
          onPressed: onTap,
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.color,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: CR.card,
        borderRadius: BorderRadius.circular(CR.radiusPill),
        border: Border.all(color: CR.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3),
          Text(
            value,
            style: const TextStyle(
              fontFamily: CR.font,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: CR.cardForeground,
            ),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.child,
    required this.onPressed,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return CRPressable(
      onTap: onPressed,
      semanticLabel: semanticLabel,
      borderRadius: CR.radiusPill,
      color: CR.card,
      borderColor: CR.border,
      minHeight: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: child,
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.iconAfter = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool iconAfter;

  @override
  Widget build(BuildContext context) {
    return CRButton(
      label: label,
      icon: icon,
      iconTrailing: iconAfter,
      variant: CRButtonVariant.secondary,
      expand: true,
      onPressed: onTap,
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isActive = false,
    this.isDestructive = false,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool isActive;
  final bool isDestructive;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final bg = isDestructive || isActive ? CR.primary : CR.card;
    final fg = isDestructive || isActive
        ? CR.primaryForeground
        : CR.cardForeground;
    final ic = iconColor ?? (isActive ? CR.primaryForeground : CR.primaryText);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: CRPressable(
        onTap: onTap,
        semanticLabel: label,
        tooltip: label,
        borderRadius: CR.radiusButton,
        color: bg,
        borderColor: (isDestructive || isActive) ? null : CR.border,
        minHeight: 44,
        expand: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: ic),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: CR.font,
                fontSize: 9,
                fontWeight: isDestructive ? FontWeight.w700 : FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Utilities ──────────────────────────────────────────────

String formatCount(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}
