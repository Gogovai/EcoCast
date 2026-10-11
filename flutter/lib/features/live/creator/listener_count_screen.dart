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
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final hostState = ref.watch(liveHostProvider);
    final stats = telemetry.stats;
    final totalListeners = stats?.listeners ?? 0;
    final requests = hostState.requests;
    final audience = hostState.audience;

    final listeners = audience.where(
      (member) => !member.onStage && member.role != 'host',
    );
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
                        Tooltip(
                          message: _filterDescription,
                          child: Material(
                            color: Colors.transparent,
                            child: Ink(
                              decoration: CR.secondaryDec(),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  CR.radiusButton,
                                ),
                                onTap: _showFilterOptions,
                                child: Semantics(
                                  button: true,
                                  label: _filterDescription,
                                  child: Container(
                                    height: 44,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.filter_list,
                                          size: 16,
                                          color:
                                              _listenerFilter ==
                                                  _ListenerFilter.all
                                              ? CR.cardForeground
                                              : CR.primaryText,
                                        ),
                                        const SizedBox(width: 4),
                                        const Text(
                                          'Filter',
                                          style: CR.bodyBold,
                                        ),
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
              child: GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CallInRequestsScreen(room: widget.room),
                    ),
                  );
                },
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: CR.sp4),
                  decoration: CR.secondaryDec(),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${requests.length} call-in request${requests.length == 1 ? '' : 's'} waiting',
                        style: CR.bodyBold,
                      ),
                      const Icon(
                        Icons.arrow_right,
                        size: 20,
                        color: CR.primaryText,
                      ),
                    ],
                  ),
                ),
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
  });

  final String name;
  final String avatar;
  final String meta;
  final VoidCallback? onInvite;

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
                        Expanded(
                          child: Text(
                            name,
                            style: CR.bodyBold,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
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
          SizedBox(
            height: 44,
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onInvite,
              icon: const Icon(Icons.mic_none_rounded, size: 18),
              label: const Text('Invite to stage'),
              style: OutlinedButton.styleFrom(
                foregroundColor: CR.primaryText,
                side: const BorderSide(color: CR.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(CR.radiusButton),
                ),
                textStyle: const TextStyle(
                  fontFamily: CR.font,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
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
    return Semantics(
      button: true,
      label: 'Go back',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: CR.circleDec(bg: CR.secondary, borderColor: CR.border),
          child: Icon(icon, size: 20, color: CR.cardForeground),
        ),
      ),
    );
  }
}
