import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/avatar.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import 'design_tokens.dart';

/// Call-In Requests screen matching UXMagic "Call-In Requests" frame.
class CallInRequestsScreen extends ConsumerStatefulWidget {
  const CallInRequestsScreen({super.key, this.room});

  final LiveRoom? room;

  @override
  ConsumerState<CallInRequestsScreen> createState() =>
      _CallInRequestsScreenState();
}

class _CallInRequestsScreenState extends ConsumerState<CallInRequestsScreen> {
  bool _newestFirst = true;
  bool _verifiedOnly = false;

  @override
  Widget build(BuildContext context) {
    final hostState = ref.watch(liveHostProvider);
    final allRequests = [...hostState.requests];
    final requests = [...allRequests]
      ..sort(
        (a, b) => _newestFirst
            ? b.timestamp.compareTo(a.timestamp)
            : a.timestamp.compareTo(b.timestamp),
      );
    if (_verifiedOnly) requests.removeWhere((request) => !request.isVerified);
    final host = hostState.host;
    final stageCount = host?.stage.length ?? 0;
    final maxStage = host?.maxSpeakers ?? 8;
    final roomTitle = host?.title ?? widget.room?.title ?? 'Live room';

    return Scaffold(
      backgroundColor: CR.background,
      body: SafeArea(
        child: Center(
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                // ── Header ──────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(CR.sp4),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: CR.border)),
                  ),
                  child: Column(
                    children: [
                      // Row 1: Back · Title · Inbox
                      Row(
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
                                Text(
                                  roomTitle.toUpperCase(),
                                  style: CR.eyebrow,
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Call-in requests',
                                  style: CR.h1White,
                                ),
                              ],
                            ),
                          ),
                          _CircleBtn(
                            icon: Icons.inbox,
                            badge: allRequests.length,
                            onTap: () => _showInbox(
                              allRequests..sort(
                                (a, b) => b.timestamp.compareTo(a.timestamp),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: CR.sp4),
                      // Row 2: Status card
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: CR.sp4,
                          vertical: CR.sp3,
                        ),
                        decoration: CR.cardDec(),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                color: CR.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.people,
                                size: 20,
                                color: CR.primaryForeground,
                              ),
                            ),
                            const SizedBox(width: CR.sp3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${allRequests.length} listener${allRequests.length == 1 ? '' : 's'} are waiting',
                                    style: CR.bodyBold,
                                  ),
                                  const Text(
                                    'Approve them to invite them on stage',
                                    style: CR.caption,
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: CR.secondary,
                                borderRadius: BorderRadius.circular(
                                  CR.radiusPill,
                                ),
                                border: Border.all(color: CR.border),
                              ),
                              child: Text(
                                '$stageCount / $maxStage on stage',
                                style: CR.captionBold,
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
                      CR.sp4,
                      CR.sp5,
                      CR.sp4,
                      CR.sp8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Sort header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _newestFirst ? 'Newest first' : 'Oldest first',
                              style: CR.h2Fg,
                            ),
                            _FilterButton(onTap: _showSortOptions),
                          ],
                        ),
                        const SizedBox(height: CR.sp4),
                        // Request cards
                        if (requests.isEmpty)
                          _EmptyState(
                            message: _verifiedOnly
                                ? 'No verified listeners are waiting right now.'
                                : 'When listeners ask to join the stage, they’ll appear here.',
                          )
                        else
                          ...requests.asMap().entries.map((e) {
                            final i = e.key;
                            final req = e.value;
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: i < requests.length - 1 ? CR.sp3 : 0,
                              ),
                              child: _RequestCard(
                                request: req,
                                isActive: i == 0,
                                onApprove: hostState.busy
                                    ? null
                                    : () => _approve(req),
                                onReject: hostState.busy
                                    ? null
                                    : () => _reject(req),
                              ),
                            );
                          }),
                        const SizedBox(height: CR.sp5),
                        // Info banner
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: CR.sp4,
                            vertical: CR.sp3,
                          ),
                          decoration: CR.cardDec(),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.info_outline,
                                size: 18,
                                color: CR.primaryText,
                              ),
                              const SizedBox(width: CR.sp2),
                              Expanded(
                                child: Text(
                                  'Approved listeners enter the next open call-in slot.',
                                  style: CR.caption,
                                ),
                              ),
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
        ),
      ),
    );
  }

  Future<void> _approve(SpeakerRequest req) async {
    await ref.read(liveHostProvider.notifier).approveSpeakerRequest(req.id);
    _showActionResult('Could not approve ${req.name}');
  }

  Future<void> _reject(SpeakerRequest req) async {
    await ref.read(liveHostProvider.notifier).rejectSpeakerRequest(req.id);
    _showActionResult('Could not reject ${req.name}');
  }

  void _showActionResult(String failureMessage) {
    if (!mounted) return;
    final error = ref.read(liveHostProvider).error;
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$failureMessage: $error')));
    }
  }

  String _requestAge(DateTime timestamp) {
    final difference = DateTime.now().difference(timestamp);
    if (difference.inMinutes < 1) return 'just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }

  Future<void> _showSortOptions() async {
    var newestFirst = _newestFirst;
    var verifiedOnly = _verifiedOnly;
    final selectedFilters =
        await showModalBottomSheet<({bool newestFirst, bool verifiedOnly})>(
          context: context,
          backgroundColor: CR.card,
          builder: (context) => StatefulBuilder(
            builder: (context, setSheetState) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(CR.sp4),
                    child: Text('Filter requests', style: CR.h2),
                  ),
                  ListTile(
                    title: const Text('Newest first', style: CR.body),
                    trailing: newestFirst
                        ? const Icon(Icons.check, color: CR.primaryText)
                        : null,
                    onTap: () => setSheetState(() => newestFirst = true),
                  ),
                  ListTile(
                    title: const Text('Oldest first', style: CR.body),
                    trailing: !newestFirst
                        ? const Icon(Icons.check, color: CR.primaryText)
                        : null,
                    onTap: () => setSheetState(() => newestFirst = false),
                  ),
                  CheckboxListTile(
                    value: verifiedOnly,
                    activeColor: CR.primary,
                    title: const Text(
                      'Verified listeners only',
                      style: CR.body,
                    ),
                    onChanged: (value) =>
                        setSheetState(() => verifiedOnly = value ?? false),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(CR.sp4),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(context, (
                          newestFirst: newestFirst,
                          verifiedOnly: verifiedOnly,
                        )),
                        child: const Text('Apply'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    if (mounted && selectedFilters != null) {
      setState(() {
        _newestFirst = selectedFilters.newestFirst;
        _verifiedOnly = selectedFilters.verifiedOnly;
      });
    }
  }

  Future<void> _showInbox(List<SpeakerRequest> requests) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: CR.card,
        title: const Text('Request inbox', style: CR.h2),
        content: requests.isEmpty
            ? const Text(
                'There are no listeners waiting right now.',
                style: CR.body,
              )
            : SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final request in requests)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: CR.secondary,
                          child: Text(
                            request.name.isEmpty
                                ? '?'
                                : request.name.substring(0, 1).toUpperCase(),
                            style: CR.bodyBold,
                          ),
                        ),
                        title: Text(request.name, style: CR.bodyBold),
                        subtitle: Text(
                          _requestAge(request.timestamp),
                          style: CR.caption,
                        ),
                      ),
                  ],
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

// ─── Request Card ───────────────────────────────────────────

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.isActive,
    required this.onApprove,
    required this.onReject,
  });

  final SpeakerRequest request;
  final bool isActive;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final borderColor = isActive ? CR.primary : CR.border;
    final meta = _timeAgo(request.timestamp);

    return Container(
      padding: const EdgeInsets.all(CR.sp4),
      decoration: isActive
          ? CR.cardShadowDec(borderColor: borderColor)
          : CR.cardDec(borderColor: borderColor),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar
          SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isActive ? CR.primary : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClipOval(
                    child: Avatar(photoId: request.avatar, size: 56),
                  ),
                ),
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
                    child: const Icon(
                      Icons.mic,
                      size: 12,
                      color: CR.tertiaryForeground,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: CR.sp3),
          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        request.name,
                        style: CR.bodyBold,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(meta, style: CR.caption),
                  ],
                ),
                const SizedBox(height: CR.sp1),
                const Text(
                  'Listener · requested to join the conversation.',
                  style: CR.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: CR.sp3),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: onApprove,
                        child: Container(
                          height: 44,
                          decoration: CR.primaryDec(),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.check,
                                size: 16,
                                color: CR.primaryForeground,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Approve',
                                style: TextStyle(
                                  fontFamily: CR.font,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: CR.primaryForeground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: CR.sp2),
                    GestureDetector(
                      onTap: onReject,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: CR.secondaryDec(),
                        child: const Icon(
                          Icons.close,
                          size: 18,
                          color: CR.cardForeground,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

// ─── Empty State ────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    this.message = 'When listeners ask to join the stage, they’ll appear here.',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CR.sp8),
      decoration: CR.cardDec(),
      child: Column(
        children: [
          Icon(Icons.people_outline, size: 48, color: CR.foreground),
          const SizedBox(height: CR.sp4),
          const Text('No pending requests', style: CR.h2),
          const SizedBox(height: CR.sp2),
          Text(message, style: CR.caption, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

// ─── Shared widgets ─────────────────────────────────────────

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({
    required this.icon,
    this.badge = 0,
    required this.onTap,
  }) : tooltip = null;

  final IconData icon;
  final int badge;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Semantics(
      button: true,
      label: tooltip ?? (badge > 0 ? 'Open request inbox' : 'Go back'),
      child: GestureDetector(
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
                    decoration: const BoxDecoration(
                      color: CR.primary,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text('$badge', style: CR.labelPrimary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: CR.secondaryDec(),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.filter_list, size: 16, color: CR.cardForeground),
            SizedBox(width: 4),
            Text('Filter', style: CR.bodyBold),
          ],
        ),
      ),
    );
  }
}
