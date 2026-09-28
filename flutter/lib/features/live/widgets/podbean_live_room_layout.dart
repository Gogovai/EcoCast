import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/follow_button.dart';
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
import '../live_stage_provider.dart';
import '../live_voice_service.dart';
import 'creator_live_control_panel.dart';
import 'floating_reactions_layer.dart';
import 'gift_sheet.dart';
import 'live_hud_widgets.dart';
import 'share_sheet.dart';
import 'super_chat_banner.dart';
import 'super_chat_sheet.dart';

class PodbeanLiveRoomLayout extends ConsumerStatefulWidget {
  const PodbeanLiveRoomLayout({super.key, required this.room, required this.isHost, required this.onExitRequest});
  final LiveRoom room;
  final bool isHost;
  final VoidCallback onExitRequest;
  @override ConsumerState<PodbeanLiveRoomLayout> createState() => _PodbeanLiveRoomLayoutState();
}

class _PodbeanLiveRoomLayoutState extends ConsumerState<PodbeanLiveRoomLayout> {
  LiveComment? _replyTo;
  bool _chatVisible = true;
  bool _showStats = false;
  bool _showGreeting = true;
  final Set<String> _knownRequestIds = <String>{};
  bool _requestsInitialized = false;
  Timer? _greetingTimer;
  RealtimeChannel? _inviteChannel;
  String get _userId => ref.read(currentUserProvider)?.id ?? '';
  String get _userName => ref.read(currentUserProvider)?.displayName ?? '';
  String get _userAvatar => photoIdFromUrl(ref.read(currentUserProvider)?.avatarUrl ?? '');
  @override void initState() { super.initState(); _greetingTimer = Timer(const Duration(seconds: 15), () { if (mounted) setState(() { _showGreeting = false; }); }); }
  @override void dispose() { _greetingTimer?.cancel(); _inviteChannel?.unsubscribe(); super.dispose(); }

  void _ensureVoiceMatchesStage(LiveStageStatus? stage, LiveVoiceState voice, bool isHost) {
    final shouldPublish = isHost || stage?.status == StageStatus.speaker;
    if (shouldPublish) {
      if (!voice.canPublish) {
        final user = ref.read(currentUserProvider);
        if (user == null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(liveVoiceProvider.notifier).connect(widget.room.id, canPublish: true, user: user);
        });
      }
      return;
    }
    if (!voice.isConnected && voice.status == LiveVoiceStatus.idle) {
      final user = ref.read(currentUserProvider);
      if (user == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(liveVoiceProvider.notifier).connect(widget.room.id, canPublish: false, user: user);
      });
    }
  }
  void _toggleMic() {
    final voice = ref.read(liveVoiceProvider);
    ref.read(liveVoiceProvider.notifier).setMicrophoneEnabled(!voice.micEnabled);
  }
  @override
  Widget build(BuildContext context) {
    ref.watch(currentUserProvider);
    final hostState = ref.watch(liveHostProvider); final telemetry = ref.watch(liveRoomTelemetryProvider); final stats = telemetry.stats; final stage = ref.watch(liveStageStatusProvider(widget.room.id)).value; final voice = ref.watch(liveVoiceProvider);
    _ensureVoiceMatchesStage(stage, voice, widget.isHost);
    if (widget.isHost) _watchHostRequests(hostState.requests); else _watchListenerInvites();
    if (stats == null) return const Scaffold(backgroundColor: AppColors.background, body: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    final voiceSpeaking = voice.speaking;
    final speakers = [for (final s in stats.speakers) s.speaking || voiceSpeaking.contains(s.id) ? s.copyWith(speaking: true) : s];
    void toggleStats() => setState(() { _showStats = !_showStats; });
    return Scaffold(backgroundColor: AppColors.background, resizeToAvoidBottomInset: true, body: SafeArea(bottom: false, child: Stack(children: [
      Positioned.fill(child: _RoomBackdrop(room: widget.room)), Positioned.fill(child: Container(color: AppColors.liveRoomScrim)),
      Positioned.fill(child: LayoutBuilder(builder: (context, constraints) => constraints.maxWidth >= 900
          ? _DesktopRoom(room: widget.room, stats: stats, hostState: hostState.host, speakers: speakers, isHost: widget.isHost, showStats: _showStats, onToggleStats: toggleStats, voice: voice, stage: stage, userId: _userId, userName: _userName, userAvatar: _userAvatar, replyTo: _replyTo, chatVisible: _chatVisible, showGreeting: _showGreeting, onReply: (c) => setState(() { _replyTo = c; }), onCancelReply: () => setState(() { _replyTo = null; }), onExit: widget.onExitRequest, onToggleChat: () => setState(() { _chatVisible = !_chatVisible; }), onRequestStage: _requestStage, onCancelStage: _cancelStage, onToggleMic: _toggleMic)
          : _MobileRoom(room: widget.room, stats: stats, hostState: hostState.host, speakers: speakers, isHost: widget.isHost, showStats: _showStats, onToggleStats: toggleStats, voice: voice, stage: stage, userId: _userId, userName: _userName, userAvatar: _userAvatar, replyTo: _replyTo, showGreeting: _showGreeting, onReply: (c) => setState(() { _replyTo = c; }), onCancelReply: () => setState(() { _replyTo = null; }), onExit: widget.onExitRequest, onToggleChat: () => setState(() { _chatVisible = !_chatVisible; }), onRequestStage: _requestStage, onCancelStage: _cancelStage, onToggleMic: _toggleMic))),
      if (!widget.isHost) Positioned.fill(child: FloatingReactionsLayer(roomId: widget.room.id)),
      Positioned(
        top: 70,
        left: 20,
        right: 20,
        child: _ScriptureOverlayWatch(roomId: widget.room.id, isHost: widget.isHost),
      ),
      if (voice.needsAudioUnlock)
        const Positioned(top: 12, left: 12, right: 12, child: _AudioUnlockBanner()),
    ])));
  }
  void _watchHostRequests(List<SpeakerRequest> requests) { if (!_requestsInitialized) { _knownRequestIds.addAll(requests.map((r) => r.id)); _requestsInitialized = true; return; } for (final request in requests) { if (_knownRequestIds.add(request.id) && mounted) WidgetsBinding.instance.addPostFrameCallback((_) { if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 5), content: Row(children: [_Avatar(id: request.avatar, size: 34), const SizedBox(width: 10), Expanded(child: Text('${request.name} wants to join the stage')), TextButton(onPressed: () => showCreatorLiveControlPanel(context, room: widget.room), child: const Text('VIEW'))]))); }); } }
  void _watchListenerInvites() { final client = SupabaseConfig.tryResolveClient(); if (client == null) return; if (_inviteChannel != null) return; _inviteChannel = client.channel('invites:${widget.room.id}'); _inviteChannel?.onBroadcast(event: 'stage_invite', callback: (payload) { try { final data = Map<String, dynamic>.from(payload as Map); final targetUserId = data['userId'] as String?; final hostName = data['hostName'] as String? ?? 'The host'; if (targetUserId != null && targetUserId == _userId && mounted) { _showInviteNotification(hostName); } } catch (_) {} }).subscribe(); }
  void _showInviteNotification(String hostName) { final snackBar = SnackBar(duration: const Duration(seconds: 15), behavior: SnackBarBehavior.floating, content: Row(children: [const Icon(Icons.record_voice_over, color: AppColors.amber, size: 18), const SizedBox(width: 10), Expanded(child: Text('$hostName invited you to join the stage')),]), action: SnackBarAction(label: 'Accept', textColor: AppColors.amber, onPressed: () { _acceptInvite(); ScaffoldMessenger.of(context).hideCurrentSnackBar(); }),); ScaffoldMessenger.of(context).showSnackBar(snackBar); Timer(const Duration(seconds: 15), () { if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar(); }); }
  Future<void> _requestStage() async { try { await ref.read(liveHostRepositoryProvider).requestToSpeak(widget.room.id); _toast('Request sent. Waiting for the host.'); } catch (_) { _toast('Could not send your request.'); } }
  Future<void> _acceptInvite() async {
    final stage = ref.read(liveStageStatusProvider(widget.room.id)).value;
    if (stage?.status == StageStatus.speaker) {
      _toast('You are on stage.');
      return;
    }
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    try {
      ref.read(liveVoiceProvider.notifier).connect(widget.room.id, canPublish: true, user: user);
      _toast('Joined the stage.');
    } catch (_) {
      _toast('Could not connect audio.');
    }
  }
  Future<void> _cancelStage() async { try { await ref.read(liveHostRepositoryProvider).cancelRequestToSpeak(widget.room.id); _toast('Stage request cancelled.'); } catch (_) { _toast('Could not cancel the request.'); } }
  void _toast(String text) { if (mounted) ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating)); }
}

class _MobileRoom extends StatelessWidget {
  const _MobileRoom({required this.room, required this.stats, required this.hostState, required this.speakers, required this.isHost, required this.voice, required this.stage, required this.userId, required this.userName, required this.userAvatar, required this.replyTo, required this.showGreeting, required this.onReply, required this.onCancelReply, required this.onExit, required this.onToggleChat, required this.onRequestStage, required this.onCancelStage, required this.onToggleMic, required this.showStats, required this.onToggleStats});
  final LiveRoom room; final LiveRoomStats stats; final LiveHostState? hostState; final List<LiveSpeaker> speakers; final bool isHost; final LiveVoiceState voice; final LiveStageStatus? stage; final String userId; final String userName; final String userAvatar; final LiveComment? replyTo; final bool showGreeting; final ValueChanged<LiveComment> onReply; final VoidCallback onCancelReply; final VoidCallback onExit; final VoidCallback onToggleChat; final VoidCallback onRequestStage; final VoidCallback onCancelStage; final VoidCallback onToggleMic; final bool showStats; final VoidCallback onToggleStats;
  @override Widget build(BuildContext context) {
    final composerRole = isHost ? CommentAuthorRole.host : (stage?.status == StageStatus.speaker ? CommentAuthorRole.speaker : CommentAuthorRole.viewer);
    return Column(children: [_Header(room: room, stats: stats, isHost: isHost, onExit: onExit, showStats: showStats, onToggleStats: onToggleStats), const SizedBox(height: 7), _MetaRow(stats: stats, roomId: room.id), const SizedBox(height: 7), NowSpeakingBanner(speakers: speakers), const SizedBox(height: 7), if (showStats) RoomStatsPanel(stats: stats, onClose: onToggleStats), _SpeakerGrid(speakers: speakers, slots: 8), const SizedBox(height: 4), _AudienceRow(), if (showGreeting && (hostState?.greetingMessage.isNotEmpty ?? false)) _GreetingBanner(message: hostState?.greetingMessage ?? ''), SuperChatBanner(roomId: room.id), const SizedBox(height: 5), Expanded(child: _Chat(room: room, userId: userId, isHost: isHost, replyTo: replyTo, onReply: onReply)), CommentInputWidget(roomId: room.id, currentUserId: userId, currentUserName: userName, currentUserAvatar: userAvatar, currentUserRole: composerRole, replyToComment: replyTo, onCancelReply: onCancelReply, roomJoined: true, showVoiceControl: false), _Toolbar(room: room, isHost: isHost, voice: voice, stage: stage, canGift: hostState?.giftsEnabled ?? true, onToggleChat: onToggleChat, onExit: onExit, onRequestStage: onRequestStage, onLeaveStage: onCancelStage, onToggleMic: onToggleMic)]);
  }
}

class _DesktopRoom extends StatelessWidget {
  const _DesktopRoom({required this.room, required this.stats, required this.hostState, required this.speakers, required this.isHost, required this.voice, required this.stage, required this.userId, required this.userName, required this.userAvatar, required this.replyTo, required this.chatVisible, required this.showGreeting, required this.onReply, required this.onCancelReply, required this.onExit, required this.onToggleChat, required this.onRequestStage, required this.onCancelStage, required this.onToggleMic, required this.showStats, required this.onToggleStats});
  final LiveRoom room; final LiveRoomStats stats; final LiveHostState? hostState; final List<LiveSpeaker> speakers; final bool isHost; final LiveVoiceState voice; final LiveStageStatus? stage; final String userId; final String userName; final String userAvatar; final LiveComment? replyTo; final bool chatVisible; final bool showGreeting; final ValueChanged<LiveComment> onReply; final VoidCallback onCancelReply; final VoidCallback onExit; final VoidCallback onToggleChat; final VoidCallback onRequestStage; final VoidCallback onCancelStage; final VoidCallback onToggleMic; final bool showStats; final VoidCallback onToggleStats;
  @override Widget build(BuildContext context) {
    final composerRole = isHost ? CommentAuthorRole.host : (stage?.status == StageStatus.speaker ? CommentAuthorRole.speaker : CommentAuthorRole.viewer);
    return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1180), child: Padding(padding: const EdgeInsets.all(18), child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: _GlassPanel(child: Column(children: [_Header(room: room, stats: stats, isHost: isHost, onExit: onExit, showStats: showStats, onToggleStats: onToggleStats), _MetaRow(stats: stats, roomId: room.id), const SizedBox(height: 4), NowSpeakingBanner(speakers: speakers), const SizedBox(height: 4), if (showStats) RoomStatsPanel(stats: stats, onClose: onToggleStats), _SpeakerGrid(speakers: speakers, slots: 8), const SizedBox(height: 4), _AudienceRow(), if (showGreeting && (hostState?.greetingMessage.isNotEmpty ?? false)) _GreetingBanner(message: hostState?.greetingMessage ?? ''), SuperChatBanner(roomId: room.id), if (chatVisible) Expanded(child: _Chat(room: room, userId: userId, isHost: isHost, replyTo: replyTo, onReply: onReply)) else const Spacer(), CommentInputWidget(roomId: room.id, currentUserId: userId, currentUserName: userName, currentUserAvatar: userAvatar, currentUserRole: composerRole, replyToComment: replyTo, onCancelReply: onCancelReply, roomJoined: true, showVoiceControl: false), _Toolbar(room: room, isHost: isHost, voice: voice, stage: stage, canGift: hostState?.giftsEnabled ?? true, onToggleChat: onToggleChat, onExit: onExit, onRequestStage: onRequestStage, onLeaveStage: onCancelStage, onToggleMic: onToggleMic)]))), const SizedBox(width: 12), SizedBox(width: 320, child: _GlassPanel(child: _DesktopSidePanel(speakers: speakers, stats: stats, hostState: hostState)))]))));
  }
}

class _DesktopSidePanel extends StatelessWidget { const _DesktopSidePanel({required this.speakers, required this.stats, required this.hostState}); final List<LiveSpeaker> speakers; final LiveRoomStats stats; final LiveHostState? hostState; @override Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Padding(padding: EdgeInsets.fromLTRB(14, 14, 14, 8), child: Text('Co-hosts / Speakers', style: _T.section)), _SpeakerGrid(speakers: speakers, slots: 8, compact: true), const Divider(height: 22, color: AppColors.cardBorder), Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(children: [const Expanded(child: Text('Call In', style: _T.section)), Text(hostState?.stageRequestsEnabled == true ? 'ON' : 'OFF', style: _T.muted)])), const SizedBox(height: 8), Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('Listeners can request a microphone and wait for host approval.', style: _T.muted)), const Spacer(), Padding(padding: const EdgeInsets.all(14), child: Row(children: [const Icon(Icons.wifi, size: 15, color: AppColors.amber), const SizedBox(width: 6), const Text('Connected', style: _T.muted), const Spacer(), Text('${stats.listeners} listeners', style: _T.muted)]))]); }
class _Header extends StatelessWidget { const _Header({required this.room, required this.stats, required this.isHost, required this.onExit, required this.showStats, required this.onToggleStats}); final LiveRoom room; final LiveRoomStats stats; final bool isHost; final VoidCallback onExit; final bool showStats; final VoidCallback onToggleStats; @override Widget build(BuildContext context) => Row(children: [_Avatar(id: room.host.avatar, size: 46), const SizedBox(width: 9), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(room.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _T.title), const SizedBox(height: 2), Row(children: [const Icon(Icons.people_alt_outlined, size: 13, color: AppColors.amber), const SizedBox(width: 4), Text(formatCompact(stats.listeners), style: _T.meta), const SizedBox(width: 9), const Text('LIVE', style: _T.meta)])])), if (!isHost) ...[FollowButton(podcastId: room.host.id, compact: true), const SizedBox(width: 6)], _IconButton(icon: showStats ? Icons.insights : Icons.insights_outlined, onTap: onToggleStats), const SizedBox(width: 6), _IconButton(icon: Icons.share_outlined, onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title)), const SizedBox(width: 6), _IconButton(icon: isHost ? Icons.tune : Icons.close, onTap: isHost ? () => showCreatorLiveControlPanel(context, room: room) : onExit)]); }
class _MetaRow extends ConsumerWidget { const _MetaRow({required this.stats, required this.roomId}); final LiveRoomStats stats; final int roomId; @override Widget build(BuildContext context, WidgetRef ref) { final reactions = ref.watch(liveReactionProvider).total; return Row(children: [_Pill(icon: Icons.emoji_events_outlined, text: 'Top Fans'), const SizedBox(width: 7), GestureDetector(onTap: () => _showParticipantsSheet(context), child: _Pill(icon: Icons.people_alt_outlined, text: formatCompact(stats.listeners))), if (reactions > 0) ...[const SizedBox(width: 7), _Pill(icon: Icons.favorite_rounded, text: formatCompact(reactions))], const Spacer(), const _LiveDot(), const SizedBox(width: 5), Text(_formatDuration(stats.startedAt), style: _T.timer)]); } static String _formatDuration(DateTime startedAt) { final d = DateTime.now().difference(startedAt); final h = d.inHours.toString().padLeft(2, '0'); final m = d.inMinutes.remainder(60).toString().padLeft(2, '0'); final s = d.inSeconds.remainder(60).toString().padLeft(2, '0'); return '$h:$m:$s'; } void _showParticipantsSheet(BuildContext context) { showModalBottomSheet<void>(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (_) => _ParticipantsSheet(roomId: roomId)); } }

class _ParticipantsSheet extends ConsumerWidget { const _ParticipantsSheet({required this.roomId}); final int roomId; @override Widget build(BuildContext context, WidgetRef ref) { final stats = ref.watch(liveRoomTelemetryProvider).stats; final listeners = ref.watch(liveRoomTelemetryProvider).listeners; final speakers = stats?.speakers ?? []; return DraggableScrollableSheet(initialChildSize: 0.55, minChildSize: 0.3, maxChildSize: 0.85, builder: (context, scrollController) => Container(decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(16))), child: Column(children: [Container(width: 36, height: 4, margin: const EdgeInsets.only(top: 12), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))), const SizedBox(height: 14), Text('Participants', style: _T.section), const SizedBox(height: 10), Expanded(child: ListView(controller: scrollController, padding: const EdgeInsets.symmetric(horizontal: 16), children: [if (speakers.isNotEmpty) ...[Text('ON STAGE', style: _T.meta), const SizedBox(height: 8), for (final s in speakers) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [_Avatar(id: s.avatar, size: 36), const SizedBox(width: 10), Expanded(child: Text(s.name, style: _T.label)), if (s.isHost) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(4)), child: const Text('HOST', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: Colors.black))) else if (s.speaking) Icon(Icons.mic, size: 14, color: AppColors.amber)])), const SizedBox(height: 12)], if (listeners.isNotEmpty) ...[Text('LISTENERS (${listeners.length})', style: _T.meta), const SizedBox(height: 8), for (final l in listeners) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [_Avatar(id: l.avatar, size: 36), const SizedBox(width: 10), Expanded(child: Text(l.name, style: _T.label))]))], if (speakers.isEmpty && listeners.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 40), child: Text('No participants yet', style: _T.muted))]))]))); } }
class _SpeakerGrid extends StatelessWidget { const _SpeakerGrid({required this.speakers, required this.slots, this.compact = false}); final List<LiveSpeaker> speakers; final int slots; final bool compact; @override Widget build(BuildContext context) { final items = <LiveSpeaker?>[...speakers.take(slots)]; while (items.length < slots) items.add(null); return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 2), itemCount: items.length, gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: compact ? 10 : 14, crossAxisSpacing: compact ? 5 : 10, childAspectRatio: compact ? .86 : .92), itemBuilder: (context, i) => _SpeakerSlot(speaker: items[i], index: i + 1, compact: compact)); } }
class _SpeakerSlot extends StatelessWidget { const _SpeakerSlot({required this.speaker, required this.index, required this.compact}); final LiveSpeaker? speaker; final int index; final bool compact; @override Widget build(BuildContext context) { final size = compact ? 48.0 : 58.0; if (speaker == null) return Column(mainAxisSize: MainAxisSize.min, children: [Container(width: size, height: size, decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.surfaceSubtle), child: Icon(Icons.mic_none, size: compact ? 21 : 25, color: Colors.white54)), const SizedBox(height: 4), Text('Call in', style: compact ? _T.small : _T.label, textAlign: TextAlign.center)]); return Column(mainAxisSize: MainAxisSize.min, children: [Stack(clipBehavior: Clip.none, children: [Container(width: size, height: size, padding: const EdgeInsets.all(2), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: speaker!.speaking ? AppColors.amber : AppColors.pillBorder, width: 2)), child: _Avatar(id: speaker!.avatar, size: size - 4)), if (speaker!.isHost) Positioned(top: -5, left: 3, child: Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2), color: AppColors.gold, child: const Text('HOST', style: TextStyle(fontSize: 7, fontWeight: FontWeight.w800, color: Colors.black)))), Positioned(right: -1, bottom: -1, child: _MicBadge(active: speaker!.speaking))]), const SizedBox(height: 4), Text(speaker!.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: compact ? _T.small : _T.label)]); } }
class _Chat extends StatelessWidget { const _Chat({required this.room, required this.userId, required this.isHost, required this.replyTo, required this.onReply}); final LiveRoom room; final String userId; final bool isHost; final LiveComment? replyTo; final ValueChanged<LiveComment> onReply; @override Widget build(BuildContext context) => LiveCommentOverlay(roomId: room.id, currentUserId: userId, isHost: isHost, isModerator: isHost, maxVisible: 50, bottomOffset: 3, onReplyToComment: onReply, replyToComment: replyTo); }
class _Toolbar extends StatelessWidget { const _Toolbar({required this.room, required this.isHost, required this.voice, required this.stage, required this.canGift, required this.onToggleChat, required this.onExit, required this.onRequestStage, required this.onLeaveStage, required this.onToggleMic}); final LiveRoom room; final bool isHost; final LiveVoiceState voice; final LiveStageStatus? stage; final bool canGift; final VoidCallback onToggleChat; final VoidCallback onExit; final VoidCallback onRequestStage; final VoidCallback onLeaveStage; final VoidCallback onToggleMic; @override Widget build(BuildContext context) { final isOnStage = stage?.status == StageStatus.speaker; final isPending = stage?.status == StageStatus.pending; final isRejected = stage?.status == StageStatus.rejected; return Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 8), child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: const BoxDecoration(color: AppColors.surfaceSubtle, borderRadius: BorderRadius.all(Radius.circular(26))), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [if (!isHost) ...[_ToolButton(icon: Icons.card_giftcard, label: 'Gift', onTap: canGift ? () => showGiftSheet(context, roomId: room.id, recipientName: room.host.name) : () => _disabled(context, 'Gifts are turned off.')), _ToolButton(icon: Icons.workspace_premium_rounded, label: 'Super', onTap: () => showSuperChatSheet(context, roomId: room.id, userName: '', userAvatar: '')), if (isOnStage) ...[_ToolButton(icon: voice.micEnabled ? Icons.mic : Icons.mic_off, label: voice.micEnabled ? 'Mic' : 'Muted', onTap: onToggleMic, isActive: voice.micEnabled), _ToolButton(icon: Icons.call_end, label: 'Leave', onTap: onLeaveStage, activeColor: AppColors.red)] else ...[_ToolButton(icon: isPending ? Icons.hourglass_top : (isRejected ? Icons.refresh : Icons.phone), label: isPending ? 'Pending' : (isRejected ? 'Retry' : 'Call'), onTap: isPending ? onLeaveStage : onRequestStage)]] else ...[_ToolButton(icon: Icons.power_settings_new, label: 'End', onTap: onExit, activeColor: AppColors.red), _ToolButton(icon: voice.micEnabled ? Icons.mic : Icons.mic_off, label: voice.micEnabled ? 'Mic' : 'Muted', onTap: onToggleMic, isActive: voice.micEnabled), _ToolButton(icon: Icons.tune, label: 'Controls', onTap: () => showCreatorLiveControlPanel(context, room: room))]]))); } void _disabled(BuildContext context, String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating)); }
class _ToolButton extends StatelessWidget { const _ToolButton({required this.icon, required this.label, required this.onTap, this.isActive = false, this.activeColor}); final IconData icon; final String label; final VoidCallback onTap; final bool isActive; final Color? activeColor; @override Widget build(BuildContext context) { final color = isActive ? (activeColor ?? AppColors.amber) : Colors.white70; return GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: SizedBox(width: 42, child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [Icon(icon, color: color, size: 22), const SizedBox(height: 3), Text(label, style: TextStyle(color: isActive ? color : Colors.white54, fontSize: 10, fontWeight: isActive ? FontWeight.w600 : FontWeight.w400), maxLines: 1, overflow: TextOverflow.ellipsis)]))); } }
class _GreetingBanner extends StatelessWidget { const _GreetingBanner({required this.message}); final String message; @override Widget build(BuildContext context) => Container(margin: const EdgeInsets.fromLTRB(8, 3, 8, 3), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), color: AppColors.surface, child: Row(children: [const Icon(Icons.waving_hand_rounded, size: 18, color: AppColors.amber), const SizedBox(width: 8), Expanded(child: Text(message, style: _T.label))])); }
class _AudioUnlockBanner extends ConsumerWidget { const _AudioUnlockBanner(); @override Widget build(BuildContext context, WidgetRef ref) => Material(color: Colors.transparent, child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.amberLine), borderRadius: BorderRadius.circular(10)), child: Row(children: [const Icon(Icons.volume_up_rounded, size: 18, color: AppColors.amber), const SizedBox(width: 9), const Expanded(child: Text('Your browser blocked autoplay. Tap to enable the live audio.', style: _T.label)), TextButton(key: const ValueKey('audio-unlock-button'), onPressed: () => ref.read(liveVoiceProvider.notifier).unlockAudio(), child: const Text('Enable audio', style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w700)))]))); }
class _ScriptureOverlayWatch extends ConsumerStatefulWidget { const _ScriptureOverlayWatch({required this.roomId, required this.isHost}); final int roomId; final bool isHost; @override ConsumerState<_ScriptureOverlayWatch> createState() => _ScriptureOverlayWatchState(); }
class _ScriptureOverlayWatchState extends ConsumerState<_ScriptureOverlayWatch> { bool _navLoading = false; @override void initState() { super.initState(); WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) ref.read(scriptureBroadcastProvider.notifier).subscribe(widget.roomId); }); } Future<void> _goToPreviousVerse() async { final passage = ref.read(scriptureBroadcastProvider); if (passage == null || _navLoading) return; setState(() => _navLoading = true); final repo = ref.read(bibleRepositoryProvider); final prev = await repo.previousVerse(version: passage.version, book: passage.book, chapter: passage.chapter, verse: passage.verseStart); if (!mounted) return; if (prev != null) { final newPassage = ScripturePassage(version: prev.version, book: prev.book, chapter: prev.chapter, verseStart: prev.verse, verseEnd: prev.verse, verses: [prev]); ref.read(scriptureBroadcastProvider.notifier).broadcast(newPassage); } setState(() => _navLoading = false); } Future<void> _goToNextVerse() async { final passage = ref.read(scriptureBroadcastProvider); if (passage == null || _navLoading) return; setState(() => _navLoading = true); final repo = ref.read(bibleRepositoryProvider); final next = await repo.nextVerse(version: passage.version, book: passage.book, chapter: passage.chapter, verse: passage.verseStart); if (!mounted) return; if (next != null) { final newPassage = ScripturePassage(version: next.version, book: next.book, chapter: next.chapter, verseStart: next.verse, verseEnd: next.verse, verses: [next]); ref.read(scriptureBroadcastProvider.notifier).broadcast(newPassage); } setState(() => _navLoading = false); } @override Widget build(BuildContext context) { final passage = ref.watch(scriptureBroadcastProvider); if (passage == null) return const SizedBox.shrink(); final notifier = ref.read(scriptureBroadcastProvider.notifier); return ScriptureOverlay(passage: passage, isHost: widget.isHost, onDismiss: widget.isHost ? notifier.clear : notifier.dismissLocal, onPreviousVerse: widget.isHost ? _goToPreviousVerse : null, onNextVerse: widget.isHost ? _goToNextVerse : null, navLoading: _navLoading); } }
class _AudienceRow extends ConsumerWidget {
  const _AudienceRow();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listeners = ref.watch(liveRoomTelemetryProvider).listeners;
    if (listeners.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: listeners.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final l = listeners[i];
          return Tooltip(
            message: l.name,
            child: _Avatar(id: l.avatar, size: 32),
          );
        },
      ),
    );
  }
}

class _GlassPanel extends StatelessWidget { const _GlassPanel({required this.child}); final Widget child; @override Widget build(BuildContext context) => Container(decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.cardBorder), borderRadius: BorderRadius.circular(6)), child: ClipRRect(borderRadius: BorderRadius.circular(6), child: child)); }
class _RoomBackdrop extends StatelessWidget { const _RoomBackdrop({required this.room}); final LiveRoom room; @override Widget build(BuildContext context) { final url = room.coverUrl; if (url != null && url.isNotEmpty) { return Stack(fit: StackFit.expand, children: [AppNetworkImage(url: url), const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black54, Colors.black87], stops: [0.0, 1.0])))]); } return const _DefaultBrandingGradient(); } }
class _DefaultBrandingGradient extends StatelessWidget { const _DefaultBrandingGradient(); @override Widget build(BuildContext context) => const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)]))); }
class _Avatar extends StatelessWidget { const _Avatar({required this.id, required this.size}); final String id; final double size; @override Widget build(BuildContext context) => ClipOval(child: Avatar(photoId: id, size: size)); }
class _MicBadge extends StatelessWidget { const _MicBadge({required this.active}); final bool active; @override Widget build(BuildContext context) => Container(width: 17, height: 17, decoration: BoxDecoration(color: active ? AppColors.amber : AppColors.textTertiary, shape: BoxShape.circle, border: Border.all(color: AppColors.background, width: 1.2)), child: Icon(active ? Icons.mic : Icons.mic_off, size: 9, color: Colors.white)); }
class _Pill extends StatelessWidget { const _Pill({required this.icon, required this.text}); final IconData icon; final String text; @override Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.cardBorder)), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 13, color: Colors.white70), const SizedBox(width: 5), Text(text, style: _T.meta)])); }
class _IconButton extends StatelessWidget { const _IconButton({required this.icon, required this.onTap}); final IconData icon; final VoidCallback onTap; @override Widget build(BuildContext context) => Material(color: Colors.transparent, child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: Container(width: 38, height: 38, decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle), child: Icon(icon, size: 20, color: Colors.white)))); }
class _LiveDot extends StatelessWidget { const _LiveDot(); @override Widget build(BuildContext context) => Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppColors.amber, shape: BoxShape.circle)); }
class _T { static const title = TextStyle(fontFamily: AppTypography.fontFamily, color: AppColors.textPrimary, fontSize: AppTypography.titleM, fontWeight: FontWeight.w700); static const section = TextStyle(fontFamily: AppTypography.fontFamily, color: AppColors.textPrimary, fontSize: AppTypography.bodyL, fontWeight: FontWeight.w700); static const label = TextStyle(fontFamily: AppTypography.fontFamily, color: AppColors.textPrimary, fontSize: AppTypography.bodyS); static const small = TextStyle(fontFamily: AppTypography.fontFamily, color: AppColors.textSecondary, fontSize: AppTypography.bodyS); static const meta = TextStyle(fontFamily: AppTypography.fontFamily, color: AppColors.textSecondary, fontSize: AppTypography.bodyS, fontWeight: FontWeight.w600); static const muted = TextStyle(fontFamily: AppTypography.fontFamily, color: AppColors.textTertiary, fontSize: AppTypography.caption); static const timer = TextStyle(fontFamily: AppTypography.fontFamily, color: AppColors.textPrimary, fontSize: AppTypography.bodyS, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]); }
String formatCompact(int value) { if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(value % 1000000 == 0 ? 0 : 1)}M'; if (value >= 1000) return '${(value / 1000).toStringAsFixed(value % 1000 == 0 ? 0 : 1)}K'; return value.toString(); }
