import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/avatar.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import '../live_room_telemetry_provider.dart';
import 'call_in_requests_screen.dart';
import 'design_tokens.dart';

/// Listener Count screen matching UXMagic "Listener Count" frame.
class ListenerCountScreen extends ConsumerStatefulWidget {
  const ListenerCountScreen({super.key, required this.room});

  final LiveRoom room;

  @override
  ConsumerState<ListenerCountScreen> createState() =>
      _ListenerCountScreenState();
}

enum _ListenerFilter { all, verified, creators }

class _ListenerCountScreenState extends ConsumerState<ListenerCountScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  _ListenerFilter _listenerFilter = _ListenerFilter.all;

  @override
  void initState() {
    super.initState();
    // The roster is loaded once when the host room opens; re-read it on entry
    // so listeners who joined since then appear without a manual refresh.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(liveHostProvider.notifier).refreshAudience();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final hostState = ref.watch(liveHostProvider);
    // Realtime presence drives the count; mirror each change into the roster
    // so the participant cards stay synchronized with it.
    ref.listen(liveRoomTelemetryProvider.select((s) => s.stats?.listeners), (
      previous,
      next,
    ) {
      if (next != null && next != previous) {
        ref.read(liveHostProvider.notifier).refreshAudience();
      }
    });
    final stats = telemetry.stats;
    final totalListeners = stats?.listeners ?? 0;
    final requests = hostState.requests;
    final audience = hostState.audience;

    // Prefer the authoritative connected-listener ids from the live telemetry
    // path, which excludes the host and separates listeners from stage
    // speakers. Fall back to the host audience snapshot only when that live
    // path has not yet produced ids.
    final liveListenerIds = stats?.currentListenerIds ?? const [];
    final liveSpeakerIds = stats?.speakers.map((s) => s.id).toSet() ?? const {};

    final audienceById = <String, AudienceMember>{};
    for (final m in audience) {
      audienceById[m.id] = m;
    }

    final listeners = <AudienceMember>[];
    if (liveListenerIds.isNotEmpty) {
      for (final id in liveListenerIds) {
        final existing = audienceById[id];
        listeners.add(existing != null
            ? existing.copyWith(onStage: liveSpeakerIds.contains(id))
            : AudienceMember(
                id: id,
                name: existing?.name ?? 'Listener',
                avatar: existing?.avatar ?? '',
                onStage: liveSpeakerIds.contains(id),
              ));
      }
    } else {
      listeners.addAll(audience.where((member) => !member.onStage && member.role != 'host'));
    }

    final filteredListeners = listeners
        .where(_matchesFilter)
        .where(
          (member) =>
              _query.isEmpty ||
              member.name.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();

    return Scaffold(
      backgroundColor: CR.background,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(
                CR.sp5,
                CR.sp5,
                CR.sp5,
                CR.sp4,
              ),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: CR.border)),
              ),
              child: Row(
                children: [
                  _CircleBtn(
                    icon: Icons.arrow_back,
                    onTap: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: CR.sp3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'LIVE AUDIENCE',
                          style: TextStyle(
                            fontFamily: CR.font,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CR.primaryText,
                            letterSpacing: 0.05,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text('Listeners', style: CR.h1),
                      ],
                    ),
                  ),
                  // Live pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: CR.primary,
                      borderRadius: BorderRadius.circular(CR.radiusPill),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 8, color: CR.background),
                        SizedBox(width: 6),
                        Text(
                          'Live',
                          style: TextStyle(
                            fontFamily: CR.font,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CR.primaryForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // ── Main ────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  CR.sp5,
                  CR.sp5,
                  CR.sp5,
                  CR.sp8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Summary card
                    Container(
                      padding: const EdgeInsets.all(CR.sp4),
                      decoration: CR.cardShadowDec(),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.room.title.toUpperCase(),
                                  style: const TextStyle(
                                    fontFamily: CR.font,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: CR.primaryText,
                                    letterSpacing: 0.05,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_formatCount(totalListeners)} listening now',
                                  style: const TextStyle(
                                    fontFamily: CR.font,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: CR.cardForeground,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Invite thoughtful voices to join the conversation.',
                                  style: CR.caption,
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 44,
                            height: 44,
                            decoration: CR.circleDec(
                              bg: CR.card,
                              borderColor: CR.border,
                            ),
                            child: const Icon(
                              Icons.headphones,
                              size: 20,
                              color: CR.cardForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: CR.sp5),
                    // Search
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: CR.sp4),
                      decoration: BoxDecoration(
                        color: CR.card,
                        borderRadius: BorderRadius.circular(CR.radiusButton),
                        border: Border.all(color: CR.inputBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search,
                            size: 18,
                            color: CR.mutedForeground,
                          ),
                          const SizedBox(width: CR.sp3),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: CR.body,
                              textInputAction: TextInputAction.search,
                              onChanged: (v) => setState(() => _query = v),
                              decoration: const InputDecoration(
                                hintText: 'Search listeners',
                                hintStyle: TextStyle(
                                  fontFamily: CR.font,
                                  fontSize: 14,
                                  color: CR.mutedForeground,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                          if (_query.isNotEmpty)
                            CRPressable(
                              onTap: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              semanticLabel: 'Clear search',
                              tooltip: 'Clear search',
                              color: Colors.transparent,
                              borderColor: null,
                              minWidth: 32,
                              minHeight: 32,
                              borderRadius: 16,
                              child: const Icon(
                                Icons.close,
                                size: 16,
                                color: CR.mutedForeground,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: CR.sp4),
                    // In the room header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('In the room', style: CR.h2Fg),
                              const Text(
                                'Recently active listeners',
                                style: CR.caption,
                              ),
                            ],
                          ),
                        ),
                        CRButton(
                          label: 'Filter',
                          icon: Icons.filter_list,
                          variant:
                              _listenerFilter == _ListenerFilter.all
                              ? CRButtonVariant.secondary
                              : CRButtonVariant.primary,
                          tooltip: _filterDescription,
                          semanticLabel: _filterDescription,
                          onPressed: _showFilterOptions,
                        ),
                      ],
                    ),
                    const SizedBox(height: CR.sp4),
                    // Listener cards
                    if (filteredListeners.isEmpty)
                      _EmptyListeners()
                    else
                      ...filteredListeners.asMap().entries.map((e) {
                        final i = e.key;
                        final member = e.value;
                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: i < filteredListeners.length - 1
                                ? CR.sp3
                                : 0,
                          ),
                          child: _ListenerCard(
                            name: member.name,
                            avatar: member.avatar,
                            meta: _metaFor(member),
                            badge: _badgeFor(member),
                            busy: hostState.busy,
                            onInvite: hostState.busy
                                ? null
                                : () => _invite(ref, member),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
            // ── Bottom bar ──────────────────────────────
            Container(
              padding: EdgeInsets.fromLTRB(
                CR.sp5,
                CR.sp4,
                CR.sp5,
                CR.sp4 + MediaQuery.of(context).padding.bottom,
              ),
              decoration: const BoxDecoration(
                color: CR.background,
                border: Border(top: BorderSide(color: CR.border)),
              ),
              child: CRButton(
                label:
                    '${requests.length} call-in request${requests.length == 1 ? '' : 's'} waiting',
                icon: Icons.arrow_forward,
                variant: CRButtonVariant.secondary,
                expand: true,
                semanticLabel:
                    'Open ${requests.length} call-in request${requests.length == 1 ? '' : 's'}',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CallInRequestsScreen(room: widget.room),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _invite(WidgetRef ref, AudienceMember member) async {
    await ref.read(liveHostProvider.notifier).inviteSpeaker(member.id);
    if (!mounted) return;
    final error = ref.read(liveHostProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? 'Invitation sent to stage'
              : 'Could not invite ${member.name}: $error',
        ),
        backgroundColor: error == null ? CR.primary : null,
      ),
    );
  }

  bool _matchesFilter(AudienceMember member) {
    return switch (_listenerFilter) {
      _ListenerFilter.all => true,
      _ListenerFilter.verified => member.isVerified,
      _ListenerFilter.creators => member.isCreator,
    };
  }

  String get _filterDescription => switch (_listenerFilter) {
    _ListenerFilter.all => 'Filter listeners. Showing all listeners.',
    _ListenerFilter.verified => 'Filter listeners. Showing verified listeners.',
    _ListenerFilter.creators => 'Filter listeners. Showing creators.',
  };

  Future<void> _showFilterOptions() async {
    final filter = await showModalBottomSheet<_ListenerFilter>(
      context: context,
      backgroundColor: CR.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(CR.radiusCard),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                CR.sp4,
                CR.sp5,
                CR.sp4,
                CR.sp2,
              ),
              child: Text('Filter listeners', style: CR.h2),
            ),
            RadioGroup<_ListenerFilter>(
              groupValue: _listenerFilter,
              onChanged: (selected) {
                if (selected != null) Navigator.pop(sheetContext, selected);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _filterOption(
                    value: _ListenerFilter.all,
                    title: 'All listeners',
                    subtitle: 'Show everyone listening in the room',
                  ),
                  _filterOption(
                    value: _ListenerFilter.verified,
                    title: 'Verified listeners',
                    subtitle: 'Show listeners with verified profiles',
                  ),
                  _filterOption(
                    value: _ListenerFilter.creators,
                    title: 'Creators',
                    subtitle: 'Show creator-program members',
                  ),
                ],
              ),
            ),
            const SizedBox(height: CR.sp2),
          ],
        ),
      ),
    );
    if (filter != null && mounted) {
      setState(() => _listenerFilter = filter);
    }
  }

  Widget _filterOption({
    required _ListenerFilter value,
    required String title,
    required String subtitle,
  }) {
    return RadioListTile<_ListenerFilter>(
      value: value,
      activeColor: CR.primary,
      title: Text(title, style: CR.body),
      subtitle: Text(subtitle, style: CR.caption),
    );
  }

  String _metaFor(AudienceMember member) {
    final joinedAt = member.joinedAt;
    if (joinedAt == null) return 'Listening now';
    final minutes = DateTime.now().difference(joinedAt).inMinutes;
    return minutes < 1 ? 'Listening now' : 'Listening for $minutes min';
  }

  /// Surfaces the same "Top fan"-style chip the frame uses, driven by the
  /// member's real flags so the badge never lies about who is in the room.
  String? _badgeFor(AudienceMember member) {
    if (member.isCreator) return 'Creator';
    if (member.isVerified) return 'Verified';
    return null;
  }

  String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }
}

// ─── Listener Card ──────────────────────────────────────────

class _ListenerCard extends StatelessWidget {
  const _ListenerCard({
    required this.name,
    required this.avatar,
    required this.meta,
    required this.onInvite,
    this.badge,
    this.busy = false,
  });

  final String name;
  final String avatar;
  final String meta;
  final VoidCallback? onInvite;
  final String? badge;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CR.sp4),
      decoration: CR.cardDec(),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: CR.border, width: 2),
                ),
                child: ClipOval(child: Avatar(photoId: avatar, size: 48)),
              ),
              const SizedBox(width: CR.sp3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: CR.bodyBold,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: CR.sp2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: CR.secondary,
                              borderRadius: BorderRadius.circular(CR.radiusPill),
                              border: Border.all(color: CR.border),
                            ),
                            child: Text(badge!, style: CR.captionBold),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(meta, style: CR.caption),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: CR.sp4),
          CRButton(
            label: 'Invite to stage',
            icon: Icons.mic_none_rounded,
            variant: CRButtonVariant.dangerOutline,
            expand: true,
            busy: busy,
            onPressed: onInvite,
            semanticLabel: 'Invite $name to the stage',
          ),
        ],
      ),
    );
  }
}

// ─── Empty State ────────────────────────────────────────────

class _EmptyListeners extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CR.sp8),
      decoration: CR.cardDec(),
      child: Column(
        children: [
          Icon(Icons.people_outline, size: 48, color: CR.foreground),
          const SizedBox(height: CR.sp4),
          const Text('No listeners found', style: CR.h2),
          const SizedBox(height: CR.sp2),
          Text(
            'Listeners will appear here as they\njoin your live room.',
            style: CR.caption,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─── Circle Button ──────────────────────────────────────────

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CRCircleButton(
      icon: icon,
      onPressed: onTap,
      semanticLabel: 'Back to live room',
      tooltip: 'Back to live room',
    );
  }
}
