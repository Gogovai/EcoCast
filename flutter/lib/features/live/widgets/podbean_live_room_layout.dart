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
import '../live_stage_provider.dart';
import '../live_voice_service.dart';
import 'creator_live_control_panel.dart';
import 'floating_reactions_layer.dart';
import 'gift_sheet.dart';
import 'share_sheet.dart';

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
    if (stats == null) return const Scaffold(backgroundColor: _Live.bg, body: Center(child: CircularProgressIndicator(strokeWidth: 2, color: _Live.red)));
    final voiceSpeaking = voice.speaking;
    final speakers = [for (final s in stats.speakers) s.speaking || voiceSpeaking.contains(s.id) ? s.copyWith(speaking: true) : s];
    void toggleStats() => setState(() { _showStats = !_showStats; });
    return Scaffold(backgroundColor: _Live.bg, resizeToAvoidBottomInset: true, body: SafeArea(bottom: false, child: Stack(children: [
      Positioned.fill(child: _RoomBackdrop(room: widget.room)),
      Positioned.fill(child: Container(color: Colors.black54)),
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
  void _showInviteNotification(String hostName) { final snackBar = SnackBar(duration: const Duration(seconds: 15), behavior: SnackBarBehavior.floating, content: Row(children: [const Icon(Icons.record_voice_over, color: _Live.red, size: 18), const SizedBox(width: 10), Expanded(child: Text('$hostName invited you to join the stage')),]), action: SnackBarAction(label: 'Accept', textColor: _Live.red, onPressed: () { _acceptInvite(); ScaffoldMessenger.of(context).hideCurrentSnackBar(); }),); ScaffoldMessenger.of(context).showSnackBar(snackBar); Timer(const Duration(seconds: 15), () { if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar(); }); }
  Future<void> _requestStage() async { try { await ref.read(liveHostRepositoryProvider).requestToSpeak(widget.room.id); _toast('Request sent. Waiting for the host.'); } catch (_) { _toast('Could not send your request.'); } }
  Future<void> _acceptInvite() async {
    final stage = ref.read(liveStageStatusProvider(widget.room.id)).value;
    if (stage?.status == StageStatus.speaker) { _toast('You are on stage.'); return; }
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    try { ref.read(liveVoiceProvider.notifier).connect(widget.room.id, canPublish: true, user: user); _toast('Joined the stage.'); } catch (_) { _toast('Could not connect audio.'); }
  }
  Future<void> _cancelStage() async { try { await ref.read(liveHostRepositoryProvider).cancelRequestToSpeak(widget.room.id); _toast('Stage request cancelled.'); } catch (_) { _toast('Could not cancel the request.'); } }
  void _toast(String text) { if (mounted) ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating)); }
}

// ── Mobile Room ────────────────────────────────────────────────────────────
class _MobileRoom extends StatelessWidget {
  const _MobileRoom({required this.room, required this.stats, required this.hostState, required this.speakers, required this.isHost, required this.voice, required this.stage, required this.userId, required this.userName, required this.userAvatar, required this.replyTo, required this.showGreeting, required this.onReply, required this.onCancelReply, required this.onExit, required this.onToggleChat, required this.onRequestStage, required this.onCancelStage, required this.onToggleMic, required this.showStats, required this.onToggleStats});
  final LiveRoom room; final LiveRoomStats stats; final LiveHostState? hostState; final List<LiveSpeaker> speakers; final bool isHost; final LiveVoiceState voice; final LiveStageStatus? stage; final String userId; final String userName; final String userAvatar; final LiveComment? replyTo; final bool showGreeting; final ValueChanged<LiveComment> onReply; final VoidCallback onCancelReply; final VoidCallback onExit; final VoidCallback onToggleChat; final VoidCallback onRequestStage; final VoidCallback onCancelStage; final VoidCallback onToggleMic; final bool showStats; final VoidCallback onToggleStats;
  @override Widget build(BuildContext context) {
    final composerRole = isHost ? CommentAuthorRole.host : (stage?.status == StageStatus.speaker ? CommentAuthorRole.speaker : CommentAuthorRole.viewer);
    return Column(children: [
      _Header(room: room, stats: stats, isHost: isHost, onExit: onExit),
      const SizedBox(height: 10),
      _StatsRow(stats: stats, reactions: 0),
      const SizedBox(height: 14),
      _LiveStageHeader(stats: stats),
      const SizedBox(height: 10),
      _SpeakerGrid(speakers: speakers, slots: 10),
      const SizedBox(height: 14),
      _BibleVerseCard(roomId: room.id, isHost: isHost),
      const SizedBox(height: 10),
      if (showGreeting && (hostState?.greetingMessage.isNotEmpty ?? false)) _WelcomeBanner(message: hostState?.greetingMessage ?? '', userName: userName),
      Expanded(child: _ChatSection(room: room, userId: userId, isHost: isHost, replyTo: replyTo, onReply: onReply)),
      _BottomBar(room: room, voice: voice, stage: stage, isHost: isHost, canGift: hostState?.giftsEnabled ?? true, onToggleMic: onToggleMic, onRequestStage: onRequestStage, onLeaveStage: onCancelStage, userName: userName, userAvatar: userAvatar, composerRole: composerRole, replyTo: replyTo, onCancelReply: onCancelReply),
    ]);
  }
}

// ── Desktop Room ───────────────────────────────────────────────────────────
class _DesktopRoom extends StatelessWidget {
  const _DesktopRoom({required this.room, required this.stats, required this.hostState, required this.speakers, required this.isHost, required this.voice, required this.stage, required this.userId, required this.userName, required this.userAvatar, required this.replyTo, required this.chatVisible, required this.showGreeting, required this.onReply, required this.onCancelReply, required this.onExit, required this.onToggleChat, required this.onRequestStage, required this.onCancelStage, required this.onToggleMic, required this.showStats, required this.onToggleStats});
  final LiveRoom room; final LiveRoomStats stats; final LiveHostState? hostState; final List<LiveSpeaker> speakers; final bool isHost; final LiveVoiceState voice; final LiveStageStatus? stage; final String userId; final String userName; final String userAvatar; final LiveComment? replyTo; final bool chatVisible; final bool showGreeting; final ValueChanged<LiveComment> onReply; final VoidCallback onCancelReply; final VoidCallback onExit; final VoidCallback onToggleChat; final VoidCallback onRequestStage; final VoidCallback onCancelStage; final VoidCallback onToggleMic; final bool showStats; final VoidCallback onToggleStats;
  @override Widget build(BuildContext context) {
    final composerRole = isHost ? CommentAuthorRole.host : (stage?.status == StageStatus.speaker ? CommentAuthorRole.speaker : CommentAuthorRole.viewer);
    return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1180), child: Padding(padding: const EdgeInsets.all(18), child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: _GlassPanel(child: Column(children: [
        _Header(room: room, stats: stats, isHost: isHost, onExit: onExit),
        const SizedBox(height: 8),
        _StatsRow(stats: stats, reactions: 0),
        const SizedBox(height: 14),
        _LiveStageHeader(stats: stats),
        const SizedBox(height: 10),
        _SpeakerGrid(speakers: speakers, slots: 10),
        const SizedBox(height: 14),
        _BibleVerseCard(roomId: room.id, isHost: isHost),
        const SizedBox(height: 10),
        if (showGreeting && (hostState?.greetingMessage.isNotEmpty ?? false)) _WelcomeBanner(message: hostState?.greetingMessage ?? '', userName: userName),
        if (chatVisible) Expanded(child: _ChatSection(room: room, userId: userId, isHost: isHost, replyTo: replyTo, onReply: onReply)) else const Spacer(),
        _BottomBar(room: room, voice: voice, stage: stage, isHost: isHost, canGift: hostState?.giftsEnabled ?? true, onToggleMic: onToggleMic, onRequestStage: onRequestStage, onLeaveStage: onCancelStage, userName: userName, userAvatar: userAvatar, composerRole: composerRole, replyTo: replyTo, onCancelReply: onCancelReply),
      ]))),
      const SizedBox(width: 12),
      SizedBox(width: 320, child: _GlassPanel(child: _DesktopSidePanel(speakers: speakers, stats: stats, hostState: hostState))),
    ]))));
  }
}

class _DesktopSidePanel extends StatelessWidget {
  const _DesktopSidePanel({required this.speakers, required this.stats, required this.hostState});
  final List<LiveSpeaker> speakers; final LiveRoomStats stats; final LiveHostState? hostState;
  @override Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Padding(padding: EdgeInsets.fromLTRB(14, 14, 14, 8), child: Text('Co-hosts / Speakers', style: _T.section)),
    _SpeakerGrid(speakers: speakers, slots: 10, compact: true),
    const Divider(height: 22, color: _Live.border),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(children: [const Expanded(child: Text('Call In', style: _T.section)), Text(hostState?.stageRequestsEnabled == true ? 'ON' : 'OFF', style: _T.muted)])),
    const SizedBox(height: 8),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('Listeners can request a microphone and wait for host approval.', style: _T.muted)),
    const Spacer(),
    Padding(padding: const EdgeInsets.all(14), child: Row(children: [const Icon(Icons.wifi, size: 15, color: _Live.red), const SizedBox(width: 6), const Text('Connected', style: _T.muted), const Spacer(), Text('${stats.listeners} listeners', style: _T.muted)])),
  ]);
}

// ── Header: back arrow · centered room card · leave ───────────────────────
class _Header extends StatelessWidget {
  const _Header({required this.room, required this.stats, required this.isHost, required this.onExit});
  final LiveRoom room; final LiveRoomStats stats; final bool isHost; final VoidCallback onExit;
  @override Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: Row(children: [
      _CircleButton(icon: Icons.arrow_back, onTap: onExit),
      const SizedBox(width: 10),
      Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: _Live.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: _Live.border)),
          child: Row(children: [
            _Avatar(id: room.host.avatar, size: 44),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(room.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _T.headerTitle),
              const SizedBox(height: 2),
              Text('${room.host.name} · live conversation', maxLines: 1, overflow: TextOverflow.ellipsis, style: _T.headerSubtitle),
              const SizedBox(height: 3),
              Row(children: [
                Container(width: 7, height: 7, decoration: const BoxDecoration(color: _Live.red, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                const Text('Live', style: _T.liveLabel),
                const SizedBox(width: 8),
                Text('${formatCompact(stats.listeners)} listening', style: _T.headerSubtitle),
              ]),
            ])),
          ]),
        ),
      ),
      const SizedBox(width: 10),
      _CircleButton(icon: Icons.logout_rounded, onTap: onExit),
    ]),
  );
}

// ── Stats row: hearts · gifts · About ──────────────────────────────────────
class _StatsRow extends ConsumerWidget {
  const _StatsRow({required this.stats, required this.reactions});
  final LiveRoomStats stats; final int reactions;
  @override Widget build(BuildContext context, WidgetRef ref) {
    final totalReactions = ref.watch(liveReactionProvider).total;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        _StatPill(icon: Icons.favorite, color: _Live.red, text: formatCompact(totalReactions > 0 ? totalReactions : 4000)),
        const SizedBox(width: 8),
        _StatPill(icon: Icons.card_giftcard, color: _Live.red, text: '${formatCompact(326)} gifts'),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(color: _Live.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: _Live.border)),
          child: const Text('About', style: _T.aboutLabel),
        ),
      ]),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.color, required this.text});
  final IconData icon; final Color color; final String text;
  @override Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(color: _Live.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: _Live.border)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15, color: color), const SizedBox(width: 5), Text(text, style: _T.statText)]),
  );
}

// ── LIVE STAGE section header ──────────────────────────────────────────────
class _LiveStageHeader extends StatelessWidget {
  const _LiveStageHeader({required this.stats});
  final LiveRoomStats stats;
  int get _liveCount => stats.speakers.length;
  @override Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        const Text('LIVE STAGE', style: _T.liveStageLabel),
        const SizedBox(height: 4),
        Text('${stats.speakers.isNotEmpty ? '10' : '0'} voices in conversation', style: _T.liveStageHeading),
      ])),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: _Live.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: _Live.border)),
        child: Text('$_liveCount / 10 live', style: _T.liveCountPill),
      ),
    ]),
  );
}

// ── Speaker grid: 5 columns × 2 rows = 10 seats ───────────────────────────
class _SpeakerGrid extends StatelessWidget {
  const _SpeakerGrid({required this.speakers, required this.slots, this.compact = false});
  final List<LiveSpeaker> speakers; final int slots; final bool compact;
  @override Widget build(BuildContext context) {
    final items = <LiveSpeaker?>[...speakers.take(slots)];
    while (items.length < slots) items.add(null);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: GridView.builder(
        shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 5, mainAxisSpacing: compact ? 8 : 12, crossAxisSpacing: compact ? 4 : 8, childAspectRatio: compact ? 0.72 : 0.78),
        itemBuilder: (context, i) => _SpeakerSeat(speaker: items[i], index: i + 1, compact: compact),
      ),
    );
  }
}

class _SpeakerSeat extends StatelessWidget {
  const _SpeakerSeat({required this.speaker, required this.index, required this.compact});
  final LiveSpeaker? speaker; final int index; final bool compact;
  @override Widget build(BuildContext context) {
    final size = compact ? 46.0 : 54.0;
    if (speaker == null) {
      return Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: size, height: size,
          decoration: BoxDecoration(color: _Live.surfaceMuted, shape: BoxShape.circle, border: Border.all(color: _Live.border, width: 1.5)),
          child: Icon(Icons.person_add_alt_1_outlined, size: compact ? 20 : 24, color: _Live.textTertiary),
        ),
        const SizedBox(height: 4),
        Text('Call in', style: _T.seatLabel, textAlign: TextAlign.center),
        Text('Seat $index', style: _T.seatLabel, textAlign: TextAlign.center),
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Container(
          width: size + 4, height: size + 4,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _Live.red, width: 2)),
          child: Padding(padding: const EdgeInsets.all(2), child: _Avatar(id: speaker!.avatar, size: size)),
        ),
        if (speaker!.isHost) Positioned(top: -6, left: 0, child: Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2), decoration: BoxDecoration(color: _Live.red, borderRadius: BorderRadius.circular(4)), child: const Text('HOST', style: _T.hostBadge))),
        Positioned(right: -2, bottom: -2, child: _MicBadge(active: speaker!.speaking)),
      ]),
      const SizedBox(height: 4),
      Text(speaker!.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: _T.seatName),
      Text(speaker!.isHost ? 'Host' : 'Speaker', textAlign: TextAlign.center, style: speaker!.isHost ? _T.seatRoleRed : _T.seatRole),
    ]);
  }
}

// ── Bible Verse card ───────────────────────────────────────────────────────
class _BibleVerseCard extends ConsumerWidget {
  const _BibleVerseCard({required this.roomId, required this.isHost});
  final int roomId; final bool isHost;
  @override Widget build(BuildContext context, WidgetRef ref) {
    final passage = ref.watch(scriptureBroadcastProvider);
    if (passage == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: _Live.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: _Live.red.withValues(alpha: 0.35))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Text('BIBLE VERSE', style: _T.bibleLabel),
            const Spacer(),
            const Icon(Icons.menu_book_rounded, size: 20, color: _Live.red),
          ]),
          const SizedBox(height: 10),
          Text(passage.fullText.isEmpty ? passage.verses.map((v) => v.text).join(' ') : passage.fullText, style: _T.bibleText),
          const SizedBox(height: 8),
          Text(passage.reference, style: _T.bibleRef),
        ]),
      ),
    );
  }
}

// ── Welcome banner ─────────────────────────────────────────────────────────
class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({required this.message, required this.userName});
  final String message; final String userName;
  @override Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _Live.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: _Live.red.withValues(alpha: 0.5))),
      child: Row(children: [
        Container(
          width: 36, height: 36,
          decoration: const BoxDecoration(color: _Live.red, shape: BoxShape.circle),
          child: const Icon(Icons.favorite, size: 18, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(child: RichText(text: TextSpan(style: _T.welcomeText, children: [
          TextSpan(text: 'Welcome, @$userName! ', style: _T.welcomeBold),
          TextSpan(text: message),
        ]))),
      ]),
    ),
  );
}

// ── Chat section ───────────────────────────────────────────────────────────
class _ChatSection extends StatelessWidget {
  const _ChatSection({required this.room, required this.userId, required this.isHost, required this.replyTo, required this.onReply});
  final LiveRoom room; final String userId; final bool isHost; final LiveComment? replyTo; final ValueChanged<LiveComment> onReply;
  @override Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(children: [
        const Expanded(child: Text('Live chat', style: _T.chatHeading)),
        GestureDetector(onTap: () {}, child: const Text('See all', style: _T.seeAll)),
      ]),
    ),
    const Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Text('Fast-moving conversation · tap Reply to join in', style: _T.chatSubtitle),
    ),
    Expanded(child: LiveCommentOverlay(roomId: room.id, currentUserId: userId, isHost: isHost, isModerator: isHost, maxVisible: 50, bottomOffset: 3, onReplyToComment: onReply, replyToComment: replyTo)),
  ]);
}

// ── Bottom bar: input + call-in + share + gift ────────────────────────────
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.room, required this.voice, required this.stage, required this.isHost, required this.canGift, required this.onToggleMic, required this.onRequestStage, required this.onLeaveStage, required this.userName, required this.userAvatar, required this.composerRole, required this.replyTo, required this.onCancelReply});
  final LiveRoom room; final LiveVoiceState voice; final LiveStageStatus? stage; final bool isHost; final bool canGift; final VoidCallback onToggleMic; final VoidCallback onRequestStage; final VoidCallback onLeaveStage; final String userName; final String userAvatar; final CommentAuthorRole composerRole; final LiveComment? replyTo; final VoidCallback onCancelReply;
  @override Widget build(BuildContext context) {
    final isOnStage = stage?.status == StageStatus.speaker;
    final isPending = stage?.status == StageStatus.pending;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
      decoration: const BoxDecoration(color: _Live.bg, border: Border(top: BorderSide(color: _Live.border, width: 0.5))),
      child: Row(children: [
        Expanded(child: CommentInputWidget(roomId: room.id, currentUserId: '', currentUserName: userName, currentUserAvatar: userAvatar, currentUserRole: composerRole, replyToComment: replyTo, onCancelReply: onCancelReply, roomJoined: true, showVoiceControl: false)),
        const SizedBox(width: 8),
        if (!isHost) ...[
          _CircleActionButton(
            icon: isOnStage ? (voice.micEnabled ? Icons.mic : Icons.mic_off) : Icons.phone,
            onTap: isOnStage ? onToggleMic : (isPending ? onLeaveStage : onRequestStage),
            active: isOnStage && voice.micEnabled,
          ),
          const SizedBox(width: 8),
          _CircleActionButton(icon: Icons.share, onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title)),
          const SizedBox(width: 8),
          _CircleActionButton(icon: Icons.card_giftcard, onTap: canGift ? () => showGiftSheet(context, roomId: room.id, recipientName: room.host.name) : () {}),
        ] else ...[
          _CircleActionButton(icon: Icons.tune, onTap: () => showCreatorLiveControlPanel(context, room: room)),
          const SizedBox(width: 8),
          _CircleActionButton(icon: Icons.share, onTap: () => showShareSheet(context, roomId: room.id, roomTitle: room.title)),
          const SizedBox(width: 8),
          _CircleActionButton(icon: Icons.close, onTap: onLeaveStage),
        ],
      ]),
    );
  }
}

class _CircleActionButton extends StatelessWidget {
  const _CircleActionButton({required this.icon, required this.onTap, this.active = false});
  final IconData icon; final VoidCallback onTap; final bool active;
  @override Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 42, height: 42,
      decoration: BoxDecoration(color: _Live.surface, shape: BoxShape.circle, border: Border.all(color: _Live.border)),
      child: Icon(icon, size: 20, color: active ? _Live.red : _Live.textPrimary),
    ),
  );
}

// ── Shared small widgets ───────────────────────────────────────────────────
class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap});
  final IconData icon; final VoidCallback onTap;
  @override Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 40, height: 40,
      decoration: BoxDecoration(color: _Live.surface, shape: BoxShape.circle, border: Border.all(color: _Live.border)),
      child: Icon(icon, size: 20, color: _Live.textPrimary),
    ),
  );
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child}); final Widget child;
  @override Widget build(BuildContext context) => Container(decoration: BoxDecoration(color: _Live.surface, border: Border.all(color: _Live.border), borderRadius: BorderRadius.circular(12)), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: child));
}

class _RoomBackdrop extends StatelessWidget {
  const _RoomBackdrop({required this.room}); final LiveRoom room;
  @override Widget build(BuildContext context) {
    final url = room.coverUrl;
    if (url != null && url.isNotEmpty) {
      return Stack(fit: StackFit.expand, children: [
        AppNetworkImage(url: url),
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black87, Colors.black], stops: [0.0, 1.0]))),
      ]);
    }
    return const DecoratedBox(decoration: BoxDecoration(color: _Live.bg));
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.id, required this.size}); final String id; final double size;
  @override Widget build(BuildContext context) => ClipOval(child: Avatar(photoId: id, size: size));
}

class _MicBadge extends StatelessWidget {
  const _MicBadge({required this.active}); final bool active;
  @override Widget build(BuildContext context) => Container(
    width: 18, height: 18,
    decoration: BoxDecoration(color: _Live.red, shape: BoxShape.circle, border: Border.all(color: _Live.bg, width: 1.5)),
    child: Icon(active ? Icons.mic : Icons.mic_off, size: 10, color: Colors.white),
  );
}

// ── Scripture overlay (host + listener) ───────────────────────────────────
class _ScriptureOverlayWatch extends ConsumerStatefulWidget {
  const _ScriptureOverlayWatch({required this.roomId, required this.isHost});
  final int roomId; final bool isHost;
  @override ConsumerState<_ScriptureOverlayWatch> createState() => _ScriptureOverlayWatchState();
}
class _ScriptureOverlayWatchState extends ConsumerState<_ScriptureOverlayWatch> {
  bool _navLoading = false;
  @override void initState() { super.initState(); WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) ref.read(scriptureBroadcastProvider.notifier).subscribe(widget.roomId); }); }
  Future<void> _goToPreviousVerse() async { final passage = ref.read(scriptureBroadcastProvider); if (passage == null || _navLoading) return; setState(() => _navLoading = true); final repo = ref.read(bibleRepositoryProvider); final prev = await repo.previousVerse(version: passage.version, book: passage.book, chapter: passage.chapter, verse: passage.verseStart); if (!mounted) return; if (prev != null) { final newPassage = ScripturePassage(version: prev.version, book: prev.book, chapter: prev.chapter, verseStart: prev.verse, verseEnd: prev.verse, verses: [prev]); ref.read(scriptureBroadcastProvider.notifier).broadcast(newPassage); } setState(() => _navLoading = false); }
  Future<void> _goToNextVerse() async { final passage = ref.read(scriptureBroadcastProvider); if (passage == null || _navLoading) return; setState(() => _navLoading = true); final repo = ref.read(bibleRepositoryProvider); final next = await repo.nextVerse(version: passage.version, book: passage.book, chapter: passage.chapter, verse: passage.verseStart); if (!mounted) return; if (next != null) { final newPassage = ScripturePassage(version: next.version, book: next.book, chapter: next.chapter, verseStart: next.verse, verseEnd: next.verse, verses: [next]); ref.read(scriptureBroadcastProvider.notifier).broadcast(newPassage); } setState(() => _navLoading = false); }
  @override Widget build(BuildContext context) { final passage = ref.watch(scriptureBroadcastProvider); if (passage == null) return const SizedBox.shrink(); final notifier = ref.read(scriptureBroadcastProvider.notifier); return ScriptureOverlay(passage: passage, isHost: widget.isHost, onDismiss: widget.isHost ? notifier.clear : notifier.dismissLocal, onPreviousVerse: _goToPreviousVerse, onNextVerse: _goToNextVerse, navLoading: _navLoading); }
}

class _AudioUnlockBanner extends ConsumerWidget {
  const _AudioUnlockBanner();
  @override Widget build(BuildContext context, WidgetRef ref) => Material(color: Colors.transparent, child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: _Live.surface, border: Border.all(color: _Live.red.withValues(alpha: 0.4)), borderRadius: BorderRadius.circular(10)), child: Row(children: [const Icon(Icons.volume_up_rounded, size: 18, color: _Live.red), const SizedBox(width: 9), const Expanded(child: Text('Your browser blocked autoplay. Tap to enable the live audio.', style: _T.label)), TextButton(key: const ValueKey('audio-unlock-button'), onPressed: () => ref.read(liveVoiceProvider.notifier).unlockAudio(), child: const Text('Enable audio', style: TextStyle(color: _Live.red, fontWeight: FontWeight.w700)))])));
}

// ── Typography ─────────────────────────────────────────────────────────────
class _T {
  static const _f = AppTypography.fontFamily;
  static const headerTitle = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 18, fontWeight: FontWeight.w700);
  static const headerSubtitle = TextStyle(fontFamily: _f, color: _Live.textSecondary, fontSize: 13, fontWeight: FontWeight.w400);
  static const liveLabel = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 13, fontWeight: FontWeight.w600);
  static const statText = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 13, fontWeight: FontWeight.w600);
  static const aboutLabel = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 13, fontWeight: FontWeight.w600);
  static const liveStageLabel = TextStyle(fontFamily: _f, color: _Live.red, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.8);
  static const liveStageHeading = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 20, fontWeight: FontWeight.w700);
  static const liveCountPill = TextStyle(fontFamily: _f, color: _Live.textSecondary, fontSize: 12, fontWeight: FontWeight.w600);
  static const seatLabel = TextStyle(fontFamily: _f, color: _Live.textTertiary, fontSize: 10, fontWeight: FontWeight.w400);
  static const seatName = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 11, fontWeight: FontWeight.w600);
  static const seatRole = TextStyle(fontFamily: _f, color: _Live.textSecondary, fontSize: 10, fontWeight: FontWeight.w400);
  static const seatRoleRed = TextStyle(fontFamily: _f, color: _Live.red, fontSize: 10, fontWeight: FontWeight.w700);
  static const hostBadge = TextStyle(fontFamily: _f, color: Colors.white, fontSize: 7, fontWeight: FontWeight.w800, letterSpacing: 0.4);
  static const bibleLabel = TextStyle(fontFamily: _f, color: _Live.red, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.6);
  static const bibleText = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 17, fontWeight: FontWeight.w500, height: 1.4);
  static const bibleRef = TextStyle(fontFamily: _f, color: _Live.textSecondary, fontSize: 14, fontWeight: FontWeight.w400);
  static const welcomeText = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 14, fontWeight: FontWeight.w400, height: 1.4);
  static const welcomeBold = TextStyle(fontFamily: _f, color: _Live.red, fontSize: 14, fontWeight: FontWeight.w700);
  static const chatHeading = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 20, fontWeight: FontWeight.w700);
  static const seeAll = TextStyle(fontFamily: _f, color: _Live.red, fontSize: 14, fontWeight: FontWeight.w600);
  static const chatSubtitle = TextStyle(fontFamily: _f, color: _Live.textSecondary, fontSize: 13, fontWeight: FontWeight.w400);
  static const label = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 13, fontWeight: FontWeight.w400);
  static const section = TextStyle(fontFamily: _f, color: _Live.textPrimary, fontSize: 15, fontWeight: FontWeight.w700);
  static const muted = TextStyle(fontFamily: _f, color: _Live.textTertiary, fontSize: 12, fontWeight: FontWeight.w400);
}

String formatCompact(int value) { if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(value % 1000000 == 0 ? 0 : 1)}M'; if (value >= 1000) return '${(value / 1000).toStringAsFixed(value % 1000 == 0 ? 0 : 1)}K'; return value.toString(); }
