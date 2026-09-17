import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/avatar.dart';
import '../../../repositories/authentication_repository.dart';
import '../../../repositories/podcast_repository.dart' show photoIdFromUrl;
import '../comments/comments.dart';
import '../gift_provider.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import '../live_reaction_provider.dart';
import '../live_voice_service.dart';
import '../live_stage_provider.dart';
import 'creator_live_control_panel.dart';
import 'floating_reactions_layer.dart';
import 'gift_sheet.dart';
import 'live_room_hud.dart';
import 'reaction_fab.dart';
import 'share_sheet.dart';

/// Historical Podbean-Live-style presentation layer.
///
/// The important distinction is that this widget does not simulate live
/// actions. Comments, reactions, gifts, stage requests and host approvals all
/// go through EcoCast's existing realtime repositories/RPCs.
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
  ConsumerState<PodbeanLiveRoomLayout> createState() => _PodbeanLiveRoomLayoutState();
}

class _PodbeanLiveRoomLayoutState extends ConsumerState<PodbeanLiveRoomLayout> {
  LiveComment? _replyTo;
  bool _chatVisible = true;
  bool _showGreeting = true;
  final Set<String> _knownRequestIds = <String>{};
  bool _requestsInitialized = false;
  Timer? _greetingTimer;

  String get _userId => ref.read(currentUserProvider)?.id ?? '';
  String get _userName => ref.read(currentUserProvider)?.displayName ?? 'Listener';
  String get _userAvatar {
    final raw = ref.read(currentUserProvider)?.avatarUrl ?? '';
    return raw.isEmpty ? '1494790108377-be9c29b29330' : photoIdFromUrl(raw);
  }

  @override
  void initState() {
    super.initState();
    _greetingTimer = Timer(const Duration(seconds: 7), () {
      if (mounted) setState(() => _showGreeting = false);
    });
  }

  @override
  void dispose() {
    _greetingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hostState = ref.watch(liveHostProvider);
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final stats = telemetry.stats ?? fallbackRoomStats(widget.room);
    final stage = ref.watch(liveStageStatusProvider(widget.room.id)).value;
    final voice = ref.watch(liveVoiceProvider);
    final reactions = ref.watch(liveReactionProvider);

    if (widget.isHost) _watchHostRequests(hostState.requests);

    return Scaffold(
      backgroundColor: _P.page,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(child: _Artwork(url: widget.room.coverUrl)),
            Positioned.fill(child: Container(color: _P.overlay)),
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 900) {
                    return _DesktopRoom(
                      room: widget.room,
                      stats: stats,
                      hostState: hostState.host,
                      speakers: stats.speakers,
                      isHost: widget.isHost,
                      voice: voice,
                      stage: stage,
                      userId: _userId,
                      userName: _userName,
                      userAvatar: _userAvatar,
                      replyTo: _replyTo,
                      chatVisible: _chatVisible,
                      showGreeting: _showGreeting,
                      onReply: (c) => setState(() => _replyTo = c),
                      onCancelReply: () => setState(() => _replyTo = null),
                      onExit: widget.onExitRequest,
                      onToggleChat: () => setState(() => _chatVisible = !_chatVisible),
                      onRequestStage: _requestStage,
                      onCancelStage: _cancelStage,
                      reactions: reactions,
                    );
                  }
                  return _MobileRoom(
                    room: widget.room,
                    stats: stats,
                    hostState: hostState.host,
                    speakers: stats.speakers,
                    isHost: widget.isHost,
                    voice: voice,
                    stage: stage,
                    userId: _userId,
                    userName: _userName,
                    userAvatar: _userAvatar,
                    replyTo: _replyTo,
                    showGreeting: _showGreeting,
                    onReply: (c) => setState(() => _replyTo = c),
                    onCancelReply: () => setState(() => _replyTo = null),
                    onExit: widget.onExitRequest,
                    onToggleChat: () => setState(() => _chatVisible = !_chatVisible),
                    onRequestStage: _requestStage,
                    onCancelStage: _cancelStage,
                    reactions: reactions,
                  );
                },
              ),
            ),
            if (!widget.isHost)
              Positioned.fill(
                child: FloatingReactionsLayer(roomId: widget.room.id),
              ),
          ],
        ),
      ),
    );
  }

  void _watchHostRequests(List<SpeakerRequest> requests) {
    if (!_requestsInitialized) {
      _knownRequestIds.addAll(requests.map((r) => r.id));
      _requestsInitialized = true;
      return;
    }
    for (final request in requests) {
      if (_knownRequestIds.add(request.id) && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 5),
                content: Row(
                  children: [
                    _Avatar(id: request.avatar, size: 34),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${request.name} wants to join the stage')),
                    TextButton(
                      onPressed: () => showCreatorLiveControlPanel(context, room: widget.room),
                      child: const Text('VIEW'),
                    ),
                  ],
                ),
              ),
            );
        });
      }
    }
  }

  Future<void> _requestStage() async {
    final host = ref.read(liveHostProvider).host;
    if (host?.stageRequestsEnabled == false) {
      _toast('Requests to join the stage are turned off.');
      return;
    }
    try {
      await ref.read(liveHostRepositoryProvider).requestToSpeak(widget.room.id);
      _toast('Request sent. Waiting for the host.');
    } catch (e) {
      _toast('Could not send your request.');
    }
  }

  Future<void> _cancelStage() async {
    try {
      await ref.read(liveHostRepositoryProvider).cancelRequestToSpeak(widget.room.id);
      _toast('Stage request cancelled.');
    } catch (_) {
      _toast('Could not cancel the request.');
    }
  }

  Future<void> _leaveStage() async {
    try {
      await ref.read(liveHostRepositoryProvider).leaveStage(widget.room.id);
      ref.read(liveVoiceProvider.notifier).setPublishEnabled(false);
      _toast('You left the stage.');
    } catch (_) {
      _toast('Could not leave the stage.');
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
  }
}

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
    required this.onReply,
    required this.onCancelReply,
    required this.onExit,
    required this.onToggleChat,
    required this.onRequestStage,
    required this.onCancelStage,
    required this.reactions,
  });

  final LiveRoom room;
  final LiveRoomStats stats;
  final LiveHostState? hostState;
  final List<LiveSpeaker> speakers;
  final bool isHost;
  final LiveVoiceState voice;
  final LiveStageStatus? stage;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final bool showGreeting;
  final ValueChanged<LiveComment> onReply;
  final VoidCallback onCancelReply;
  final VoidCallback onExit;
  final VoidCallback onToggleChat;
  final VoidCallback onRequestStage;
  final VoidCallback onCancelStage;
  final LiveReactionState reactions;

  @override
  Widget build(BuildContext context) {
    final canGift = hostState?.giftsEnabled ?? true;
    return Column(
      children: [
        _Header(room: room, stats: stats, isHost: isHost, onExit: onExit),
        const SizedBox(height: 7),
        _MetaRow(stats: stats),
        const SizedBox(height: 7),
        _SpeakerGrid(speakers: speakers, slots: 8),
        if (showGreeting && (hostState?.greetingMessage.isNotEmpty ?? false))
          _GreetingBanner(message: hostState!.greetingMessage),
        const SizedBox(height: 5),
        Expanded(
          child: _Chat(
            room: room,
            userId: userId,
            isHost: isHost,
            replyTo: replyTo,
            onReply: onReply,
          ),
        ),
        if (!isHost)
          _StageActionBar(
            stage: stage,
            onRequest: onRequestStage,
            onCancel: onCancelStage,
            onLeave: () => _leaveStageFrom(context, room.id),
          ),
        _Toolbar(
          room: room,
          isHost: isHost,
          voice: voice,
          canGift: canGift,
          onToggleChat: onToggleChat,
          onExit: onExit,
          onRequestStage: onRequestStage,
          onLeaveStage: () => _leaveStageFrom(context, room.id),
          userId: userId,
          userName: userName,
          userAvatar: userAvatar,
          replyTo: replyTo,
          onCancelReply: onCancelReply,
        ),
        if (!isHost)
          Padding(
            padding: const EdgeInsets.only(bottom: 4, right: 10),
            child: Align(
              alignment: Alignment.centerRight,
              child: LiveReactionFloatingButton(roomId: room.id),
            ),
          ),
      ],
    );
  }

  Future<void> _leaveStageFrom(BuildContext context, int roomId) async {
    try {
      await ProviderScope.containerOf(context, listen: false)
          .read(liveHostRepositoryProvider)
          .leaveStage(roomId);
      ProviderScope.containerOf(context, listen: false)
          .read(liveVoiceProvider.notifier)
          .setPublishEnabled(false);
    } catch (_) {}
  }
}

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
    required this.onReply,
    required this.onCancelReply,
    required this.onExit,
    required this.onToggleChat,
    required this.onRequestStage,
    required this.onCancelStage,
    required this.reactions,
  });

  final LiveRoom room;
  final LiveRoomStats stats;
  final LiveHostState? hostState;
  final List<LiveSpeaker> speakers;
  final bool isHost;
  final LiveVoiceState voice;
  final LiveStageStatus? stage;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final bool chatVisible;
  final bool showGreeting;
  final ValueChanged<LiveComment> onReply;
  final VoidCallback onCancelReply;
  final VoidCallback onExit;
  final VoidCallback onToggleChat;
  final VoidCallback onRequestStage;
  final VoidCallback onCancelStage;
  final LiveReactionState reactions;

  @override
  Widget build(BuildContext context) {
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
                      _Header(room: room, stats: stats, isHost: isHost, onExit: onExit),
                      _MetaRow(stats: stats),
                      _SpeakerGrid(speakers: speakers, slots: 8),
                      if (showGreeting && (hostState?.greetingMessage.isNotEmpty ?? false))
                        _GreetingBanner(message: hostState!.greetingMessage),
                      if (chatVisible)
                        Expanded(child: _Chat(room: room, userId: userId, isHost: isHost, replyTo: replyTo, onReply: onReply))
                      else
                        const Spacer(),
                      if (!isHost)
                        _StageActionBar(stage: stage, onRequest: onRequestStage, onCancel: onCancelStage, onLeave: onCancelStage),
                      _Toolbar(
                        room: room,
                        isHost: isHost,
                        voice: voice,
                        canGift: hostState?.giftsEnabled ?? true,
                        onToggleChat: onToggleChat,
                        onExit: onExit,
                        onRequestStage: onRequestStage,
                        onLeaveStage: onCancelStage,
                        userId: userId,
                        userName: userName,
                        userAvatar: userAvatar,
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
                    isHost: isHost,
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
  const _DesktopSidePanel({required this.room, required this.speakers, required this.stats, required this.isHost, required this.hostState});
  final LiveRoom room;
  final List<LiveSpeaker> speakers;
  final LiveRoomStats stats;
  final bool isHost;
  final LiveHostState? hostState;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: Row(
            children: [
              const Expanded(child: Text('Co-hosts/Speakers', style: _T.section)),
              if (isHost && refDummy(context)) const SizedBox.shrink(),
            ],
          ),
        ),
        _SpeakerGrid(speakers: speakers, slots: 8, compact: true),
        const Divider(height: 22, color: Color(0x18FFFFFF)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              const Expanded(child: Text('Call In', style: _T.section)),
              _StaticSwitch(enabled: hostState?.stageRequestsEnabled ?? true),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text('Listeners can request a microphone and wait for host approval.', style: _T.muted),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.wifi, size: 15, color: _P.green),
              const SizedBox(width: 6),
              Text(NetworkQualityChip.labelOf(stats.network), style: _T.muted),
              const Spacer(),
              Text('${stats.listeners} listeners', style: _T.muted),
            ],
          ),
        ),
      ],
    );
  }
}

bool refDummy(BuildContext context) => false;

class _Header extends StatelessWidget {
  const _Header({required this.room, required this.stats, required this.isHost, required this.onExit});
  final LiveRoom room;
  final LiveRoomStats stats;
  final bool isHost;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Avatar(id: room.host.avatar, size: 46),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(room.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _T.title),
              const SizedBox(height: 2),
              Row(
                children: [
                  const Icon(Icons.favorite, size: 13, color: _P.heart),
                  const SizedBox(width: 4),
                  Text(formatCompact(stats.listeners), style: _T.meta),
                  const SizedBox(width: 9),
                  const Icon(Icons.equalizer, size: 13, color: _P.green),
                  const SizedBox(width: 3),
                  const Text('Lv.2', style: _T.meta),
                ],
              ),
            ],
          ),
        ),
        _IconButton(icon: Icons.share_outlined, onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title)),
        const SizedBox(width: 6),
        _IconButton(icon: isHost ? Icons.tune : Icons.close, onTap: isHost ? () => showCreatorLiveControlPanel(context, room: room) : onExit),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.stats});
  final LiveRoomStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Pill(icon: Icons.emoji_events_outlined, text: 'Top Fans'),
        const SizedBox(width: 7),
        _Pill(icon: Icons.people_alt_outlined, text: formatCompact(stats.listeners)),
        const Spacer(),
        const _LiveDot(),
        const SizedBox(width: 5),
        Text(_formatDuration(stats.startedAt), style: _T.timer),
      ],
    );
  }

  static String _formatDuration(DateTime startedAt) {
    final d = DateTime.now().difference(startedAt);
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
  }
}

class _SpeakerGrid extends StatelessWidget {
  const _SpeakerGrid({required this.speakers, required this.slots, this.compact = false});
  final List<LiveSpeaker> speakers;
  final int slots;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final items = <LiveSpeaker?>[...speakers.take(slots)];
    while (items.length < slots) items.add(null);
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 2),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: compact ? 10 : 14,
        crossAxisSpacing: compact ? 5 : 10,
        childAspectRatio: compact ? .86 : .92,
      ),
      itemBuilder: (_, i) => _SpeakerSlot(speaker: items[i], index: i + 1, compact: compact),
    );
  }
}

class _SpeakerSlot extends StatelessWidget {
  const _SpeakerSlot({required this.speaker, required this.index, required this.compact});
  final LiveSpeaker? speaker;
  final int index;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 48.0 : 58.0;
    if (speaker == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: size, height: size, decoration: const BoxDecoration(shape: BoxShape.circle, color: _P.empty), child: Icon(Icons.person_add_alt_1_outlined, size: compact ? 21 : 25, color: Colors.white70)),
          const SizedBox(height: 4),
          Text('#$index Call in', style: compact ? _T.small : _T.label, textAlign: TextAlign.center),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: speaker!.speaking ? _P.green : const Color(0x66444444), width: 2)),
              child: _Avatar(id: speaker!.avatar, size: size - 4),
            ),
            if (speaker!.isHost)
              Positioned(top: -6, left: 1, child: Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2), color: const Color(0xFFD7C900), child: const Text('HOST', style: TextStyle(fontSize: 7, fontWeight: FontWeight.w800, color: Colors.black)))),
            Positioned(right: -1, bottom: -1, child: _MicBadge(active: speaker!.speaking)),
          ],
        ),
        const SizedBox(height: 4),
        Text(speaker!.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: compact ? _T.small : _T.label),
      ],
    );
  }
}

class _Chat extends StatelessWidget {
  const _Chat({required this.room, required this.userId, required this.isHost, required this.replyTo, required this.onReply});
  final LiveRoom room;
  final String userId;
  final bool isHost;
  final LiveComment? replyTo;
  final ValueChanged<LiveComment> onReply;

  @override
  Widget build(BuildContext context) => LiveCommentOverlay(
    roomId: room.id,
    currentUserId: userId,
    isHost: isHost,
    isModerator: isHost,
    maxVisible: 20,
    bottomOffset: 3,
    onReplyToComment: onReply,
    replyToComment: replyTo,
  );
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.room, required this.isHost, required this.voice, required this.canGift, required this.onToggleChat, required this.onExit, required this.onRequestStage, required this.onLeaveStage, required this.userId, required this.userName, required this.userAvatar, required this.replyTo, required this.onCancelReply});
  final LiveRoom room;
  final bool isHost;
  final LiveVoiceState voice;
  final bool canGift;
  final VoidCallback onToggleChat;
  final VoidCallback onExit;
  final VoidCallback onRequestStage;
  final VoidCallback onLeaveStage;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final VoidCallback onCancelReply;

  @override
  Widget build(BuildContext context) {
    final host = room.host;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 44,
          child: Row(
            children: [
              _Tool(icon: Icons.menu, onTap: isHost ? () => showCreatorLiveControlPanel(context, room: room) : () => _showRoomInfo(context)),
              if (!isHost)
                _Tool(icon: Icons.mic_none, onTap: onRequestStage)
              else
                _Tool(icon: Icons.people_outline, onTap: () => showCreatorLiveControlPanel(context, room: room)),
              _Tool(icon: Icons.chat_bubble_outline, onTap: onToggleChat),
              if (!isHost)
                _Tool(icon: Icons.card_giftcard, onTap: canGift ? () => _openGift(context, host.name) : () => _disabled(context, 'Gifts are turned off.')),
              _Tool(icon: voice.micEnabled ? Icons.mic : Icons.mic_off, onTap: isHost ? () => ProviderScope.containerOf(context, listen: false).read(liveVoiceProvider.notifier).setPublishEnabled(!voice.micEnabled) : onLeaveStage),
              _Tool(icon: Icons.share_outlined, onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title)),
              _Tool(icon: isHost ? Icons.power_settings_new : Icons.close, onTap: onExit),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 1, 8, 7),
          child: CommentInputWidget(
            roomId: room.id,
            currentUserId: userId,
            currentUserName: userName,
            currentUserAvatar: userAvatar,
            currentUserRole: isHost ? CommentAuthorRole.host : CommentAuthorRole.viewer,
            replyToComment: replyTo,
            onCancelReply: onCancelReply,
            roomJoined: true,
          ),
        ),
      ],
    );
  }

  void _openGift(BuildContext context, String hostName) {
    showGiftSheet(context, roomId: room.id, recipientName: hostName, recipientId: room.host.id.toString());
  }

  void _disabled(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }

  void _showRoomInfo(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _P.panel,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(room.title, style: _T.title),
            const SizedBox(height: 7),
            Text(room.category, style: _T.muted),
            const SizedBox(height: 12),
            Text(room.pinnedMessage, style: _T.label),
          ]),
        ),
      ),
    );
  }
}

class _StageActionBar extends StatelessWidget {
  const _StageActionBar({required this.stage, required this.onRequest, required this.onCancel, required this.onLeave});
  final LiveStageStatus? stage;
  final VoidCallback onRequest;
  final VoidCallback onCancel;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final status = stage?.status ?? StageStatus.listener;
    if (status == StageStatus.speaker) {
      return _StageBanner(icon: Icons.mic, text: 'You are on stage', action: 'Leave', onTap: onLeave);
    }
    if (status == StageStatus.pending) {
      return _StageBanner(icon: Icons.hourglass_top, text: 'Request sent — waiting for the host', action: 'Cancel', onTap: onCancel);
    }
    if (status == StageStatus.rejected) {
      return _StageBanner(icon: Icons.mic_off, text: stage?.message ?? 'The host declined your request', action: 'Request again', onTap: onRequest);
    }
    return _StageBanner(icon: Icons.mic_none, text: 'Want to speak? Request to join the stage.', action: 'Request', onTap: onRequest);
  }
}

class _StageBanner extends StatelessWidget {
  const _StageBanner({required this.icon, required this.text, required this.action, required this.onTap});
  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    color: _P.panel,
    child: Row(children: [Icon(icon, size: 14, color: _P.green), const SizedBox(width: 7), Expanded(child: Text(text, style: _T.label)), TextButton(onPressed: onTap, child: Text(action, style: const TextStyle(color: _P.green))) ]),
  );
}

class _GreetingBanner extends StatelessWidget {
  const _GreetingBanner({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(8, 3, 8, 3),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    color: _P.panel,
    child: Row(children: [const Icon(Icons.campaign_outlined, size: 14, color: _P.green), const SizedBox(width: 7), Expanded(child: Text(message, style: _T.label))]),
  );
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(decoration: BoxDecoration(color: _P.glass, border: Border.all(color: const Color(0x20FFFFFF)), borderRadius: BorderRadius.circular(6)), child: ClipRRect(borderRadius: BorderRadius.circular(6), child: child));
}

class _Artwork extends StatelessWidget {
  const _Artwork({this.url});
  final String? url;
  @override
  Widget build(BuildContext context) => url == null || url!.isEmpty ? const ColoredBox(color: _P.page) : Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: _P.page));
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.id, required this.size});
  final String id;
  final double size;
  @override
  Widget build(BuildContext context) => ClipOval(child: Avatar(photoId: id, size: size));
}

class _MicBadge extends StatelessWidget {
  const _MicBadge({required this.active});
  final bool active;
  @override
  Widget build(BuildContext context) => Container(width: 17, height: 17, decoration: BoxDecoration(color: active ? _P.green : const Color(0xFF777777), shape: BoxShape.circle, border: Border.all(color: _P.page, width: 1.2)), child: Icon(active ? Icons.mic : Icons.mic_off, size: 9, color: Colors.white));
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6), decoration: BoxDecoration(color: _P.panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x16FFFFFF))), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 13, color: Colors.white70), const SizedBox(width: 5), Text(text, style: _T.meta)]));
}

class _IconButton extends StatelessWidget {
  const _IconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: Colors.transparent, child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: Container(width: 38, height: 38, decoration: const BoxDecoration(color: _P.panel, shape: BoxShape.circle), child: Icon(icon, size: 20, color: Colors.white))));
}

class _Tool extends StatelessWidget {
  const _Tool({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(child: IconButton(onPressed: onTap, icon: Icon(icon, color: Colors.white70, size: 21), splashRadius: 19));
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();
  @override
  Widget build(BuildContext context) => const SizedBox(width: 7, height: 7, child: DecoratedBox(decoration: BoxDecoration(color: _P.red, shape: BoxShape.circle)));
}

class _StaticSwitch extends StatelessWidget {
  const _StaticSwitch({required this.enabled});
  final bool enabled;
  @override
  Widget build(BuildContext context) => Container(width: 38, height: 22, padding: const EdgeInsets.all(2), decoration: BoxDecoration(color: enabled ? _P.green : Colors.white24, borderRadius: BorderRadius.circular(20)), alignment: Alignment.centerRight, child: Container(width: 18, height: 18, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)));
}

class _P {
  static const page = Color(0xFF151515);
  static const panel = Color(0xFF252525);
  static const glass = Color(0xB0202020);
  static const overlay = Color(0xB8000000);
  static const empty = Color(0xFF9B9B9B);
  static const green = Color(0xFFA6D51C);
  static const red = Color(0xFFFF624E);
  static const heart = Color(0xFFFF5C4D);
}

class _T {
  static const title = TextStyle(fontFamily: 'Roboto', fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white);
  static const section = TextStyle(fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white);
  static const label = TextStyle(fontFamily: 'Roboto', fontSize: 12, color: Colors.white);
  static const small = TextStyle(fontFamily: 'Roboto', fontSize: 10, color: Colors.white70);
  static const meta = TextStyle(fontFamily: 'Roboto', fontSize: 12, color: Colors.white70);
  static const muted = TextStyle(fontFamily: 'Roboto', fontSize: 12, color: Colors.white54);
  static const timer = TextStyle(fontFamily: 'Roboto', fontSize: 13, color: Colors.white70);
}
