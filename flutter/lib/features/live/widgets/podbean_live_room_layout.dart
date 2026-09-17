import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/avatar.dart';
import '../../../repositories/authentication_repository.dart';
import '../comments/comments.dart';
import '../live_data.dart';
import '../live_host_provider.dart';
import '../live_room_telemetry_provider.dart';
import '../live_stage_provider.dart';
import '../live_voice_service.dart';
import 'creator_live_control_panel.dart';
import 'floating_reactions_layer.dart';
import 'live_room_hud.dart';
import 'reaction_fab.dart';
import 'share_sheet.dart';

/// Podbean-style live-room presentation layer.
///
/// This widget deliberately separates presentation from EcoCast's live-room
/// state/services. The room keeps the existing LiveKit, chat, gifts, reactions,
/// stage and recording architecture while the UI follows the compact dark
/// livestream composition used by the reference interface.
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

class _PodbeanLiveRoomLayoutState
    extends ConsumerState<PodbeanLiveRoomLayout> {
  LiveComment? _replyTo;
  bool _showChat = true;

  String get _userId => ref.read(currentUserProvider)?.id ?? 'demo-user';
  String get _userName =>
      ref.read(currentUserProvider)?.displayName ?? 'Listener';
  String get _userAvatar {
    final value = ref.read(currentUserProvider)?.avatarUrl ?? '';
    return value.isEmpty ? '1494790108377-be9c29b29330' : photoIdFromUrl(value);
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final stats = telemetry.stats ?? fallbackRoomStats(widget.room);
    final voice = ref.watch(liveVoiceProvider);
    final stage = ref.watch(liveStageStatusProvider(widget.room.id)).value;
    final hostState = widget.isHost ? ref.watch(liveHostProvider) : null;

    final speakers = [
      for (final speaker in stats.speakers)
        speaker.copyWith(speaking: speaker.speaking || voice.speaking.contains(speaker.id)),
    ];

    return Scaffold(
      backgroundColor: _PodbeanColors.page,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(child: _BackgroundArtwork(url: widget.room.coverUrl)),
            Positioned.fill(child: Container(color: _PodbeanColors.overlay)),
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final desktop = constraints.maxWidth >= 900;
                  return desktop
                      ? _DesktopRoom(
                          room: widget.room,
                          isHost: widget.isHost,
                          stats: stats,
                          speakers: speakers,
                          telemetryListeners: telemetry.listeners,
                          voice: voice,
                          stage: stage,
                          hostState: hostState,
                          showChat: _showChat,
                          userId: _userId,
                          userName: _userName,
                          userAvatar: _userAvatar,
                          replyTo: _replyTo,
                          onReply: (comment) => setState(() => _replyTo = comment),
                          onCancelReply: () => setState(() => _replyTo = null),
                          onExit: widget.onExitRequest,
                          onToggleChat: () => setState(() => _showChat = !_showChat),
                        )
                      : _MobileRoom(
                          room: widget.room,
                          isHost: widget.isHost,
                          stats: stats,
                          speakers: speakers,
                          telemetryListeners: telemetry.listeners,
                          voice: voice,
                          stage: stage,
                          hostState: hostState,
                          userId: _userId,
                          userName: _userName,
                          userAvatar: _userAvatar,
                          replyTo: _replyTo,
                          onReply: (comment) => setState(() => _replyTo = comment),
                          onCancelReply: () => setState(() => _replyTo = null),
                          onExit: widget.onExitRequest,
                          onToggleChat: () => setState(() => _showChat = !_showChat),
                        );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileRoom extends StatelessWidget {
  const _MobileRoom({
    required this.room,
    required this.isHost,
    required this.stats,
    required this.speakers,
    required this.telemetryListeners,
    required this.voice,
    required this.stage,
    required this.hostState,
    required this.userId,
    required this.userName,
    required this.userAvatar,
    required this.replyTo,
    required this.onReply,
    required this.onCancelReply,
    required this.onExit,
    required this.onToggleChat,
  });

  final LiveRoom room;
  final bool isHost;
  final LiveRoomStats stats;
  final List<LiveSpeaker> speakers;
  final List<ListenerViewer> telemetryListeners;
  final LiveVoiceState voice;
  final StageStatusData? stage;
  final LiveHostPanelState? hostState;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final ValueChanged<LiveComment> onReply;
  final VoidCallback onCancelReply;
  final VoidCallback onExit;
  final VoidCallback onToggleChat;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TopBar(
          room: room,
          stats: stats,
          isHost: isHost,
          onExit: onExit,
        ),
        const SizedBox(height: 6),
        _RoomMeta(stats: stats),
        const SizedBox(height: 8),
        _SpeakerGrid(
          speakers: speakers,
          maxSlots: 8,
          hostId: room.host.id,
          onSpeakerTap: isHost ? (speaker) => _moderate(context, speaker) : null,
        ),
        const SizedBox(height: 8),
        _PolicyBanner(),
        const SizedBox(height: 8),
        Expanded(
          child: _ChatPanel(
            room: room,
            userId: userId,
            isHost: isHost,
            replyTo: replyTo,
            onReply: onReply,
          ),
        ),
        if (stage?.status == StageStatus.pending || stage?.status == StageStatus.speaker)
          _StageStatusBar(roomId: room.id, stage: stage!, voice: voice),
        _BottomBar(
          room: room,
          isHost: isHost,
          voice: voice,
          onExit: onExit,
          onToggleChat: onToggleChat,
          userId: userId,
          userName: userName,
          userAvatar: userAvatar,
          replyTo: replyTo,
          onCancelReply: onCancelReply,
        ),
      ],
    );
  }

  static Future<void> _moderate(BuildContext context, LiveSpeaker speaker) async {
    if (speaker.isHost) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _PodbeanColors.panel,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.mic_off_outlined, color: Colors.white),
              title: Text(speaker.speaking ? 'Mute speaker' : 'Unmute speaker'),
              onTap: () => Navigator.pop(context),
            ),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined, color: Colors.white),
              title: const Text('Remove from stage'),
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopRoom extends StatelessWidget {
  const _DesktopRoom({
    required this.room,
    required this.isHost,
    required this.stats,
    required this.speakers,
    required this.telemetryListeners,
    required this.voice,
    required this.stage,
    required this.hostState,
    required this.showChat,
    required this.userId,
    required this.userName,
    required this.userAvatar,
    required this.replyTo,
    required this.onReply,
    required this.onCancelReply,
    required this.onExit,
    required this.onToggleChat,
  });

  final LiveRoom room;
  final bool isHost;
  final LiveRoomStats stats;
  final List<LiveSpeaker> speakers;
  final List<ListenerViewer> telemetryListeners;
  final LiveVoiceState voice;
  final StageStatusData? stage;
  final LiveHostPanelState? hostState;
  final bool showChat;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final ValueChanged<LiveComment> onReply;
  final VoidCallback onCancelReply;
  final VoidCallback onExit;
  final VoidCallback onToggleChat;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Column(
            children: [
              _TopBar(room: room, stats: stats, isHost: isHost, onExit: onExit),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _GlassPanel(
                        child: Column(
                          children: [
                            _RoomMeta(stats: stats),
                            const SizedBox(height: 10),
                            _SpeakerGrid(
                              speakers: speakers,
                              maxSlots: 8,
                              hostId: room.host.id,
                              onSpeakerTap: isHost ? (speaker) => _MobileRoom._moderate(context, speaker) : null,
                            ),
                            const SizedBox(height: 10),
                            Expanded(
                              child: _ChatPanel(
                                room: room,
                                userId: userId,
                                isHost: isHost,
                                replyTo: replyTo,
                                onReply: onReply,
                              ),
                            ),
                            if (stage?.status == StageStatus.pending || stage?.status == StageStatus.speaker)
                              _StageStatusBar(roomId: room.id, stage: stage!, voice: voice),
                            _BottomBar(
                              room: room,
                              isHost: isHost,
                              voice: voice,
                              onExit: onExit,
                              onToggleChat: onToggleChat,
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
                      width: 315,
                      child: _GlassPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(14, 14, 14, 10),
                              child: Text('Co-hosts/Speakers', style: _PodbeanText.section),
                            ),
                            _SpeakerGrid(
                              speakers: speakers,
                              maxSlots: 8,
                              hostId: room.host.id,
                              compact: true,
                              onSpeakerTap: isHost ? (speaker) => _MobileRoom._moderate(context, speaker) : null,
                            ),
                            const Divider(color: Color(0x16FFFFFF), height: 18),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              child: Row(
                                children: [
                                  const Expanded(child: Text('Call In', style: _PodbeanText.section)),
                                  Switch.adaptive(
                                    value: true,
                                    activeColor: _PodbeanColors.green,
                                    onChanged: (_) {},
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            _CallInList(speakers: speakers),
                            const Spacer(),
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  const Icon(Icons.wifi, size: 15, color: _PodbeanColors.green),
                                  const SizedBox(width: 6),
                                  Text(NetworkQualityChip.labelOf(stats.network), style: _PodbeanText.muted),
                                  const Spacer(),
                                  Text('${stats.listeners} listeners', style: _PodbeanText.muted),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.room, required this.stats, required this.isHost, required this.onExit});

  final LiveRoom room;
  final LiveRoomStats stats;
  final bool isHost;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              _Avatar(photoId: room.host.avatar, size: 46),
              const SizedBox(width: 9),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(room.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _PodbeanText.title),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.favorite, size: 13, color: _PodbeanColors.heart),
                        const SizedBox(width: 4),
                        Text(formatCompact(stats.listeners), style: _PodbeanText.meta),
                        const SizedBox(width: 9),
                        const Icon(Icons.equalizer, size: 13, color: _PodbeanColors.green),
                        const SizedBox(width: 3),
                        const Text('Lv.2', style: _PodbeanText.meta),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _CircleButton(icon: Icons.share_outlined, onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title)),
        const SizedBox(width: 7),
        _CircleButton(icon: isHost ? Icons.power_settings_new : Icons.close, onTap: onExit),
      ],
    );
  }
}

class _RoomMeta extends StatelessWidget {
  const _RoomMeta({required this.stats});
  final LiveRoomStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Pill(icon: Icons.emoji_events_outlined, text: 'Top Fans'),
        const SizedBox(width: 7),
        _Pill(icon: Icons.people_alt_outlined, text: formatCompact(stats.listeners)),
        const Spacer(),
        const _LiveTimerDot(),
        const SizedBox(width: 5),
        Text(_duration(stats.startedAt), style: _PodbeanText.timer),
      ],
    );
  }

  static String _duration(DateTime startedAt) {
    final d = DateTime.now().difference(startedAt);
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
  }
}

class _LiveTimerDot extends StatelessWidget {
  const _LiveTimerDot();
  @override
  Widget build(BuildContext context) => Container(width: 7, height: 7, decoration: const BoxDecoration(color: _PodbeanColors.red, shape: BoxShape.circle));
}

class _SpeakerGrid extends StatelessWidget {
  const _SpeakerGrid({required this.speakers, required this.maxSlots, required this.hostId, this.compact = false, this.onSpeakerTap});

  final List<LiveSpeaker> speakers;
  final int maxSlots;
  final String hostId;
  final bool compact;
  final ValueChanged<LiveSpeaker>? onSpeakerTap;

  @override
  Widget build(BuildContext context) {
    final visible = speakers.take(maxSlots).toList();
    final slots = List<LiveSpeaker?>.filled(maxSlots, null);
    for (var i = 0; i < visible.length; i++) slots[i] = visible[i];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: 3),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: compact ? 4 : 4,
        mainAxisSpacing: compact ? 12 : 16,
        crossAxisSpacing: compact ? 5 : 12,
        childAspectRatio: compact ? 0.9 : 1.0,
      ),
      itemCount: slots.length,
      itemBuilder: (context, index) {
        final speaker = slots[index];
        return _SpeakerSlot(
          speaker: speaker,
          index: index + 1,
          compact: compact,
          onTap: speaker == null ? null : () => onSpeakerTap?.call(speaker),
        );
      },
    );
  }
}

class _SpeakerSlot extends StatelessWidget {
  const _SpeakerSlot({required this.speaker, required this.index, required this.compact, this.onTap});
  final LiveSpeaker? speaker;
  final int index;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (speaker == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 48 : 58,
            height: compact ? 48 : 58,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: _PodbeanColors.emptyAvatar),
            child: Icon(Icons.person_add_alt_1_outlined, size: compact ? 22 : 26, color: Colors.white70),
          ),
          const SizedBox(height: 4),
          Text('#$index Call in', style: compact ? _PodbeanText.small : _PodbeanText.label),
        ],
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: compact ? 48 : 58,
                height: compact ? 48 : 58,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: speaker!.speaking ? _PodbeanColors.green : const Color(0x66444444), width: 2),
                ),
                child: _Avatar(photoId: speaker!.avatar, size: compact ? 44 : 54),
              ),
              if (speaker!.isHost)
                Positioned(top: -7, left: 3, child: _HostBadge()),
              Positioned(right: -1, bottom: -1, child: _MicBadge(active: speaker!.speaking)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            speaker!.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: compact ? _PodbeanText.small : _PodbeanText.label,
          ),
        ],
      ),
    );
  }
}

class _CallInList extends StatelessWidget {
  const _CallInList({required this.speakers});
  final List<LiveSpeaker> speakers;
  @override
  Widget build(BuildContext context) {
    final callers = speakers.where((s) => !s.isHost).take(3).toList();
    if (callers.isEmpty) return const Padding(padding: EdgeInsets.all(14), child: Text('No call-in requests', style: _PodbeanText.muted));
    return Column(children: [for (final caller in callers) ListTile(dense: true, leading: _Avatar(photoId: caller.avatar, size: 34), title: Text(caller.name, style: _PodbeanText.label), trailing: Container(width: 34, height: 34, decoration: const BoxDecoration(color: _PodbeanColors.green, shape: BoxShape.circle), child: const Icon(Icons.mic, size: 18, color: Colors.white)))]);
  }
}

class _ChatPanel extends StatelessWidget {
  const _ChatPanel({required this.room, required this.userId, required this.isHost, required this.replyTo, required this.onReply});
  final LiveRoom room;
  final String userId;
  final bool isHost;
  final LiveComment? replyTo;
  final ValueChanged<LiveComment> onReply;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: LiveCommentOverlay(
            roomId: room.id,
            currentUserId: userId,
            isHost: isHost,
            isModerator: isHost,
            maxVisible: 20,
            bottomOffset: 4,
            onReplyToComment: onReply,
            replyToComment: replyTo,
          ),
        ),
        Positioned(
          left: 12,
          top: 4,
          child: IgnorePointer(
            child: Text('Live Chat', style: _PodbeanText.section),
          ),
        ),
        Positioned.fill(child: IgnorePointer(child: Container(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0x22000000)])))),
      ],
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.room, required this.isHost, required this.voice, required this.onExit, required this.onToggleChat, required this.userId, required this.userName, required this.userAvatar, required this.replyTo, required this.onCancelReply});
  final LiveRoom room;
  final bool isHost;
  final LiveVoiceState voice;
  final VoidCallback onExit;
  final VoidCallback onToggleChat;
  final String userId;
  final String userName;
  final String userAvatar;
  final LiveComment? replyTo;
  final VoidCallback onCancelReply;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 46,
          child: Row(
            children: [
              _ToolbarButton(icon: Icons.menu, onTap: () => showCreatorLiveControlPanel(context, room: room)),
              _ToolbarButton(icon: Icons.music_note_outlined, onTap: () => showCreatorLiveControlPanel(context, room: room)),
              _ToolbarButton(icon: Icons.chat_bubble_outline, onTap: onToggleChat),
              _ToolbarButton(icon: voice.micEnabled ? Icons.mic : Icons.mic_off, onTap: () => refToggleMic(context, room, voice)),
              _ToolbarButton(icon: Icons.card_giftcard_outlined, onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title)),
              _ToolbarButton(icon: Icons.share_outlined, onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
          child: CommentInputWidget(
            roomId: room.id,
            currentUserId: userId,
            currentUserName: userName,
            currentUserAvatar: userAvatar,
            currentUserRole: CommentAuthorRole.viewer,
            replyToComment: replyTo,
            onCancelReply: onCancelReply,
            roomJoined: true,
          ),
        ),
      ],
    );
  }

  static void refToggleMic(BuildContext context, LiveRoom room, LiveVoiceState voice) {
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(liveVoiceProvider.notifier).setPublishEnabled(!voice.micEnabled);
  }
}

class _StageStatusBar extends StatelessWidget {
  const _StageStatusBar({required this.roomId, required this.stage, required this.voice});
  final int roomId;
  final StageStatusData stage;
  final LiveVoiceState voice;
  @override
  Widget build(BuildContext context) {
    final speaker = stage.status == StageStatus.speaker;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: speaker ? _PodbeanColors.green.withOpacity(.14) : _PodbeanColors.panel, borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0x18FFFFFF))),
      child: Row(
        children: [
          Icon(speaker ? Icons.mic : Icons.hourglass_top, size: 14, color: speaker ? _PodbeanColors.green : Colors.white70),
          const SizedBox(width: 7),
          Expanded(child: Text(speaker ? 'You are on stage' : 'Request sent — waiting for the host', style: _PodbeanText.label)),
          if (speaker) TextButton(onPressed: () { context.read(liveVoiceProvider.notifier).setPublishEnabled(false); }, child: const Text('Leave stage')),
        ],
      ),
    );
  }
}

class _PolicyBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      color: _PodbeanColors.panel,
      child: const Text(
        'Defamatory, harassing, obscene or racist content is prohibited. Please be respectful when participating in the live show.',
        style: TextStyle(fontFamily: 'Roboto', fontSize: 12, height: 1.35, color: _PodbeanColors.green),
      ),
    );
  }
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(decoration: BoxDecoration(color: _PodbeanColors.glass, border: Border.all(color: const Color(0x20FFFFFF)), borderRadius: BorderRadius.circular(6)), child: ClipRRect(borderRadius: BorderRadius.circular(6), child: child));
}

class _BackgroundArtwork extends StatelessWidget {
  const _BackgroundArtwork({this.url});
  final String? url;
  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) return const SizedBox.expand(child: ColoredBox(color: _PodbeanColors.page));
    return Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: _PodbeanColors.page));
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.photoId, required this.size});
  final String photoId;
  final double size;
  @override
  Widget build(BuildContext context) => ClipOval(child: Avatar(photoId: photoId, size: size));
}

class _HostBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2), color: const Color(0xFFD7C900), child: const Text('HOST', style: TextStyle(fontFamily: 'Roboto', fontSize: 7, fontWeight: FontWeight.w800, color: Colors.black)));
}

class _MicBadge extends StatelessWidget {
  const _MicBadge({required this.active});
  final bool active;
  @override
  Widget build(BuildContext context) => Container(width: 17, height: 17, decoration: BoxDecoration(color: active ? _PodbeanColors.green : const Color(0xFF777777), shape: BoxShape.circle, border: Border.all(color: _PodbeanColors.page, width: 1.2)), child: Icon(active ? Icons.mic : Icons.mic_off, size: 9, color: Colors.white));
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), decoration: BoxDecoration(color: _PodbeanColors.panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x16FFFFFF))), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 13, color: Colors.white70), const SizedBox(width: 5), Text(text, style: _PodbeanText.meta)]));
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: Colors.transparent, child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: Container(width: 38, height: 38, decoration: const BoxDecoration(color: _PodbeanColors.panel, shape: BoxShape.circle), child: Icon(icon, size: 20, color: Colors.white))));
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(child: IconButton(onPressed: onTap, icon: Icon(icon, color: Colors.white70, size: 21), splashRadius: 20));
}

class _PodbeanColors {
  static const page = Color(0xFF151515);
  static const panel = Color(0xFF252525);
  static const glass = Color(0xAA202020);
  static const overlay = Color(0xB0000000);
  static const emptyAvatar = Color(0xFF9B9B9B);
  static const green = Color(0xFFA6D51C);
  static const red = Color(0xFFFF624E);
  static const heart = Color(0xFFFF5C4D);
}

class _PodbeanText {
  static const title = TextStyle(fontFamily: 'Roboto', fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white);
  static const section = TextStyle(fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white);
  static const label = TextStyle(fontFamily: 'Roboto', fontSize: 12, color: Colors.white);
  static const small = TextStyle(fontFamily: 'Roboto', fontSize: 10, color: Colors.white70);
  static const meta = TextStyle(fontFamily: 'Roboto', fontSize: 12, color: Colors.white70);
  static const muted = TextStyle(fontFamily: 'Roboto', fontSize: 12, color: Colors.white54);
  static const timer = TextStyle(fontFamily: 'Roboto', fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white70);
}
