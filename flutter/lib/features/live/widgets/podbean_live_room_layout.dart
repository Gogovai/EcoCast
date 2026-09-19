import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/avatar.dart';
import '../../../repositories/authentication_repository.dart';
import '../../../repositories/live_host_repository.dart';
import '../../../repositories/podcast_repository.dart' show photoIdFromUrl;
import '../comments/comments.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import '../live_room_telemetry_provider.dart';
import '../live_stage_provider.dart';
import '../live_voice_service.dart';
import 'creator_live_control_panel.dart';
import 'gift_sheet.dart';
import 'share_sheet.dart';

class PodbeanLiveRoomLayout extends ConsumerStatefulWidget {
  const PodbeanLiveRoomLayout({super.key, required this.room, required this.isHost, required this.onExitRequest});
  final LiveRoom room;
  final bool isHost;
  final VoidCallback onExitRequest;
  @override ConsumerState<PodbeanLiveRoomLayout> createState() => _PodbeanLiveRoomLayoutState();
}

class _PodbeanLiveRoomLayoutState extends ConsumerState<PodbeanLiveRoomLayout> {
  LiveComment? _replyTo;
  bool _showGreeting = true;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 7), () {
      if (mounted) setState(() => _showGreeting = false);
    });
  }

  String get _userId => ref.read(currentUserProvider)?.id ?? '';
  String get _userName => ref.read(currentUserProvider)?.displayName ?? '';
  String get _userAvatar => photoIdFromUrl(ref.read(currentUserProvider)?.avatarUrl ?? '');

  @override
  Widget build(BuildContext context) {
    ref.watch(currentUserProvider);
    final hostState = ref.watch(liveHostProvider);
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final memberRole = ref.watch(liveRoomMyRoleProvider(widget.room.id)).value ?? 'listener';
    final canModerateChat = widget.isHost || memberRole == 'moderator' || memberRole == 'co_host';
    final stats = telemetry.stats;
    final stage = ref.watch(liveStageStatusProvider(widget.room.id)).value;
    final voice = ref.watch(liveVoiceProvider);

    if (stats == null) {
      return const Scaffold(
        backgroundColor: _LiveColors.background,
        body: Center(child: CircularProgressIndicator(strokeWidth: 2, color: _LiveColors.accent)),
      );
    }

    final content = _RoomContent(
      room: widget.room,
      stats: stats,
      hostState: hostState.host,
      isHost: widget.isHost,
      memberRole: memberRole,
      canModerateChat: canModerateChat,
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
      onRequestStage: _requestStage,
      onCancelStage: _cancelStage,
    );

    return Scaffold(
      backgroundColor: _LiveColors.background,
      resizeToAvoidBottomInset: false,
      body: SafeArea(bottom: false, child: content),
    );
  }

  Future<void> _requestStage() async {
    try {
      await ref.read(liveHostRepositoryProvider).requestToSpeak(widget.room.id);
    } catch (error) {
      final message = error.toString().replaceFirst('Bad state: ', '');
      _toast(message.isEmpty ? 'Could not send your call-in request.' : message);
    }
  }

  Future<void> _cancelStage() async {
    try {
      await ref.read(liveHostRepositoryProvider).cancelRequestToSpeak(widget.room.id);
    } catch (_) {
      _toast('Could not cancel the call-in request.');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }
}

class _RoomContent extends StatelessWidget {
  const _RoomContent({
    required this.room, required this.stats, required this.hostState, required this.isHost,
    required this.memberRole, required this.voice, required this.stage, required this.userId, required this.userName, required this.canModerateChat,
    required this.userAvatar, required this.replyTo, required this.showGreeting, required this.onReply,
    required this.onCancelReply, required this.onExit, required this.onRequestStage, required this.onCancelStage,
  });

  final LiveRoom room;
  final LiveRoomStats stats;
  final LiveHostState? hostState;
  final bool isHost;
  final String memberRole;
  final LiveVoiceState voice;
  final bool canModerateChat;
  final LiveStageStatus? stage;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final bool showGreeting;
  final ValueChanged<LiveComment> onReply;
  final VoidCallback onCancelReply;
  final VoidCallback onExit;
  final VoidCallback onRequestStage;
  final VoidCallback onCancelStage;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth >= 900 ? 980 : 620),
          child: Column(
            children: [
              _Header(room: room, stats: stats, isHost: isHost, onExit: onExit),
              const SizedBox(height: 4),
              _StatsBar(stats: stats),
              const SizedBox(height: 5),
              _SpeakerGrid(speakers: stats.speakers),
              if (showGreeting && (hostState?.greetingMessage.isNotEmpty ?? false))
                _GreetingBanner(message: hostState!.greetingMessage),
              const SizedBox(height: 3),
              Expanded(
                child: _Chat(
                  room: room,
                  userId: userId,
                  isHost: isHost,
                  isModerator: canModerateChat,
                  replyTo: replyTo,
                  onReply: onReply,
                ),
              ),
              if (isHost) _HostControlStrip(room: room, voice: voice, onEndLive: onExit),
              _BottomBar(
                room: room,
                isHost: isHost,
                memberRole: memberRole,
                voice: voice,
                stage: stage,
                giftsEnabled: hostState?.giftsEnabled ?? true,
                callInEnabled: hostState?.stageRequestsEnabled ?? true,
                onRequestStage: onRequestStage,
                onCancelStage: onCancelStage,
                onExit: onExit,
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
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.room, required this.stats, required this.isHost, required this.onExit});
  final LiveRoom room;
  final LiveRoomStats stats;
  final bool isHost;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          _HeaderIcon(
            icon: isHost ? Icons.tune_rounded : Icons.arrow_back_rounded,
            tooltip: isHost ? 'Room controls' : 'Leave room',
            onTap: isHost ? () => showCreatorLiveControlPanel(context, room: room, onEndLive: onExit) : onExit,
          ),
          const SizedBox(width: 6),
          _Avatar(id: room.host.avatar, size: 36),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(room.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _TextStyles.title),
                const SizedBox(height: 2),
                Text(isHost ? 'Your live room' : formatCompact(stats.listeners) + ' listening', style: _TextStyles.muted),
              ],
            ),
          ),
          _HeaderIcon(
            icon: Icons.share_outlined,
            tooltip: 'Share live room',
            onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title),
          ),
          if (isHost)
            _HeaderIcon(
              icon: Icons.more_horiz_rounded,
              tooltip: 'More room controls',
              onTap: () => showCreatorLiveControlPanel(context, room: room, onEndLive: onExit),
            ),
        ],
      ),
    );
  }
}

class _StatsBar extends StatelessWidget {
  const _StatsBar({required this.stats});
  final LiveRoomStats stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: _LiveColors.surface,
      child: Row(
        children: [
          const _LiveIndicator(),
          const SizedBox(width: 7),
          const Text('LIVE', style: _TextStyles.live),
          const SizedBox(width: 12),
          const Icon(Icons.people_outline_rounded, size: 15, color: _LiveColors.textSecondary),
          const SizedBox(width: 4),
          Text(formatCompact(stats.listeners) + ' listeners', style: _TextStyles.meta),
          const Spacer(),
          Text(_duration(stats.startedAt), style: _TextStyles.timer),
        ],
      ),
    );
  }

  static String _duration(DateTime startedAt) {
    final elapsed = DateTime.now().difference(startedAt);
    final h = elapsed.inHours.toString().padLeft(2, '0');
    final m = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h + ':' + m + ':' + s;
  }
}

class _SpeakerGrid extends StatelessWidget {
  const _SpeakerGrid({required this.speakers});
  final List<LiveSpeaker> speakers;

  @override
  Widget build(BuildContext context) {
    final items = <LiveSpeaker?>[...speakers.take(8)];
    while (items.length < 8) items.add(null);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4, mainAxisSpacing: 8, crossAxisSpacing: 4, childAspectRatio: .98,
        ),
        itemBuilder: (context, index) => _SpeakerSlot(speaker: items[index]),
      ),
    );
  }
}

class _SpeakerSlot extends StatelessWidget {
  const _SpeakerSlot({required this.speaker});
  final LiveSpeaker? speaker;

  @override
  Widget build(BuildContext context) {
    if (speaker == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 54, height: 54,
            decoration: const BoxDecoration(color: _LiveColors.empty, shape: BoxShape.circle),
            child: const Icon(Icons.add_rounded, size: 22, color: _LiveColors.textMuted),
          ),
          const SizedBox(height: 3),
          const Text('Open slot', style: _TextStyles.small),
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
              width: 54, height: 54, padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: speaker!.speaking ? _LiveColors.speaking : _LiveColors.divider,
                  width: 2,
                ),
              ),
              child: _Avatar(id: speaker!.avatar, size: 50),
            ),
            if (speaker!.isHost)
              Positioned(
                top: -3, left: 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  color: _LiveColors.accent,
                  child: const Text('HOST', style: TextStyle(fontSize: 7, fontWeight: FontWeight.w800, color: Colors.black)),
                ),
              ),
            Positioned(right: -1, bottom: -1, child: _MicBadge(active: speaker!.speaking)),
          ],
        ),
        const SizedBox(height: 3),
        Text(speaker!.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: _TextStyles.label),
      ],
    );
  }
}

class _Chat extends StatelessWidget {
  const _Chat({required this.room, required this.userId, required this.isHost, required this.isModerator, required this.replyTo, required this.onReply});
  final LiveRoom room;
  final String userId;
  final bool isHost;
  final bool isModerator;
  final LiveComment? replyTo;
  final ValueChanged<LiveComment> onReply;

  @override
  Widget build(BuildContext context) => LiveCommentOverlay(
    roomId: room.id,
    currentUserId: userId,
    isHost: isHost,
    isModerator: isModerator,
    maxVisible: 12,
    bottomOffset: 2,
    onReplyToComment: onReply,
    replyToComment: replyTo,
  );
}

class _HostControlStrip extends ConsumerWidget {
  const _HostControlStrip({required this.room, required this.voice, required this.onEndLive});
  final LiveRoom room;
  final LiveVoiceState voice;
  final VoidCallback onEndLive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      height: 42,
      color: _LiveColors.surface,
      child: Row(
        children: [
          const SizedBox(width: 8),
          const Icon(Icons.settings_voice_rounded, size: 16, color: _LiveColors.accent),
          const SizedBox(width: 7),
          const Expanded(child: Text('Host controls', style: _TextStyles.labelBold)),
          Text(voice.micEnabled ? 'Mic on' : 'Mic off', style: _TextStyles.muted),
          const SizedBox(width: 8),
          _SmallAction(
            icon: voice.micEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
            label: voice.micEnabled ? 'Mute' : 'Unmute',
            onTap: () => ref.read(liveVoiceProvider.notifier).setMicrophoneEnabled(!voice.micEnabled),
          ),
          const SizedBox(width: 7),
          _SmallAction(
            icon: Icons.tune_rounded,
            label: 'Manage',
            onTap: () => showCreatorLiveControlPanel(context, room: room, onEndLive: onEndLive),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.room, required this.isHost, required this.memberRole, required this.voice, required this.stage,
    required this.giftsEnabled, required this.callInEnabled, required this.onRequestStage,
    required this.onCancelStage, required this.onExit, required this.userId, required this.userName,
    required this.userAvatar, required this.replyTo, required this.onCancelReply,
  });

  final LiveRoom room;
  final bool isHost;
  final String memberRole;
  final LiveVoiceState voice;
  final LiveStageStatus? stage;
  final bool giftsEnabled;
  final bool callInEnabled;
  final VoidCallback onRequestStage;
  final VoidCallback onCancelStage;
  final VoidCallback onExit;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final VoidCallback onCancelReply;

  @override
  Widget build(BuildContext context) {
    final status = stage?.status ?? StageStatus.listener;
    final commentRole = isHost || memberRole == 'co_host'
        ? CommentAuthorRole.host
        : memberRole == 'moderator'
            ? CommentAuthorRole.moderator
            : CommentAuthorRole.viewer;
    final callAction = switch (status) {
      StageStatus.speaker => _ActionSpec(Icons.call_end_rounded, 'Leave stage', onCancelStage),
      StageStatus.pending => _ActionSpec(Icons.hourglass_top_rounded, 'Cancel call-in', onCancelStage),
      StageStatus.rejected => _ActionSpec(Icons.refresh_rounded, 'Call in again', onRequestStage),
      _ => _ActionSpec(Icons.phone_in_talk_outlined, callInEnabled ? 'Call in' : 'Call in off', callInEnabled ? onRequestStage : () {}),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isHost) _ActionButton(
            icon: Icons.card_giftcard_outlined,
            tooltip: giftsEnabled ? 'Send a gift' : 'Gifts disabled',
            enabled: giftsEnabled,
            onTap: () => showGiftSheet(context, roomId: room.id, recipientName: room.host.name),
          ),
          if (!isHost) const SizedBox(width: 1),
          if (!isHost) _ActionButton(
            icon: callAction.icon,
            tooltip: callAction.label,
            enabled: callInEnabled || status == StageStatus.pending || status == StageStatus.speaker || status == StageStatus.rejected,
            onTap: callAction.onTap,
          ),
          if (!isHost) const SizedBox(width: 2),
          Expanded(
            child: CommentInputWidget(
              roomId: room.id,
              currentUserId: userId,
              currentUserName: userName,
              currentUserAvatar: userAvatar,
              currentUserRole: commentRole,
              replyToComment: replyTo,
              onCancelReply: onCancelReply,
              roomJoined: true,
              showVoiceControl: false,
              showRoomActions: false,
            ),
          ),
          const SizedBox(width: 1),
          _ActionButton(
            icon: Icons.share_outlined,
            tooltip: 'Share live room',
            onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title),
          ),
          if (isHost) ...[
            const SizedBox(width: 1),
            _ActionButton(icon: Icons.power_settings_new_rounded, tooltip: 'End live room', onTap: onExit),
          ],
        ],
      ),
    );
  }
}

class _ActionSpec {
  const _ActionSpec(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.tooltip, required this.onTap, this.enabled = true});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Semantics(
    label: tooltip,
    button: true,
    enabled: enabled,
    child: GestureDetector(
      onTap: enabled ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 42, height: 42,
        child: Center(child: Icon(icon, size: 21, color: enabled ? _LiveColors.textSecondary : _LiveColors.textMuted)),
      ),
    ),
  );
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Row(
      children: [
        Icon(icon, size: 16, color: _LiveColors.textSecondary),
        const SizedBox(width: 4),
        Text(label, style: _TextStyles.small),
      ],
    ),
  );
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: tooltip,
    button: true,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(width: 40, height: 40, child: Center(child: Icon(icon, size: 21, color: _LiveColors.textPrimary))),
    ),
  );
}

class _GreetingBanner extends StatelessWidget {
  const _GreetingBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    color: _LiveColors.surface,
    child: Row(
      children: [
        const Icon(Icons.campaign_outlined, size: 15, color: _LiveColors.accent),
        const SizedBox(width: 7),
        Expanded(child: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis, style: _TextStyles.label)),
      ],
    ),
  );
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
  Widget build(BuildContext context) => SizedBox(
    width: 17, height: 17,
    child: Center(child: Icon(active ? Icons.mic_rounded : Icons.mic_off_rounded, size: 10, color: active ? _LiveColors.speaking : _LiveColors.textMuted)),
  );
}

class _LiveIndicator extends StatelessWidget {
  const _LiveIndicator();
  @override
  Widget build(BuildContext context) => Container(width: 7, height: 7, decoration: const BoxDecoration(color: _LiveColors.live, shape: BoxShape.circle));
}

class _LiveColors {
  static const background = Color(0xFF111111);
  static const surface = Color(0xFF1B1B1B);
  static const empty = Color(0xFF262626);
  static const divider = Color(0xFF444444);
  static const textPrimary = Color(0xFFF5F5F5);
  static const textSecondary = Color(0xFFB5B5B5);
  static const textMuted = Color(0xFF777777);
  static const accent = Color(0xFFFFA800);
  static const speaking = Color(0xFFA6D51C);
  static const live = Color(0xFFFF4444);
}

class _TextStyles {
  static const title = TextStyle(color: _LiveColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w700);
  static const label = TextStyle(color: _LiveColors.textPrimary, fontSize: 12);
  static const labelBold = TextStyle(color: _LiveColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w700);
  static const small = TextStyle(color: _LiveColors.textSecondary, fontSize: 10);
  static const muted = TextStyle(color: _LiveColors.textMuted, fontSize: 11);
  static const meta = TextStyle(color: _LiveColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600);
  static const live = TextStyle(color: _LiveColors.live, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1);
  static const timer = TextStyle(color: _LiveColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]);
}
