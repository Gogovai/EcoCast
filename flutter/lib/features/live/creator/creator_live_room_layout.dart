import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/avatar.dart';
import '../../../repositories/authentication_repository.dart';
import '../comments/comment_overlay.dart';
import '../comments/comment_input_widget.dart';
import '../comments/comment_models.dart';
import '../bible/bible.dart';
import '../live_data.dart';
import '../live_host_provider.dart';
import '../live_reaction_provider.dart';
import '../live_room_telemetry_provider.dart';
import '../live_voice_service.dart';
import '../widgets/gift_room_event_layer.dart';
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
  });

  final LiveRoom room;
  final VoidCallback onExitRequest;

  @override
  ConsumerState<CreatorLiveRoomLayout> createState() => _CreatorLiveRoomLayoutState();
}

class _CreatorLiveRoomLayoutState extends ConsumerState<CreatorLiveRoomLayout> {
  Timer? _elapsedTimer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        final startedAt = ref.read(liveRoomTelemetryProvider).stats?.startedAt;
        if (startedAt != null) {
          setState(() => _elapsed = DateTime.now().difference(startedAt));
        }
      }
    });
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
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
    final stageSpeakers = host?.stage ?? [];
    final requests = hostState.requests;
    final room = widget.room;

    return Scaffold(
      backgroundColor: CR.background,
      body: Stack(
        children: [
          // Backdrop
          _RoomBackdrop(coverUrl: room.coverUrl),
          // Content
          SafeArea(
            child: Column(
              children: [
                // Header
                _HostHeader(
                  room: room,
                  hostName: room.host.name,
                  hostAvatar: room.host.avatar,
                  requestsCount: requests.length,
                  hearts: hearts,
                  onInboxTap: () => _navigate(context, const CallInRequestsScreen()),
                  onShareTap: () => _shareRoom(context),
                  onSettingsTap: () => _openSettings(context),
                ),
                // Live status row
                _LiveStatusRow(
                  listeners: listeners,
                  elapsed: _formatDuration(_elapsed),
                  onListenersTap: () => _navigate(context, ListenerCountScreen(room: room)),
                  onTopFansTap: () => _openTopFans(context),
                ),
                // Scrollable content
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(CR.sp4, CR.sp4, CR.sp4, CR.sp8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Stage grid
                        _StageGridCard(
                          hostName: room.host.name.split(' ').first,
                          hostAvatar: room.host.avatar,
                          speakers: stageSpeakers,
                          onInviteTap: () => _navigate(context, const CallInRequestsScreen()),
                          onCallInTap: () => _navigate(context, const CallInRequestsScreen()),
                        ),
                        const SizedBox(height: CR.sp5),
                        // Bible verse card
                        _BibleVerseCard(
                          passage: scripture,
                          onPrevious: () => _prevVerse(),
                          onNext: () => _nextVerse(),
                          onOpenShield: () => _navigate(context, BibleVerseShieldScreen(roomId: room.id)),
                        ),
                        const SizedBox(height: CR.sp5),
                        // Live chat
                        _ChatSection(roomId: room.id, isHost: true),
                      ],
                    ),
                  ),
                ),
                // Footer dock
                _FooterDock(
                  isMicEnabled: isMicEnabled,
                  onCommentTap: () => _scrollToChat(context),
                  onMicTap: () => _toggleMic(),
                  onBibleTap: () => _navigate(context, BibleVerseShieldScreen(roomId: room.id)),
                  onRecordTap: () => _toggleRecord(),
                  onEndTap: () => _endRoom(context),
                ),
              ],
            ),
          ),
          // Scripture overlay
          if (scripture != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 16,
              right: 16,
              child: _ScriptureOverlay(passage: scripture),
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
    ref.read(liveVoiceProvider.notifier).setMicrophoneEnabled(!voice.micEnabled);
  }

  void _toggleRecord() {
    final host = ref.read(liveHostProvider).host;
    if (host != null) {
      ref.read(liveHostProvider.notifier).setRecording(!host.isRecording);
    }
  }

  void _prevVerse() {
    final current = ref.read(scriptureBroadcastProvider);
    if (current == null) return;
    final repo = ref.read(bibleRepositoryProvider);
    repo.previousVerse(
      version: current.version,
      book: current.book,
      chapter: current.chapter,
      verse: current.verseStart,
    ).then((v) {
      if (v != null) {
        final passage = ScripturePassage(
          version: current.version,
          book: current.book,
          chapter: current.chapter,
          verseStart: v.verse,
          verseEnd: v.verse,
          verses: [v],
        );
        ref.read(scriptureBroadcastProvider.notifier).broadcast(passage);
      }
    });
  }

  void _nextVerse() {
    final current = ref.read(scriptureBroadcastProvider);
    if (current == null) return;
    final repo = ref.read(bibleRepositoryProvider);
    repo.nextVerse(
      version: current.version,
      book: current.book,
      chapter: current.chapter,
      verse: current.verseStart,
    ).then((v) {
      if (v != null) {
        final passage = ScripturePassage(
          version: current.version,
          book: current.book,
          chapter: current.chapter,
          verseStart: v.verse,
          verseEnd: v.verse,
          verses: [v],
        );
        ref.read(scriptureBroadcastProvider.notifier).broadcast(passage);
      }
    });
  }

  void _endRoom(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CR.card,
        title: const Text('End live room?', style: CR.h2),
        content: const Text('This will end the session for everyone.', style: CR.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: CR.bodyBold)),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(liveHostProvider.notifier).endLive();
              widget.onExitRequest();
            },
            child: const Text('End', style: TextStyle(color: CR.primaryText, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _openSettings(BuildContext context) {
    _navigate(context, LiveRoomSettingsScreen(room: widget.room));
  }

  void _openTopFans(BuildContext context) {
    // TODO: Open top fans sheet
  }

  void _shareRoom(BuildContext context) {
    // TODO: Open share sheet
  }

  void _scrollToChat(BuildContext context) {
    // TODO: Scroll to chat section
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
      padding: const EdgeInsets.fromLTRB(CR.sp4, CR.sp4, CR.sp4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Host pill
          Container(
            height: 84,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: CR.card,
              borderRadius: BorderRadius.circular(CR.radiusPill),
              border: Border.all(color: CR.border),
              boxShadow: const [
                BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4)),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: CR.primary, width: 2),
                  ),
                  child: ClipOval(
                    child: Avatar(photoId: hostAvatar, size: 56),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 119,
                  child: Text(
                    room.title,
                    style: const TextStyle(
                      fontFamily: CR.font,
                      fontSize: 20,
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
          const Spacer(),
          // Right column
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Icon row
              Row(
                children: [
                  _CircleIconButton(icon: Icons.settings, onTap: onSettingsTap),
                  const SizedBox(width: CR.sp2),
                  _CircleIconButton(
                    icon: Icons.inbox,
                    badge: requestsCount,
                    onTap: onInboxTap,
                  ),
                  const SizedBox(width: CR.sp2),
                  _CircleIconButton(icon: Icons.share, onTap: onShareTap),
                ],
              ),
              const SizedBox(height: CR.sp2),
              // Stat pills
              Row(
                children: [
                  _StatPill(icon: Icons.favorite, color: CR.primary, value: formatCount(hearts)),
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
      padding: const EdgeInsets.fromLTRB(CR.sp4, CR.sp5, CR.sp4, 0),
      child: Row(
        children: [
          // Top Fans pill
          _PillButton(
            onPressed: onTopFansTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('♛', style: TextStyle(fontSize: 14, color: CR.primaryText)),
                const SizedBox(width: 4),
                const Text('Top Fans', style: CR.bodyBold),
              ],
            ),
          ),
          const SizedBox(width: CR.sp2),
          // Listener count pill
          _PillButton(
            onPressed: onListenersTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.people, size: 16, color: CR.primaryText),
                const SizedBox(width: 4),
                Text(formatCount(listeners), style: CR.bodyBold),
              ],
            ),
          ),
          const Spacer(),
          // Timer
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(color: CR.primary, shape: BoxShape.circle),
              ),
              const SizedBox(width: CR.sp2),
              Text(elapsed, style: const TextStyle(
                fontFamily: CR.font,
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: CR.cardForeground,
              )),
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
    required this.onInviteTap,
    required this.onCallInTap,
  });

  final String hostName;
  final String hostAvatar;
  final List<LiveSpeaker> speakers;
  final VoidCallback onInviteTap;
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
      cells.add(_StageSeat(
        avatar: s.avatar,
        name: s.name.split(' ').first,
        isHost: false,
        hasMic: true,
      ));
    }

    // Empty seats
    final emptyCount = 10 - cells.length;
    for (var i = 0; i < emptyCount; i++) {
      final isInvite = cells.length < 3;
      cells.add(_StageSeat(
        isEmpty: true,
        isInvite: isInvite,
        name: isInvite ? 'Invite' : 'Call in',
        onTap: isInvite ? onInviteTap : onCallInTap,
      ));
    }

    return Container(
      padding: const EdgeInsets.all(CR.sp4),
      decoration: CR.cardShadowDec(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('LIVE STAGE', style: TextStyle(
            fontFamily: CR.font,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: CR.primaryText,
            letterSpacing: 0.1,
          )),
          const SizedBox(height: CR.sp3),
          Text(
            '${speakers.length + 1} voices in conversation',
            style: const TextStyle(
              fontFamily: CR.font,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: CR.cardForeground,
            ),
          ),
          const SizedBox(height: CR.sp4),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              crossAxisSpacing: CR.sp2,
              mainAxisSpacing: CR.sp5,
              childAspectRatio: 0.65,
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
    this.isInvite = false,
    this.onTap,
  });

  final String? avatar;
  final String name;
  final bool isHost;
  final bool hasMic;
  final bool isEmpty;
  final bool isInvite;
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
            width: 56,
            height: 56,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (isEmpty)
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: isInvite ? CR.primary : CR.card,
                      shape: BoxShape.circle,
                      border: isInvite ? null : Border.all(color: CR.border),
                      boxShadow: isInvite
                          ? const [BoxShadow(color: Color(0x33ED1C24), blurRadius: 8)]
                          : null,
                    ),
                    child: Icon(
                      Icons.person_add,
                      size: 24,
                      color: isInvite ? CR.primaryForeground : CR.cardForeground,
                    ),
                  )
                else
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: CR.primary, width: 2),
                    ),
                    child: ClipOval(
                      child: Avatar(photoId: avatar ?? '', size: 56),
                    ),
                  ),
                // HOST tag
                if (isHost)
                  Positioned(
                    top: -8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: CR.primary,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text('HOST', style: CR.labelPrimary),
                    ),
                  ),
                // Mic badge
                if (hasMic && !isEmpty)
                  Positioned(
                    bottom: -4,
                    right: -4,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: CR.tertiary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.mic, size: 12, color: CR.tertiaryForeground),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: CR.sp2),
          Text(
            name,
            style: const TextStyle(
              fontFamily: CR.font,
              fontSize: 14,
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
    required this.onOpenShield,
  });

  final ScripturePassage? passage;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onOpenShield;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onOpenShield,
      child: Container(
        padding: const EdgeInsets.all(CR.sp4),
        decoration: CR.cardShadowDec(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('BIBLE VERSE', style: TextStyle(
                  fontFamily: CR.font,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: CR.primaryText,
                  letterSpacing: 0.1,
                )),
                const Icon(Icons.menu_book, size: 20, color: CR.primaryText),
              ],
            ),
            const SizedBox(height: CR.sp3),
            if (passage != null) ...[
              Text(
                '"${passage!.fullText}"',
                style: const TextStyle(
                  fontFamily: CR.font,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: CR.cardForeground,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: CR.sp2),
              Text(passage!.reference, style: CR.caption),
            ] else
              Text('No verse displayed', style: CR.caption),
            const SizedBox(height: CR.sp4),
            Container(
              padding: const EdgeInsets.only(top: CR.sp3),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: CR.border))),
              child: Row(
                children: [
                  Expanded(
                    child: _NavButton(label: 'Previous', icon: Icons.arrow_left, onTap: onPrevious),
                  ),
                  const SizedBox(width: CR.sp2),
                  Expanded(
                    child: _NavButton(label: 'Next', icon: Icons.arrow_right, onTap: onNext, iconAfter: true),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Chat Section ───────────────────────────────────────────

class _ChatSection extends ConsumerWidget {
  const _ChatSection({required this.roomId, required this.isHost});

  final int roomId;
  final bool isHost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Live chat', style: CR.h2),
            TextButton(
              onPressed: () {
                // TODO: Open moderation panel
              },
              child: const Text('Moderate', style: TextStyle(
                fontFamily: CR.font,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: CR.primaryText,
              )),
            ),
          ],
        ),
        LiveCommentOverlay(
          roomId: roomId,
          currentUserId: user?.id ?? '',
          isHost: isHost,
          isModerator: isHost,
          maxVisible: 50,
          commentLifetime: Duration.zero,
          bottomOffset: 8,
        ),
        const SizedBox(height: CR.sp3),
        CommentInputWidget(
          roomId: roomId,
          currentUserId: user?.id ?? '',
          currentUserName: user?.displayName ?? '',
          currentUserAvatar: user?.avatarUrl ?? '',
          currentUserRole: isHost ? CommentAuthorRole.host : CommentAuthorRole.viewer,
          roomJoined: true,
          showVoiceControl: false,
        ),
      ],
    );
  }
}

// ─── Footer Dock ────────────────────────────────────────────

class _FooterDock extends StatelessWidget {
  const _FooterDock({
    required this.isMicEnabled,
    required this.onCommentTap,
    required this.onMicTap,
    required this.onBibleTap,
    required this.onRecordTap,
    required this.onEndTap,
  });

  final bool isMicEnabled;
  final VoidCallback onCommentTap;
  final VoidCallback onMicTap;
  final VoidCallback onBibleTap;
  final VoidCallback onRecordTap;
  final VoidCallback onEndTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(CR.sp3, CR.sp3, CR.sp3, CR.sp3 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: CR.background,
        border: Border(top: BorderSide(color: CR.border)),
      ),
      child: Row(
        children: [
          Expanded(child: _DockButton(icon: Icons.message, label: 'Comment', onTap: onCommentTap)),
          Expanded(child: _DockButton(
            icon: Icons.mic,
            label: 'Mic',
            isActive: isMicEnabled,
            onTap: onMicTap,
          )),
          Expanded(child: _DockButton(icon: Icons.menu_book, label: 'Bible', onTap: onBibleTap)),
          Expanded(child: _DockButton(icon: Icons.circle, label: 'Record', iconColor: CR.primary, onTap: onRecordTap)),
          Expanded(child: _DockButton(
            icon: Icons.power_settings_new,
            label: 'End',
            isDestructive: true,
            onTap: onEndTap,
          )),
        ],
      ),
    );
  }
}

// ─── Scripture Overlay ──────────────────────────────────────

class _ScriptureOverlay extends StatelessWidget {
  const _ScriptureOverlay({required this.passage});

  final ScripturePassage passage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CR.sp3),
      decoration: BoxDecoration(
        color: CR.card,
        borderRadius: BorderRadius.circular(CR.radiusCard),
        border: Border.all(color: CR.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${passage.reference} · ${passage.version}',
                style: const TextStyle(
                  fontFamily: CR.font,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: CR.primaryText,
                  letterSpacing: 0.1,
                ),
              ),
              GestureDetector(
                onTap: () => refInkClear(context),
                child: const Icon(Icons.close, size: 18, color: CR.primaryText),
              ),
            ],
          ),
          const SizedBox(height: CR.sp2),
          Text(
            '"${passage.fullText}"',
            style: const TextStyle(
              fontFamily: CR.font,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: CR.cardForeground,
              height: 1.4,
            ),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void refInkClear(BuildContext context) {
    // Handled by parent via ProviderScope
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(scriptureBroadcastProvider.notifier).clear();
  }
}

// ─── Shared small widgets ───────────────────────────────────

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, this.badge = 0, required this.onTap});

  final IconData icon;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: CR.circleDec(bg: CR.card, borderColor: CR.border),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: 20, color: CR.cardForeground),
            if (badge > 0)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(color: CR.primary, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Text('$badge', style: CR.labelPrimary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.color, required this.value});

  final IconData icon;
  final Color color;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: CR.card,
        borderRadius: BorderRadius.circular(CR.radiusPill),
        border: Border.all(color: CR.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(value, style: CR.bodyBold),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({required this.child, required this.onPressed});

  final Widget child;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: CR.card,
          borderRadius: BorderRadius.circular(CR.radiusPill),
          border: Border.all(color: CR.border),
        ),
        child: child,
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.label, required this.icon, required this.onTap, this.iconAfter = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool iconAfter;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        decoration: CR.secondaryDec(),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!iconAfter) ...[
              Icon(icon, size: 16, color: CR.cardForeground),
              const SizedBox(width: 4),
            ],
            Text(label, style: CR.bodyBold),
            if (iconAfter) ...[
              const SizedBox(width: 4),
              Icon(icon, size: 16, color: CR.cardForeground),
            ],
          ],
        ),
      ),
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
  final VoidCallback onTap;
  final bool isActive;
  final bool isDestructive;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final bg = isDestructive || isActive ? CR.primary : CR.card;
    final fg = isDestructive || isActive ? CR.primaryForeground : CR.cardForeground;
    final ic = iconColor ?? (isActive ? CR.primaryForeground : CR.primaryText);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 56,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(CR.radiusButton),
          border: (isDestructive || isActive) ? null : Border.all(color: CR.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: ic),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(
              fontFamily: CR.font,
              fontSize: 10,
              fontWeight: isDestructive ? FontWeight.w700 : FontWeight.w600,
              color: fg,
            )),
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
