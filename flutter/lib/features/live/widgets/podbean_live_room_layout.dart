import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../repositories/authentication_repository.dart';
import '../../../repositories/live_host_repository.dart';
import '../../../repositories/podcast_repository.dart' show photoIdFromUrl;
import '../bible/bible.dart';
import '../comments/comments.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import '../live_reaction_provider.dart';
import '../live_room_telemetry_provider.dart';
import '../widgets/reaction_fab.dart';
import '../live_stage_provider.dart';
import '../live_voice_service.dart';
import '../room_gift_totals_provider.dart';
import 'live_room_background_audio.dart';
import 'creator_live_control_panel.dart';
import 'floating_reactions_layer.dart';
import '../creator/design_tokens.dart';

// ── Design tokens from the UI reference ────────────────────────────────────
class _Live {
  static const bg = Color(0xFF000000);
  static const surface = Color(0xFF1A1A1A);
  static const surfaceMuted = Color(0xFF2C2C2E);
  static const border = Color(0xFF2A2A2A);
  static const red = Color(0xFFE63946);
  static const textPrimary = Colors.white;
  static const textSecondary = Color(0xFF8E8E93);
  static const textTertiary = Color(0xFF636366);
}

class PodbeanLiveRoomLayout extends ConsumerStatefulWidget {
  const PodbeanLiveRoomLayout({
    super.key,
    required this.room,
    required this.isHost,
    required this.onExitRequest,
  });
  final LiveRoom room;
  final bool isHost;
  final VoidCallback onExitRequest;
  @override
  ConsumerState<PodbeanLiveRoomLayout> createState() =>
      _PodbeanLiveRoomLayoutState();
}

class _PodbeanLiveRoomLayoutState extends ConsumerState<PodbeanLiveRoomLayout> {
  LiveComment? _replyTo;
  bool _chatVisible = true;
  bool _showStats = false;
  bool _showGreeting = false; // Default to hidden, only show if host sets a message and user hasn't dismissed
  bool _greetingDismissed = false;
  bool _hasRefreshedCover = false;
  final Set<String> _knownRequestIds = <String>{};
  bool _requestsInitialized = false;
  bool _voiceRoleChangePending = false;
  DateTime? _lastStagePublishAttemptAt;
  Timer? _greetingTimer;
  Timer? _coverRefreshTimer;
  RealtimeChannel? _inviteChannel;
  String? _refreshedCoverUrl;
  String get _userId => ref.read(currentUserProvider)?.id ?? '';
  String get _userName => ref.read(currentUserProvider)?.displayName ?? '';
  String get _userAvatar =>
      photoIdFromUrl(ref.read(currentUserProvider)?.avatarUrl ?? '');
  @override
  void initState() {
    super.initState();
    // Only show greeting if host has set a message and user hasn't dismissed it
    final host = ref.read(liveHostProvider).host;
    if (!widget.isHost &&
        host?.greetingMessage.trim().isNotEmpty == true &&
        host?.greetingMessage !=
            'Welcome to the room — settle in and share what you notice.') {
      _showGreeting = true;
      _greetingTimer = Timer(const Duration(seconds: 15), () {
        if (mounted)
          setState(() {
            _showGreeting = false;
          });
      });
    }
    // Periodically refresh the room cover URL so backdrop changes made by
    // the creator propagate to listeners without rejoining.
    _coverRefreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _refreshCoverUrl();
    });
    _refreshCoverUrl();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        ref.read(scriptureBroadcastProvider.notifier).subscribe(widget.room.id);
    });
  }

  @override
  void dispose() {
    _greetingTimer?.cancel();
    _coverRefreshTimer?.cancel();
    _inviteChannel?.unsubscribe();
    super.dispose();
  }

  void _dismissGreeting() {
    if (mounted) {
      setState(() {
        _showGreeting = false;
        _greetingDismissed = true;
      });
    }
  }

  void _presentGreeting() {
    if (!mounted || _greetingDismissed) return;
    _greetingTimer?.cancel();
    setState(() => _showGreeting = true);
    _greetingTimer = Timer(const Duration(seconds: 15), () {
      if (mounted) setState(() => _showGreeting = false);
    });
  }

  Future<void> _refreshCoverUrl() async {
    try {
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) return;
      final row = await client
          .from('live_audio_rooms')
          .select('"CoverImageUrl"')
          .eq('PublicId', widget.room.id)
          .maybeSingle();
      final url = row?['CoverImageUrl'] as String?;
      if (mounted && (!_hasRefreshedCover || url != _refreshedCoverUrl)) {
        setState(() {
          _refreshedCoverUrl = url;
          _hasRefreshedCover = true;
        });
      }
    } catch (_) {}
  }

  void _ensureVoiceMatchesStage(
    LiveStageStatus? stage,
    LiveVoiceState voice,
    bool isHost,
    List<LiveSpeaker> roomSpeakers,
  ) {
    final userId = ref.read(currentUserProvider)?.id;
    final myStageRows = roomSpeakers.where((speaker) => speaker.id == userId);
    final mutedOnStage = myStageRows.any(
      (speaker) => speaker.isMuted || speaker.isForceMuted,
    );
    final shouldPublish =
        isHost || (stage?.status == StageStatus.speaker && !mutedOnStage);
    final notifier = ref.read(liveVoiceProvider.notifier);
    final user = ref.read(currentUserProvider);

    if (shouldPublish) {
      if (!voice.canPublish || !voice.isConnected) {
        final last = _lastStagePublishAttemptAt;
        final now = DateTime.now();
        if (last != null && now.difference(last) < const Duration(seconds: 8)) {
          return;
        }
        _lastStagePublishAttemptAt = now;
        if (user == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          notifier.connect(widget.room.id, canPublish: true, user: user);
        });
      }
      return;
    }

    // Revoking stage access must revoke the LiveKit publish grant too. Merely
    // hiding the microphone button leaves an approved speaker's published mic
    // active after the host demotes them.
    if (voice.canPublish &&
        stage != null &&
        !shouldPublish &&
        !_voiceRoleChangePending) {
      if (user == null) return;
      _voiceRoleChangePending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          _voiceRoleChangePending = false;
          return;
        }
        try {
          await notifier.setMicrophoneEnabled(false);
          await notifier.connect(widget.room.id, canPublish: false, user: user);
        } finally {
          _voiceRoleChangePending = false;
        }
      });
      return;
    }

    if (!voice.isConnected && voice.status == LiveVoiceStatus.idle) {
      if (user == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        notifier.connect(widget.room.id, canPublish: false, user: user);
      });
    }
  }

  void _toggleMic() {
    final voice = ref.read(liveVoiceProvider);
    ref
        .read(liveVoiceProvider.notifier)
        .setMicrophoneEnabled(!voice.micEnabled);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(currentUserProvider);
    ref.listen(liveHostProvider, (previous, next) {
      final greeting = next.host?.greetingMessage.trim() ?? '';
      final isLegacyGreeting =
          greeting ==
          'Welcome to the room — settle in and share what you notice.';
      if (!widget.isHost &&
          greeting.isNotEmpty &&
          !isLegacyGreeting &&
          greeting != previous?.host?.greetingMessage) {
        _presentGreeting();
      }
    });
    final hostState = ref.watch(liveHostProvider);
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    // Telemetry is enhancement data, not a prerequisite for rendering the
    // room. Realtime/RLS failures and web builds can legitimately leave it
    // unavailable while the room, chat, and controls are still usable.
    final stats = telemetry.stats;
    final stage = ref.watch(liveStageStatusProvider(widget.room.id)).value;
    final voice = ref.watch(liveVoiceProvider);
    final currentCoverUrl = hostState.host == null
        ? (_hasRefreshedCover ? _refreshedCoverUrl : widget.room.coverUrl)
        : hostState.host!.coverImageUrl;
    final displayedRoom = hostState.host?.title.isNotEmpty == true
        ? widget.room.copyWith(title: hostState.host!.title)
        : widget.room;
    _ensureVoiceMatchesStage(
      stage,
      voice,
      widget.isHost,
      hostState.host?.stage ?? const <LiveSpeaker>[],
    );
    if (widget.isHost)
      _watchHostRequests(hostState.requests);
    else
      _watchListenerInvites();
    final voiceSpeaking = voice.speaking;
    final List<LiveSpeaker>? speakers = stats == null
        ? null
        : [
            for (final s in stats.speakers)
              s.speaking || voiceSpeaking.contains(s.id)
                  ? s.copyWith(speaking: true)
                  : s,
          ];
    void toggleStats() => setState(() {
      _showStats = !_showStats;
    });
    return Scaffold(
      backgroundColor: _Live.bg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: SizedBox.expand(
          child: Stack(
            children: [
              LiveRoomBackgroundAudio(key: ValueKey(widget.room.id)),
              Positioned.fill(child: _RoomBackdrop(coverUrl: currentCoverUrl)),
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) => constraints.maxWidth >= 900
                      ? _DesktopRoom(
                          room: displayedRoom,
                          stats: stats,
                          hostState: hostState.host,
                          speakers: speakers,
                          isHost: widget.isHost,
                          showStats: _showStats,
                          onToggleStats: toggleStats,
                          voice: voice,
                          stage: stage,
                          userId: _userId,
                          userName: _userName,
                          userAvatar: _userAvatar,
                          replyTo: _replyTo,
                          chatVisible: _chatVisible,
                          showGreeting: _showGreeting,
                          onDismissGreeting: _dismissGreeting,
                          onReply: (c) => setState(() {
                            _replyTo = c;
                          }),
                          onCancelReply: () => setState(() {
                            _replyTo = null;
                          }),
                          onExit: widget.onExitRequest,
                          onToggleChat: () => setState(() {
                            _chatVisible = !_chatVisible;
                          }),
                          onRequestStage: _requestStage,
                          onCancelStage: _cancelStage,
                          onLeaveStage: _leaveStage,
                          onToggleMic: _toggleMic,
                        )
                      : _MobileRoom(
                          room: displayedRoom,
                          stats: stats,
                          hostState: hostState.host,
                          speakers: speakers,
                          isHost: widget.isHost,
                          showStats: _showStats,
                          onToggleStats: toggleStats,
                          voice: voice,
                          stage: stage,
                          userId: _userId,
                          userName: _userName,
                          userAvatar: _userAvatar,
                          replyTo: _replyTo,
                          showGreeting: _showGreeting,
                          onDismissGreeting: _dismissGreeting,
                          onReply: (c) => setState(() {
                            _replyTo = c;
                          }),
                          onCancelReply: () => setState(() {
                            _replyTo = null;
                          }),
                          onExit: widget.onExitRequest,
                          onToggleChat: () => setState(() {
                            _chatVisible = !_chatVisible;
                          }),
                          onRequestStage: _requestStage,
                          onCancelStage: _cancelStage,
                          onLeaveStage: _leaveStage,
                          onToggleMic: _toggleMic,
                        ),
                ),
              ),
              if (!widget.isHost)
                Positioned.fill(
                  child: FloatingReactionsLayer(roomId: widget.room.id),
                ),
              if (voice.needsAudioUnlock)
                const Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: _AudioUnlockBanner(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _watchHostRequests(List<SpeakerRequest> requests) {
    // Speaker-request notifications contain a host-only action. Never expose
    // the creator control panel to listeners through a snackbar deep action.
    if (!widget.isHost) return;
    if (!_requestsInitialized) {
      _knownRequestIds.addAll(requests.map((r) => r.id));
      _requestsInitialized = true;
      return;
    }
    for (final request in requests) {
      if (_knownRequestIds.add(request.id) && mounted)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 5),
              content: Row(
                children: [
                  _Avatar(id: request.avatar, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${request.name} wants to join the stage'),
                  ),
                  TextButton(
                    onPressed: () =>
                        showCreatorLiveControlPanel(context, room: widget.room),
                    child: const Text('VIEW'),
                  ),
                ],
              ),
            ),
          );
        });
    }
  }

  void _watchListenerInvites() {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;
    if (_inviteChannel != null) return;
    _inviteChannel = client.channel('invites:${widget.room.id}');
    _inviteChannel
        ?.onBroadcast(
          event: 'stage_invite',
          callback: (payload) {
            try {
              final data = Map<String, dynamic>.from(payload as Map);
              final targetUserId = data['userId'] as String?;
              final hostName = data['hostName'] as String? ?? 'The host';
              if (targetUserId != null && targetUserId == _userId && mounted) {
                _showInviteNotification(hostName);
              }
            } catch (_) {}
          },
        )
        .subscribe();
  }

  void _showInviteNotification(String hostName) {
    final snackBar = SnackBar(
      duration: const Duration(seconds: 15),
      behavior: SnackBarBehavior.floating,
      content: Row(
        children: [
          const Icon(Icons.record_voice_over, color: _Live.red, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text('$hostName invited you to join the stage')),
        ],
      ),
      action: SnackBarAction(
        label: 'Accept',
        textColor: _Live.red,
        onPressed: () {
          _acceptInvite();
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
        },
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(snackBar);
    Timer(const Duration(seconds: 15), () {
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
  }

  Future<void> _requestStage() async {
    final stage = ref.read(liveStageStatusProvider(widget.room.id)).value;
    final onStage = stage?.status == StageStatus.speaker;
    final alreadyPending = stage?.status == StageStatus.pending;
    if (onStage) {
      _toast('You are on stage.');
      return;
    }
    if (alreadyPending) {
      _toast('Your request to speak is already pending.');
      return;
    }
    try {
      await ref.read(liveHostRepositoryProvider).requestToSpeak(widget.room.id);
      _toast('Request sent. Waiting for the host.');
    } catch (error) {
      final message = error.toString();
      final normalized = message
          .replaceFirst('Exception: ', '')
          .replaceFirst('Bad state: ', '');
      _toast(
        normalized.isNotEmpty ? normalized : 'Could not send your request.',
      );
    }
  }

  Future<void> _acceptInvite() async {
    final stage = ref.read(liveStageStatusProvider(widget.room.id)).value;
    if (stage?.status == StageStatus.speaker) {
      _toast('You are on stage.');
      return;
    }
    if (stage?.status != StageStatus.pending) {
      _toast('No pending stage action for you right now.');
      return;
    }
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    try {
      await ref
          .read(liveVoiceProvider.notifier)
          .connect(widget.room.id, canPublish: true, user: user);
      final voice = ref.read(liveVoiceProvider);
      if (!voice.isConnected || !voice.canPublish) {
        _toast(voice.error ?? 'Could not connect audio.');
        return;
      }
      _toast('Joined the stage.');
    } catch (error) {
      _toast(_normalizeToast(error));
    }
  }

  String _normalizeToast(Object error) {
    final raw = error.toString();
    final cleaned = raw
        .replaceFirst('Exception: ', '')
        .replaceFirst('Bad state: ', '');
    return cleaned.isNotEmpty ? cleaned : 'Could not complete that action.';
  }

  Future<void> _cancelStage() async {
    final stage = ref.read(liveStageStatusProvider(widget.room.id)).value;
    if (stage?.status != StageStatus.pending) {
      _toast('No pending request to cancel.');
      return;
    }
    try {
      await ref
          .read(liveHostRepositoryProvider)
          .cancelRequestToSpeak(widget.room.id);
      _toast('Stage request cancelled.');
    } catch (error) {
      _toast(_normalizeToast(error));
    }
  }

  Future<void> _leaveStage() async {
    final stage = ref.read(liveStageStatusProvider(widget.room.id)).value;
    if (stage?.status != StageStatus.speaker) {
      _toast('You are not on stage.');
      return;
    }
    try {
      await ref.read(liveHostRepositoryProvider).leaveStage(widget.room.id);
      _toast('You left the stage.');
    } catch (error) {
      _toast(_normalizeToast(error));
    }
  }

  void _toast(String text) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
        );
  }
}

// ── Mobile Room ────────────────────────────────────────────────────────────
class _MobileRoom extends StatelessWidget {
  const _MobileRoom({
    required this.room,
    required this.stats,
    required this.hostState,
    required this.speakers,
    required this.isHost,
    required this.voice,
    required this.stage,
    required this.userId,
    required this.userName,
    required this.userAvatar,
    required this.replyTo,
    required this.showGreeting,
    required this.onDismissGreeting,
    required this.onReply,
    required this.onCancelReply,
    required this.onExit,
    required this.onToggleChat,
    required this.onRequestStage,
    required this.onCancelStage,
    required this.onLeaveStage,
    required this.onToggleMic,
    required this.showStats,
    required this.onToggleStats,
  });
  final LiveRoom room;
  final LiveRoomStats? stats;
  final LiveHostState? hostState;
  final List<LiveSpeaker>? speakers;
  final bool isHost;
  final LiveVoiceState voice;
  final LiveStageStatus? stage;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final bool showGreeting;
  final VoidCallback onDismissGreeting;
  final ValueChanged<LiveComment> onReply;
  final VoidCallback onCancelReply;
  final VoidCallback onExit;
  final VoidCallback onToggleChat;
  final VoidCallback onRequestStage;
  final VoidCallback onCancelStage;
  final VoidCallback onLeaveStage;
  final VoidCallback onToggleMic;
  final bool showStats;
  final VoidCallback onToggleStats;
  @override
  Widget build(BuildContext context) {
    final composerRole = isHost
        ? CommentAuthorRole.host
        : (stage?.status == StageStatus.speaker
              ? CommentAuthorRole.speaker
              : CommentAuthorRole.viewer);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 500;
        return Column(
          key: const ValueKey('mobile-room-layout'),
          children: [
            _Header(room: room, stats: stats, isHost: isHost, onExit: onExit),
            SizedBox(height: compact ? 2 : 6),
            _LiveStageHeader(speakers: speakers),
            SizedBox(height: compact ? 2 : 6),
            if (speakers != null)
              _SpeakerGrid(speakers: speakers!, slots: 10, compact: compact)
            else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Stage details are unavailable.', style: _T.muted),
              ),
            SizedBox(height: compact ? 2 : 8),
            _BibleVerseCard(roomId: room.id, isHost: isHost),
            SizedBox(height: compact ? 2 : 6),
            if (showGreeting &&
                (hostState?.greetingMessage.isNotEmpty ?? false))
              _WelcomeBanner(
                message: hostState?.greetingMessage ?? '',
                userName: userName,
                onDismiss: onDismissGreeting,
              ),
            Expanded(
              child: _ChatSection(
                room: room,
                userId: userId,
                isHost: isHost,
                replyTo: replyTo,
                onReply: onReply,
                compact: compact,
              ),
            ),
            _BottomBar(
              room: room,
              voice: voice,
              stage: stage,
              isHost: isHost,
              canGift: hostState?.giftsEnabled ?? true,
              onToggleMic: onToggleMic,
              onRequestStage: onRequestStage,
              onCancelStage: onCancelStage,
              onLeaveStage: onLeaveStage,
              userName: userName,
              userAvatar: userAvatar,
              userId: userId,
              composerRole: composerRole,
              replyTo: replyTo,
              onCancelReply: onCancelReply,
            ),
          ],
        );
      },
    );
  }
}

// ── Desktop Room ───────────────────────────────────────────────────────────
class _DesktopRoom extends StatelessWidget {
  const _DesktopRoom({
    required this.room,
    required this.stats,
    required this.hostState,
    required this.speakers,
    required this.isHost,
    required this.voice,
    required this.stage,
    required this.userId,
    required this.userName,
    required this.userAvatar,
    required this.replyTo,
    required this.chatVisible,
    required this.showGreeting,
    required this.onDismissGreeting,
    required this.onReply,
    required this.onCancelReply,
    required this.onExit,
    required this.onToggleChat,
    required this.onRequestStage,
    required this.onCancelStage,
    required this.onLeaveStage,
    required this.onToggleMic,
    required this.showStats,
    required this.onToggleStats,
  });
  final LiveRoom room;
  final LiveRoomStats? stats;
  final LiveHostState? hostState;
  final List<LiveSpeaker>? speakers;
  final bool isHost;
  final LiveVoiceState voice;
  final LiveStageStatus? stage;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final bool chatVisible;
  final bool showGreeting;
  final VoidCallback onDismissGreeting;
  final ValueChanged<LiveComment> onReply;
  final VoidCallback onCancelReply;
  final VoidCallback onExit;
  final VoidCallback onToggleChat;
  final VoidCallback onRequestStage;
  final VoidCallback onCancelStage;
  final VoidCallback onLeaveStage;
  final VoidCallback onToggleMic;
  final bool showStats;
  final VoidCallback onToggleStats;
  @override
  Widget build(BuildContext context) {
    final composerRole = isHost
        ? CommentAuthorRole.host
        : (stage?.status == StageStatus.speaker
              ? CommentAuthorRole.speaker
              : CommentAuthorRole.viewer);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _GlassPanel(
                  child: Column(
                    children: [
                      _Header(
                        room: room,
                        stats: stats,
                        isHost: isHost,
                        onExit: onExit,
                      ),
                      const SizedBox(height: 8),
                      _LiveStageHeader(speakers: speakers),
                      const SizedBox(height: 10),
                      if (speakers != null)
                        _SpeakerGrid(speakers: speakers!, slots: 10)
                      else
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Stage details are unavailable.',
                            style: _T.muted,
                          ),
                        ),
                      const SizedBox(height: 14),
                      _BibleVerseCard(roomId: room.id, isHost: isHost),
                      const SizedBox(height: 10),
                      if (showGreeting &&
                          (hostState?.greetingMessage.isNotEmpty ?? false))
                        _WelcomeBanner(
                          message: hostState?.greetingMessage ?? '',
                          userName: userName,
                          onDismiss: onDismissGreeting,
                        ),
                      if (chatVisible)
                        Expanded(
                          child: _ChatSection(
                            room: room,
                            userId: userId,
                            isHost: isHost,
                            replyTo: replyTo,
                            onReply: onReply,
                            compact: false,
                          ),
                        )
                      else
                        const Spacer(),
                      _BottomBar(
                        room: room,
                        voice: voice,
                        stage: stage,
                        isHost: isHost,
                        canGift: hostState?.giftsEnabled ?? true,
                        onToggleMic: onToggleMic,
                        onRequestStage: onRequestStage,
                        onCancelStage: onCancelStage,
                        onLeaveStage: onLeaveStage,
                        userName: userName,
                        userAvatar: userAvatar,
                        userId: userId,
                        composerRole: composerRole,
                        replyTo: replyTo,
                        onCancelReply: onCancelReply,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 320,
                child: _GlassPanel(
                  child: _DesktopSidePanel(
                    room: room,
                    speakers: speakers,
                    stats: stats,
                    hostState: hostState,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopSidePanel extends StatelessWidget {
  const _DesktopSidePanel({
    required this.room,
    required this.speakers,
    required this.stats,
    required this.hostState,
  });
  final LiveRoom room;
  final List<LiveSpeaker>? speakers;
  final LiveRoomStats? stats;
  final LiveHostState? hostState;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Text('Co-hosts / Speakers', style: _T.section),
      ),
      if (speakers != null)
        _SpeakerGrid(speakers: speakers!, slots: 10, compact: true)
      else
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text('Stage details are unavailable.', style: _T.muted),
        ),
      const Divider(height: 22, color: _Live.border),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            const Expanded(child: Text('Call In', style: _T.section)),
            Text(
              hostState?.stageRequestsEnabled == true ? 'ON' : 'OFF',
              style: _T.muted,
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Text(
          'Listeners can request a microphone and wait for host approval.',
          style: _T.muted,
        ),
      ),
      const Spacer(),
      Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.wifi, size: 15, color: _Live.red),
            const SizedBox(width: 6),
            const Text('Connected', style: _T.muted),
            const Spacer(),
            Text(
              '${stats?.listeners ?? parseListeners(room.listeners)} listeners',
              style: _T.muted,
            ),
          ],
        ),
      ),
    ],
  );
}

// ── Header: back arrow · compact room card · counts · leave ──────────────
class _Header extends ConsumerWidget {
  const _Header({
    required this.room,
    required this.stats,
    required this.isHost,
    required this.onExit,
  });
  final LiveRoom room;
  final LiveRoomStats? stats;
  final bool isHost;
  final VoidCallback onExit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totalReactions = ref.watch(liveReactionProvider).total;
    final giftTotals = ref.watch(roomGiftTotalsProvider(room.id)).value;
    final giftCount = giftTotals?.values.fold<int>(0, (a, b) => a + b) ?? 0;
    final stage = ref.watch(liveStageStatusProvider(room.id)).value;
    final isPending = stage?.status == StageStatus.pending;
    final isOnStage = stage?.status == StageStatus.speaker;
    final stageLabel = isOnStage
        ? 'On stage'
        : isPending
        ? 'Requesting to join stage…'
        : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: Row(
        children: [
          _CircleButton(
            icon: Icons.arrow_back,
            semanticLabel: 'Back to live rooms',
            onTap: onExit,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _Live.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _Live.border),
              ),
              child: Row(
                children: [
                  _Avatar(id: room.host.avatar, size: 26),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          room.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _T.headerTitle,
                        ),
                        Row(
                          children: [
                            Container(
                              width: 4,
                              height: 4,
                              decoration: const BoxDecoration(
                                color: _Live.red,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                '${room.host.name.split(' ').first} · ${formatCompact(stats?.listeners ?? parseListeners(room.listeners))} listening',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _T.headerSubtitle,
                              ),
                            ),
                          ],
                        ),
                        if (stageLabel != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            stageLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _Live.red == _Live.red
                                ? const TextStyle(
                                    fontFamily: _T._f,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _Live.red,
                                  )
                                : _T.headerSubtitle,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          _StatPill(
            icon: Icons.favorite,
            color: _Live.red,
            text: formatCompact(totalReactions),
          ),
          const SizedBox(width: 3),
          _StatPill(
            icon: Icons.card_giftcard,
            color: _Live.red,
            text: formatCompact(giftCount),
          ),
          const SizedBox(width: 4),
          _CircleButton(
            icon: Icons.logout_rounded,
            semanticLabel: 'Leave room',
            onTap: onExit,
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.color,
    required this.text,
  });
  final IconData icon;
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: _Live.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _Live.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(text, style: _T.statText),
      ],
    ),
  );
}

// ── LIVE STAGE section header ──────────────────────────────────────────────
class _LiveStageHeader extends StatelessWidget {
  const _LiveStageHeader({required this.speakers});
  final List<LiveSpeaker>? speakers;
  int get _liveCount => speakers?.length ?? 0;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('LIVE STAGE', style: _T.liveStageLabel),
              const SizedBox(height: 2),
              Text(
                speakers == null
                    ? 'Stage details are unavailable.'
                    : '${speakers!.length} ${speakers!.length == 1 ? 'voice' : 'voices'} in conversation',
                style: _T.liveStageHeading,
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _Live.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _Live.border),
          ),
          child: Text(
            speakers == null ? '— / 10' : '$_liveCount / 10 live',
            style: _T.liveCountPill,
          ),
        ),
      ],
    ),
  );
}

// ── Speaker grid: 5 columns × 2 rows = 10 seats ───────────────────────────
class _SpeakerGrid extends StatelessWidget {
  const _SpeakerGrid({
    required this.speakers,
    required this.slots,
    this.compact = false,
  });
  final List<LiveSpeaker> speakers;
  final int slots;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final items = <LiveSpeaker?>[...speakers.take(slots)];
    while (items.length < slots) items.add(null);
    if (compact) {
      return SizedBox(
        height: 68,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (context, i) => SizedBox(
            width: 64,
            child: _SpeakerSeat(speaker: items[i], index: i + 1, compact: true),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          mainAxisSpacing: 8,
          crossAxisSpacing: 6,
          mainAxisExtent: 82,
        ),
        itemBuilder: (context, i) =>
            _SpeakerSeat(speaker: items[i], index: i + 1, compact: compact),
      ),
    );
  }
}

class _SpeakerSeat extends StatelessWidget {
  const _SpeakerSeat({
    required this.speaker,
    required this.index,
    required this.compact,
  });
  final LiveSpeaker? speaker;
  final int index;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final size = compact ? 34.0 : 40.0;
    if (speaker == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: _Live.surfaceMuted,
              shape: BoxShape.circle,
              border: Border.all(color: _Live.border, width: 1.5),
            ),
            child: Icon(
              Icons.person_add_alt_1_outlined,
              size: compact ? 16 : 18,
              color: _Live.textTertiary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            compact ? 'Seat $index' : 'Call in',
            style: _T.seatLabel,
            textAlign: TextAlign.center,
          ),
          if (!compact)
            Text(
              'Seat $index',
              style: _T.seatLabel,
              textAlign: TextAlign.center,
            ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: size + 3,
              height: size + 3,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _Live.red, width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(1.5),
                child: _Avatar(id: speaker!.avatar, size: size),
              ),
            ),
            if (speaker!.isHost)
              Positioned(
                top: -5,
                left: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: _Live.red,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: const Text('HOST', style: _T.hostBadge),
                ),
              ),
            Positioned(
              right: -2,
              bottom: -2,
              child: _MicBadge(active: speaker!.speaking),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          speaker!.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: _T.seatName,
        ),
        Text(
          speaker!.isHost ? 'Host' : 'Speaker',
          textAlign: TextAlign.center,
          style: speaker!.isHost ? _T.seatRoleRed : _T.seatRole,
        ),
      ],
    );
  }
}

// ── Bible Verse card ───────────────────────────────────────────────────────
class _BibleVerseCard extends ConsumerWidget {
  const _BibleVerseCard({required this.roomId, required this.isHost});
  final int roomId;
  final bool isHost;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final passage = ref.watch(scriptureBroadcastProvider);
    if (passage == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _Live.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _Live.red.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Text('BIBLE VERSE', style: _T.bibleLabel),
                const Spacer(),
                const Icon(Icons.menu_book_rounded, size: 16, color: _Live.red),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              passage.fullText.isEmpty
                  ? passage.verses.map((v) => v.text).join(' ')
                  : passage.fullText,
              style: _T.bibleText,
            ),
            const SizedBox(height: 4),
            Text(passage.reference, style: _T.bibleRef),
          ],
        ),
      ),
    );
  }
}

// ── Welcome banner ─────────────────────────────────────────────────────────
class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({
    required this.message,
    required this.userName,
    required this.onDismiss,
  });
  final String message;
  final String userName;
  final VoidCallback onDismiss;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _Live.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _Live.red.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: _Live.red,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.favorite, size: 14, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: _T.welcomeText,
                children: [
                  TextSpan(
                    text: 'Welcome, @$userName! ',
                    style: _T.welcomeBold,
                  ),
                  TextSpan(text: message),
                ],
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 16, color: _Live.textTertiary),
            onPressed: onDismiss,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
        ],
      ),
    ),
  );
}

// ── Chat section ───────────────────────────────────────────────────────────
class _ChatSection extends StatefulWidget {
  const _ChatSection({
    required this.room,
    required this.userId,
    required this.isHost,
    required this.replyTo,
    required this.onReply,
    required this.compact,
  });
  final LiveRoom room;
  final String userId;
  final bool isHost;
  final LiveComment? replyTo;
  final ValueChanged<LiveComment> onReply;
  final bool compact;
  @override
  State<_ChatSection> createState() => _ChatSectionState();
}

class _ChatSectionState extends State<_ChatSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Row(
          children: [
            const Expanded(child: Text('Live chat', style: _T.chatHeading)),
            CRPressable(
              onTap: () => setState(() => _expanded = !_expanded),
              semanticLabel: _expanded
                  ? 'Collapse the live chat'
                  : 'Expand the live chat',
              color: Colors.transparent,
              borderColor: null,
              borderRadius: 8,
              minWidth: 44,
              minHeight: 44,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                _expanded ? 'Show fewer' : 'Show more',
                style: _T.seeAll,
              ),
            ),
          ],
        ),
      ),
      if (!widget.compact)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Text(
            'Fast-moving conversation · tap Reply to join in',
            style: _T.chatSubtitle,
          ),
        ),
      Expanded(
        child: LiveCommentOverlay(
          roomId: widget.room.id,
          currentUserId: widget.userId,
          isHost: widget.isHost,
          isModerator: widget.isHost,
          maxVisible: 0,
          bottomOffset: 3,
          onReplyToComment: widget.onReply,
          replyToComment: widget.replyTo,
        ),
      ),
    ],
  );
}

// ── Bottom bar: input + call-in ───────────────────────────────────────────
class _BottomBar extends ConsumerStatefulWidget {
  const _BottomBar({
    required this.room,
    required this.voice,
    required this.stage,
    required this.isHost,
    required this.canGift,
    required this.onToggleMic,
    required this.onRequestStage,
    required this.onCancelStage,
    required this.onLeaveStage,
    required this.userName,
    required this.userAvatar,
    required this.userId,
    required this.composerRole,
    required this.replyTo,
    required this.onCancelReply,
  });
  final LiveRoom room;
  final LiveVoiceState voice;
  final LiveStageStatus? stage;
  final bool isHost;
  final bool canGift;
  final VoidCallback onToggleMic;
  final VoidCallback onRequestStage;
  final VoidCallback onCancelStage;
  final VoidCallback onLeaveStage;
  final String userName;
  final String userAvatar;
  final String userId;
  final CommentAuthorRole composerRole;
  final LiveComment? replyTo;
  final VoidCallback onCancelReply;
  @override
  ConsumerState<_BottomBar> createState() => _BottomBarState();
}

class _BottomBarState extends ConsumerState<_BottomBar> {
  bool _focused = false;
  double _bgVolume = 0.35;

  @override
  void initState() {
    super.initState();
    // Initialize background volume from host state
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final host = ref.read(liveHostProvider).host;
        if (host != null) {
          setState(
            () => _bgVolume = host.backgroundAudioVolume
                .clamp(0.0, 1.0)
                .toDouble(),
          );
        }
      }
    });
  }

  void _onVolumeChanged(double volume) {
    // Keep slider drags local. Sending a network request for every pointer
    // update floods the Edge Function and races LiveKit agent commands.
    setState(() => _bgVolume = volume);
  }

  Future<void> _saveVolume(double volume) async {
    final host = ref.read(liveHostProvider).host;
    final url = host?.backgroundAudioUrl;
    if (url == null || url.isEmpty) return;

    try {
      await ref
          .read(liveHostProvider.notifier)
          .setBackgroundAudio(
            url: url,
            volume: volume,
            isPlaying: host!.backgroundAudioPlaying,
          );
      final error = ref.read(liveHostProvider).error;
      if (error != null) throw StateError(error);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Could not update music volume: $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOnStage = widget.stage?.status == StageStatus.speaker;
    final isPending = widget.stage?.status == StageStatus.pending;
    final host = ref.watch(liveHostProvider).host;
    final hasBackgroundAudio = host?.backgroundAudioUrl?.isNotEmpty ?? false;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      decoration: const BoxDecoration(
        color: _Live.bg,
        border: Border(top: BorderSide(color: _Live.border, width: 0.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Background music volume control (only when host has set background audio)
          if (hasBackgroundAudio && widget.isHost && !keyboardVisible) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Icon(Icons.music_note, size: 16, color: _Live.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 8,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 16,
                        ),
                        activeTrackColor: _Live.red,
                        inactiveTrackColor: _Live.border,
                        thumbColor: _Live.red,
                      ),
                      child: Slider(
                        value: _bgVolume,
                        min: 0.0,
                        max: 1.0,
                        divisions: 20,
                        label: '${(_bgVolume * 100).round()}%',
                        onChanged: _onVolumeChanged,
                        onChangeEnd: _saveVolume,
                      ),
                    ),
                  ),
                  Text(
                    '${(_bgVolume * 100).round()}%',
                    style: TextStyle(
                      fontFamily: _T._f,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _Live.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
          ],
          Row(
            children: [
              Expanded(
                child: CommentInputWidget(
                  roomId: widget.room.id,
                  currentUserId: widget.userId,
                  currentUserName: widget.userName,
                  currentUserAvatar: widget.userAvatar,
                  currentUserRole: widget.composerRole,
                  replyToComment: widget.replyTo,
                  onCancelReply: widget.onCancelReply,
                  roomJoined: true,
                  showVoiceControl: false,
                  onFocusChanged: (focused) {
                    if (mounted) setState(() => _focused = focused);
                  },
                ),
              ),
              if (!_focused || !keyboardVisible) ...[
                const SizedBox(width: 6),
                if (!widget.isHost) ...[
                  if (isPending)
                    _CircleActionButton(
                      icon: Icons.close,
                      semanticLabel: 'Cancel your request to speak',
                      onTap: widget.onCancelStage,
                      active: true,
                    )
                  else if (isOnStage)
                    _CircleActionButton(
                      icon: Icons.mic_off,
                      semanticLabel: 'Leave Stage',
                      onTap: widget.onLeaveStage,
                      active: true,
                    )
                  else
                    _CircleActionButton(
                      icon: Icons.mic,
                      semanticLabel: 'Request to speak',
                      onTap: widget.onRequestStage,
                    ),
                  if (widget.room.id != 0)
                    _CircleActionButton(
                      icon: Icons.favorite,
                      semanticLabel: 'Reactions',
                      onTap: () =>
                          showReactionPicker(context, widget.room.id),
                    ),
                ] else
                  _CircleActionButton(
                    icon: Icons.tune,
                    semanticLabel: 'Live controls',
                    onTap: () =>
                        showCreatorLiveControlPanel(context, room: widget.room),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CircleActionButton extends StatelessWidget {
  const _CircleActionButton({
    required this.icon,
    required this.onTap,
    this.active = false,
    this.semanticLabel,
  });
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final String? semanticLabel;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 44,
    height: 44,
    child: Center(
      child: CRPressable(
        onTap: onTap,
        semanticLabel: semanticLabel,
        tooltip: semanticLabel,
        borderRadius: 17,
        color: _Live.surface,
        borderColor: _Live.border,
        minWidth: 34,
        minHeight: 34,
        child: Icon(
          icon,
          size: 16,
          color: active ? _Live.red : _Live.textPrimary,
        ),
      ),
    ),
  );
}

// ── Shared small widgets ───────────────────────────────────────────────────
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.onTap,
    this.semanticLabel,
  });
  final IconData icon;
  final VoidCallback onTap;
  final String? semanticLabel;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 44,
    height: 44,
    child: Center(
      child: CRPressable(
        onTap: onTap,
        semanticLabel: semanticLabel,
        tooltip: semanticLabel,
        borderRadius: 16,
        color: _Live.surface,
        borderColor: _Live.border,
        minWidth: 32,
        minHeight: 32,
        child: Icon(icon, size: 16, color: _Live.textPrimary),
      ),
    ),
  );
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: _Live.surface,
      border: Border.all(color: _Live.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: ClipRRect(borderRadius: BorderRadius.circular(12), child: child),
  );
}

class _RoomBackdrop extends StatelessWidget {
  const _RoomBackdrop({required this.coverUrl});
  final String? coverUrl;
  @override
  Widget build(BuildContext context) {
    if (coverUrl != null && coverUrl!.isNotEmpty) {
      return Stack(
        fit: StackFit.expand,
        children: [
          AppNetworkImage(url: coverUrl!),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black87, Colors.black],
                stops: [0.0, 1.0],
              ),
            ),
          ),
        ],
      );
    }
    return const DecoratedBox(decoration: BoxDecoration(color: _Live.bg));
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.id, required this.size});
  final String id;
  final double size;
  @override
  Widget build(BuildContext context) => ClipOval(
    child: Avatar(photoId: id, size: size),
  );
}

class _MicBadge extends StatelessWidget {
  const _MicBadge({required this.active});
  final bool active;
  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(
      color: _Live.red,
      shape: BoxShape.circle,
      border: Border.all(color: _Live.bg, width: 1.5),
    ),
    child: Icon(
      active ? Icons.mic : Icons.mic_off,
      size: 10,
      color: Colors.white,
    ),
  );
}

class _AudioUnlockBanner extends ConsumerWidget {
  const _AudioUnlockBanner();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Material(
    color: Colors.transparent,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _Live.surface,
        border: Border.all(color: _Live.red.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.volume_up_rounded, size: 18, color: _Live.red),
          const SizedBox(width: 9),
          const Expanded(
            child: Text(
              'Your browser blocked autoplay. Tap to enable the live audio.',
              style: _T.label,
            ),
          ),
          TextButton(
            key: const ValueKey('audio-unlock-button'),
            onPressed: () => ref.read(liveVoiceProvider.notifier).unlockAudio(),
            child: const Text(
              'Enable audio',
              style: TextStyle(color: _Live.red, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Typography ─────────────────────────────────────────────────────────────
class _T {
  static const _f = AppTypography.fontFamily;
  static const headerTitle = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );
  static const headerSubtitle = TextStyle(
    fontFamily: _f,
    color: _Live.textSecondary,
    fontSize: 11,
    fontWeight: FontWeight.w400,
  );
  static const statText = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );
  static const liveStageLabel = TextStyle(
    fontFamily: _f,
    color: _Live.red,
    fontSize: 11,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.6,
  );
  static const liveStageHeading = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );
  static const liveCountPill = TextStyle(
    fontFamily: _f,
    color: _Live.textSecondary,
    fontSize: 10,
    fontWeight: FontWeight.w600,
  );
  static const seatLabel = TextStyle(
    fontFamily: _f,
    color: _Live.textTertiary,
    fontSize: 9,
    fontWeight: FontWeight.w400,
  );
  static const seatName = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 10,
    fontWeight: FontWeight.w600,
  );
  static const seatRole = TextStyle(
    fontFamily: _f,
    color: _Live.textSecondary,
    fontSize: 9,
    fontWeight: FontWeight.w400,
  );
  static const seatRoleRed = TextStyle(
    fontFamily: _f,
    color: _Live.red,
    fontSize: 9,
    fontWeight: FontWeight.w700,
  );
  static const hostBadge = TextStyle(
    fontFamily: _f,
    color: Colors.white,
    fontSize: 6,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.3,
  );
  static const bibleLabel = TextStyle(
    fontFamily: _f,
    color: _Live.red,
    fontSize: 10,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.5,
  );
  static const bibleText = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.35,
  );
  static const bibleRef = TextStyle(
    fontFamily: _f,
    color: _Live.textSecondary,
    fontSize: 12,
    fontWeight: FontWeight.w400,
  );
  static const welcomeText = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.35,
  );
  static const welcomeBold = TextStyle(
    fontFamily: _f,
    color: _Live.red,
    fontSize: 12,
    fontWeight: FontWeight.w700,
  );
  static const chatHeading = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );
  static const seeAll = TextStyle(
    fontFamily: _f,
    color: _Live.red,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );
  static const chatSubtitle = TextStyle(
    fontFamily: _f,
    color: _Live.textSecondary,
    fontSize: 11,
    fontWeight: FontWeight.w400,
  );
  static const label = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 11,
    fontWeight: FontWeight.w400,
  );
  static const section = TextStyle(
    fontFamily: _f,
    color: _Live.textPrimary,
    fontSize: 13,
    fontWeight: FontWeight.w700,
  );
  static const muted = TextStyle(
    fontFamily: _f,
    color: _Live.textTertiary,
    fontSize: 10,
    fontWeight: FontWeight.w400,
  );
}

String formatCompact(int value) {
  if (value >= 1000000)
    return '${(value / 1000000).toStringAsFixed(value % 1000000 == 0 ? 0 : 1)}M';
  if (value >= 1000)
    return '${(value / 1000).toStringAsFixed(value % 1000 == 0 ? 0 : 1)}K';
  return value.toString();
}
