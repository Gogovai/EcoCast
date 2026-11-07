import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/avatar.dart';
import '../live_data.dart';
import '../live_host_data.dart';
import '../live_host_provider.dart';
import '../share_provider.dart';

/// Opens the invite sheet for a live room.
///
/// [audience] defaults to the host panel's roster; the caller may pass an
/// explicit list (the room grid) so the sheet works before the panel loads.
Future<void> showLiveInviteSheet(
  BuildContext context, {
  required LiveRoom room,
  List<AudienceMember>? audience,
  String? prefillEmail,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (context) => LiveInviteSheet(
      room: room,
      audience: audience,
      prefillEmail: prefillEmail,
    ),
  );
}

/// Invite people to the room and onto the stage.
///
/// Three routes, all real: invite someone already in the room straight onto
/// the stage, invite someone already on the stage as a co-host, or hand out
/// the room link (copy / email) so they can join from their own device.
class LiveInviteSheet extends ConsumerStatefulWidget {
  const LiveInviteSheet({
    super.key,
    required this.room,
    this.audience,
    this.prefillEmail,
  });

  final LiveRoom room;
  final List<AudienceMember>? audience;
  final String? prefillEmail;

  @override
  ConsumerState<LiveInviteSheet> createState() => _LiveInviteSheetState();
}

class _LiveInviteSheetState extends ConsumerState<LiveInviteSheet> {
  late final TextEditingController _email;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.prefillEmail ?? '');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(shareProvider.notifier).loadData(widget.room.id);
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  /// Invites an existing member onto the stage.
  Future<void> _inviteMember(AudienceMember member, {String? role}) async {
    if (ref.read(liveHostProvider).busy) return;
    final notifier = ref.read(liveHostProvider.notifier);
    // A listener must consent before becoming an active speaker. A direct
    // co-host role change bypasses the pending-invite acceptance flow and
    // can unexpectedly grant microphone privileges.
    await notifier.inviteSpeaker(member.id);
    if (!mounted) return;
    final error = ref.read(liveHostProvider).error;
    if (error != null) {
      _toast('Could not invite ${member.name}: $error');
      return;
    }
    _toast(
      role != null
          ? '${member.name} invited. Promote to co-host after they accept.'
          : '${member.name} invited to the stage',
    );
  }

  /// Opens the host's own mail client with the room link pre-filled. Delivery
  /// is the host's mail provider's job — nothing is reported as "sent" here.
  Future<void> _emailInvite(String link) async {
    final address = _email.text.trim();
    if (address.isEmpty) {
      _toast('Enter an email address first');
      return;
    }
    final uri = Uri(
      scheme: 'mailto',
      path: address,
      query: _encodeQuery({
        'subject': 'Join me live: ${widget.room.title}',
        'body': 'I am live right now on EcoCast and you can join the room here:\n\n'
            '$link\n\n'
            'Once you are in, raise your hand if you would like to speak.',
      }),
    );
    if (!await launchUrl(uri)) {
      if (!mounted) return;
      _toast('Could not open your mail app — copy the link instead');
      return;
    }
    if (!mounted) return;
    _toast('Invitation opened in your mail app');
  }

  String _encodeQuery(Map<String, String> params) => params.entries
      .map(
        (e) =>
            '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
      )
      .join('&');

  @override
  Widget build(BuildContext context) {
    final hostState = ref.watch(liveHostProvider);
    final share = ref.watch(shareProvider);
    final stageIds = hostState.host?.stage.map((s) => s.id).toSet() ?? {};
    final roster = widget.audience ?? hostState.audience;
    final invitable =
        roster.where((m) => !stageIds.contains(m.id)).toList(growable: false);
    final link = share.shareLink;
    final inviteCode = share.inviteCode;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.xxl),
      ),
      child: Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.hairline)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.78,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(top: AppSpacing.s),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(AppRadius.micro),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      AppSpacing.m,
                      AppSpacing.xl,
                      AppSpacing.s,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Invite people',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.section,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: AppColors.onImage,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Add them to the stage, or send them the room link '
                          'so they can listen in.',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            color: AppColors.onImageSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        0,
                        AppSpacing.xl,
                        AppSpacing.xl,
                      ),
                      children: [
                        // ── Room link ──────────────────────────────
                        _InviteBlock(
                          icon: Icons.link_rounded,
                          title: 'Room link',
                          subtitle: link.isEmpty
                              ? (_loaded ? 'Preparing link…' : 'Loading…')
                              : link,
                          actionLabel: share.copiedLink ? 'Copied' : 'Copy',
                          onAction: link.isEmpty
                              ? null
                              : () => ref.read(shareProvider.notifier).copyLink(),
                        ),
                        if (inviteCode.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.s),
                          _InviteBlock(
                            icon: Icons.key_rounded,
                            title: 'Invite code',
                            subtitle: inviteCode,
                            actionLabel: 'Copy',
                            onAction: () async {
                              await Clipboard.setData(
                                ClipboardData(text: inviteCode),
                              );
                              if (!context.mounted) return;
                              _toast('Invite code copied');
                            },
                          ),
                        ],

                        const SizedBox(height: AppSpacing.l),

                        // ── Invite by email ────────────────────────
                        const _SectionLabel('INVITE BY EMAIL'),
                        const SizedBox(height: AppSpacing.s),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.body,
                                  color: AppColors.onImage,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: 'name@example.com',
                                  hintStyle: const TextStyle(
                                    fontFamily: AppTypography.fontFamily,
                                    fontSize: AppTypography.body,
                                    color: AppColors.onImageTertiary,
                                  ),
                                  filled: true,
                                  fillColor: Colors.white.withValues(alpha: 0.06),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.m,
                                    ),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.s),
                            FilledButton(
                              onPressed: link.isEmpty
                                  ? null
                                  : () => _emailInvite(link),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.eco,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(84, 44),
                              ),
                              child: const Text('Invite'),
                            ),
                          ],
                        ),

                        const SizedBox(height: AppSpacing.l),

                        // ── In this room ───────────────────────────
                        Row(
                          children: [
                            const _SectionLabel('IN THIS ROOM'),
                            const Spacer(),
                            if (invitable.isNotEmpty)
                              Text(
                                '${invitable.length}',
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.caption,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.onImageTertiary,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.s),
                        if (invitable.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: AppSpacing.m,
                            ),
                            child: Text(
                              'Everyone who has joined is already on stage.',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.meta,
                                color: AppColors.onImageTertiary,
                              ),
                            ),
                          )
                        else
                          for (final member in invitable)
                            _MemberRow(
                              member: member,
                              busy: hostState.busy,
                              onInvite: () => _inviteMember(member),
                              onMakeCoHost: () =>
                                  _inviteMember(member, role: 'co_host'),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.busy,
    required this.onInvite,
    required this.onMakeCoHost,
  });

  final AudienceMember member;
  final bool busy;
  final VoidCallback onInvite;
  final VoidCallback onMakeCoHost;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Avatar(photoId: member.avatar, size: 36),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  member.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImage,
                  ),
                ),
                Text(
                  member.following ? 'Follows you' : 'Listener',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    color: AppColors.onImageTertiary,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: busy ? null : onMakeCoHost,
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpacing.s,
                vertical: AppSpacing.xs,
              ),
              child: Text(
                'Co-host',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onImageSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          GestureDetector(
            onTap: busy ? null : onInvite,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.m,
                vertical: AppSpacing.xsPlus,
              ),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(AppRadius.circle),
              ),
              child: const Text(
                'Invite',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InviteBlock extends StatelessWidget {
  const _InviteBlock({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.ecoLight),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImageSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    color: AppColors.onImage,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          GestureDetector(
            onTap: onAction,
            behavior: HitTestBehavior.opaque,
            child: Text(
              actionLabel,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                fontWeight: FontWeight.w800,
                color: onAction == null
                    ? AppColors.onImageTertiary
                    : AppColors.sky,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.micro,
        fontWeight: FontWeight.w800,
        letterSpacing: AppTypography.trackingWidest,
        color: AppColors.onImageTertiary,
      ),
    );
  }
}
