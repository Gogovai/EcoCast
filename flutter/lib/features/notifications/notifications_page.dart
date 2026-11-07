import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/animations/app_animations.dart';
import '../../core/constants/app_constants.dart';
import '../../core/icons/icon_sizes.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/avatar.dart';
import '../../screens/main_shell.dart';
import 'notifications_data.dart';
import 'notifications_provider.dart';

/// Notification Center (Sprint 11).
///
/// Rendered inside the shared [DetailScaffold] (back arrow + title). The page
/// body owns everything else: an Apple-style search field, channel filter
/// chips (All / Unread / Social / Podcasts / Live / Wallet / Creator /
/// Security / System), a day-grouped feed with infinite pagination,
/// pull-to-refresh, swipe actions (archive / delete), long-press selection
/// mode with bulk actions, and full loading / empty / error / offline states.
///
/// Every piece of data comes from [notificationsProvider], which talks to the
/// Supabase `notifications` table through the owner-scoped Sprint 11 RPCs and
/// stays live via Realtime (insert / update / delete).
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >=
        _scroll.position.maxScrollExtent - 320) {
      ref.read(notificationsProvider.notifier).loadMore();
    }
  }

  void _open(BuildContext context, AppNotification notification) {
    final notifier = ref.read(notificationsProvider.notifier);
    if (ref.read(notificationsProvider).isSelectMode) {
      notifier.toggleSelect(notification.id);
      return;
    }
    if (!notification.read) notifier.markRead(notification.id);

    final meta = notification.metadata;
    switch (notification.type.channel) {
      case NotifChannel.podcasts:
        final podcastId = meta['podcast_id'] as String?;
        if (podcastId != null && podcastId.isNotEmpty) {
          context.push(AppRoutes.podcast.replaceFirst(':id', podcastId));
        } else {
          context.go(AppRoutes.home);
        }
      case NotifChannel.live:
        ref.read(mainShellTabProvider.notifier).switchTo(1);
      case NotifChannel.wallet:
        context.push(AppRoutes.wallet);
      case NotifChannel.creator:
        context.push(AppRoutes.dashboard);
      case NotifChannel.security:
        context.push(AppRoutes.settingsSecurity);
      case NotifChannel.system:
        context.push(AppRoutes.settings);
      case NotifChannel.social:
        final username = meta['username'] as String?;
        if (notification.type == NotifType.follow &&
            username != null &&
            username.isNotEmpty) {
          context.push(AppRoutes.publicProfile.replaceFirst(':username', username));
          return;
        }
        final podcastId = meta['podcast_id'] as String?;
        if (podcastId != null && podcastId.isNotEmpty) {
          context.push(AppRoutes.podcast.replaceFirst(':id', podcastId));
        } else {
          context.go(AppRoutes.home);
        }
    }
  }

  Future<void> _respondToStageInvitation(
    BuildContext context,
    AppNotification notification,
    bool accept,
  ) async {
    final invitationId = notification.metadata['invitation_id'] as String?;
    if (invitationId == null || invitationId.isEmpty) {
      _toast(context, 'This invitation is no longer valid.');
      return;
    }
    try {
      final result = await Supabase.instance.client.rpc(
        'respond_stage_invitation',
        params: {'p_invitation_id': invitationId, 'p_accept': accept},
      );
      if (!context.mounted) return;
      if (result is Map && result['ok'] != true) {
        final reason = result['reason'] as String? ?? 'unknown_error';
        _toast(context, switch (reason) {
          'invitation_expired' => 'This stage invitation has expired.',
          'speaker_limit' => 'The stage is full. Try again later.',
          'room_not_live' => 'This live room has ended.',
          'banned' => 'You cannot join this room.',
          _ => 'Could not respond to the invitation.',
        });
        await ref.read(notificationsProvider.notifier).refresh();
        return;
      }
      await ref.read(notificationsProvider.notifier).refresh();
      if (!context.mounted) return;
      _toast(context, accept ? 'Invitation accepted. Joining the stage…' : 'Invitation declined.');
      if (accept) ref.read(mainShellTabProvider.notifier).switchTo(1);
    } catch (_) {
      if (context.mounted) _toast(context, 'Could not respond. Check your connection and try again.');
    }
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = AppColors.textPrimary;
    final muted =
        AppColors.textSecondary;

    final state = ref.watch(notificationsProvider);
    final notifier = ref.read(notificationsProvider.notifier);

    final body = RefreshIndicator(
      onRefresh: () => notifier.refresh(),
      color: AppColors.eco,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _buildHeader(context, state, notifier, isDark, text, muted),
          ),
          SliverToBoxAdapter(
            child: _buildChips(state, notifier, isDark, muted),
          ),
          if (state.isOffline)
            SliverToBoxAdapter(child: _OfflineBanner(isDark: isDark)),
          if (state.error != null && state.items.isEmpty)
            SliverToBoxAdapter(
              child: _ErrorState(
                isDark: isDark,
                muted: muted,
                onRetry: notifier.load,
              ),
            )
          else if (state.isLoading && state.items.isEmpty)
            const SliverToBoxAdapter(child: _SkeletonList())
          else if (state.isEmpty)
            SliverToBoxAdapter(child: _EmptyState(isDark: isDark, muted: muted))
          else ...[
            ..._buildFeedSlivers(state, isDark, text, muted),
            if (state.loadingMore)
              const SliverToBoxAdapter(child: _LoadingMore())
            else if (!state.hasMore)
              SliverToBoxAdapter(child: _EndOfList(isDark: isDark, muted: muted)),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxxl)),
        ],
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppConstants.phoneShellMaxWidth),
        child: Stack(
          children: [
            body,
            if (state.isSelectMode) _SelectionBar(state: state, notifier: notifier),
          ],
        ),
      ),
    );
  }

  // ── Header: search + actions ───────────────────────────────────────

  Widget _buildHeader(
    BuildContext context,
    NotificationsState state,
    NotificationsNotifier notifier,
    bool isDark,
    Color text,
    Color muted,
  ) {
    final hasUnread = state.items.any((n) => !n.read);
    final inSelection = state.isSelectMode;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.s,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // The DetailScaffold app bar already titles this screen, so
              // the header only shows the selection counter / actions.
              if (inSelection)
                Expanded(
                  child: Text(
                    '${state.selected.length} selected',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleS,
                      fontWeight: FontWeight.w800,
                      letterSpacing: AppTypography.trackingTightSmall,
                      color: text,
                    ),
                  ),
                )
              else
                const Spacer(),
              if (inSelection) ...[
                TextButton(
                  onPressed: notifier.selectAllVisible,
                  child: const Text('Select all'),
                ),
                IconButton(
                  onPressed: notifier.exitSelectMode,
                  icon: const Icon(Icons.close_rounded),
                  color: muted,
                  tooltip: 'Cancel',
                ),
              ] else ...[
                IconButton(
                  onPressed: hasUnread ? notifier.markAllRead : null,
                  icon: const Icon(Icons.done_all_rounded),
                  color: hasUnread ? AppColors.eco : muted,
                  tooltip: 'Mark all as read',
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.sPlus),
          _SearchField(
            controller: _search,
            isDark: isDark,
            text: text,
            isSearching: state.isSearching,
            onChanged: notifier.setQuery,
            onClear: () {
              _search.clear();
              notifier.clearSearch();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildChips(
    NotificationsState state,
    NotificationsNotifier notifier,
    bool isDark,
    Color muted,
  ) {
    final chips = <({String label, NotifChannel? channel})>[
      (label: 'All', channel: null),
      (label: 'Unread', channel: null),
      for (final c in NotifChannel.values) (label: c.label, channel: c),
    ];

    return SizedBox(
      height: 44,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.s,
        ),
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final chip = chips[index];
          final isUnreadChip = chip.label == 'Unread';
          final active = isUnreadChip
              ? state.unreadOnly
              : chip.channel != null && state.channel == chip.channel;
          return _FilterChip(
            label: chip.label,
            active: active,
            isDark: isDark,
            muted: muted,
            onTap: () {
              if (isUnreadChip) {
                notifier.toggleUnreadOnly();
              } else {
                notifier.setChannel(chip.channel);
              }
            },
          );
        },
      ),
    );
  }

  // ── Feed slivers ───────────────────────────────────────────────────

  List<Widget> _buildFeedSlivers(
    NotificationsState state,
    bool isDark,
    Color text,
    Color muted,
  ) {
    final rows = <_FeedRow>[];
    // Archived rows never appear in the active feed (belt-and-braces on top
    // of the provider's own filtering).
    final visible = state.items.where((n) => !n.isArchived).toList();
    for (final group in NotifGroup.values) {
      final items = visible.where((n) => n.group == group).toList();
      if (items.isEmpty) continue;
      rows.add(_FeedRowHeader(group.label, isFirst: rows.isEmpty));
      rows.addAll(items.map(_FeedRowItem.new));
    }

    return [
      SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, index) {
          final row = rows[index];
          return switch (row) {
            _FeedRowHeader(:final label, :final isFirst) => Padding(
                padding: EdgeInsets.only(
                  top: isFirst ? AppSpacing.s : AppSpacing.xxl,
                  bottom: AppSpacing.m,
                  left: AppSpacing.xl,
                  right: AppSpacing.xl,
                ),
                child: Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w700,
                    letterSpacing: AppTypography.trackingWider,
                    color: muted,
                  ),
                ),
              ),
            _FeedRowItem(:final notification) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: _NotificationCard(
                  key: ValueKey<int>(notification.id),
                  notification: notification,
                  isDark: isDark,
                  text: text,
                  muted: muted,
                  selectMode: state.isSelectMode,
                  selected: state.selected.contains(notification.id),
                  onTap: () => _open(context, notification),
                  onLongPress: () {
                    final notifier = ref.read(notificationsProvider.notifier);
                    if (!state.isSelectMode) notifier.enterSelectMode();
                    notifier.toggleSelect(notification.id);
                  },
                  onArchived: () {
                    ref
                        .read(notificationsProvider.notifier)
                        .archive(notification.id);
                    _toast(context, 'Notification archived');
                  },
                  onDeleted: () {
                    ref
                        .read(notificationsProvider.notifier)
                        .delete(notification.id);
                    _toast(context, 'Notification deleted');
                  },
                  onStageInviteResponse: notification.type == NotifType.stageInvite
                      ? (accept) => _respondToStageInvitation(context, notification, accept)
                      : null,
                ),
              ),
          };
        },
      ),
    ];
  }
}

// ── Flat feed row types ──────────────────────────────────────────────

sealed class _FeedRow {
  const _FeedRow();
}

class _FeedRowHeader extends _FeedRow {
  const _FeedRowHeader(this.label, {required this.isFirst});

  final String label;
  final bool isFirst;
}

class _FeedRowItem extends _FeedRow {
  const _FeedRowItem(this.notification);

  final AppNotification notification;
}

// ── Search field (Apple-style glass) ────────────────────────────────

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.isDark,
    required this.text,
    required this.isSearching,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool isDark;
  final Color text;
  final bool isSearching;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final fill = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.04);
    final border = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.09);

    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: border, width: 1),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          color: text,
        ),
        decoration: InputDecoration(
          hintText: 'Search notifications',
          hintStyle: TextStyle(color: text.withValues(alpha: 0.4)),
          prefixIcon: const Icon(
            Icons.search_rounded,
            size: AppIconSizes.action,
          ),
          suffixIcon: isSearching
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : controller.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.cancel_rounded, size: 18),
                      onPressed: onClear,
                    )
                  : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.only(top: 10),
        ),
      ),
    );
  }
}

// ── Filter chip ─────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.active,
    required this.isDark,
    required this.muted,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool isDark;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = active
        ? AppColors.accentSoft
        : (isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.05));

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.mPlus),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? AppColors.accentLine
                : (isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.08)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.caption,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? AppColors.accent : muted,
          ),
        ),
      ),
    );
  }
}

// ── Notification card ───────────────────────────────────────────────

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    super.key,
    required this.notification,
    required this.isDark,
    required this.text,
    required this.muted,
    required this.selectMode,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onArchived,
    required this.onDeleted,
    this.onStageInviteResponse,
  });

  final AppNotification notification;
  final bool isDark;
  final Color text;
  final Color muted;
  final bool selectMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onArchived;
  final VoidCallback onDeleted;
  final ValueChanged<bool>? onStageInviteResponse;

  @override
  Widget build(BuildContext context) {
    final accent = notification.type.color;
    final unread = !notification.read;

    final borderColor =
        unread ? accent.withValues(alpha: 0x30 / 255) : (isDark
            ? Colors.white.withValues(alpha: 0.09)
            : Colors.black.withValues(alpha: 0.07));

    Widget content = GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(bottom: AppSpacing.sPlus),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(
            color: selectMode && selected
                ? AppColors.eco
                : borderColor,
            width: selectMode && selected ? 1.6 : 1,
          ),
          boxShadow: unread
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0x18 / 255),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : (isDark ? null : AppShadows.card),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AvatarWithBadge(notification: notification, isDark: isDark),
            const SizedBox(width: AppSpacing.mPlus),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (notification.title.isNotEmpty) ...[
                    Text(
                      notification.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    notification.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.cardTitle,
                      height: 1.45,
                      fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                      color: text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (notification.type == NotifType.stageInvite &&
                      onStageInviteResponse != null) ...[
                    const SizedBox(height: AppSpacing.s),
                    Wrap(
                      spacing: AppSpacing.s,
                      children: [
                        FilledButton(
                          onPressed: () => onStageInviteResponse!(true),
                          child: const Text('Accept invitation'),
                        ),
                        OutlinedButton(
                          onPressed: () => onStageInviteResponse!(false),
                          child: const Text('Decline'),
                        ),
                      ],
                    ),
                  ],
                  Row(
                    children: [
                      Text(
                        notification.time,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          color: muted,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          notification.channel.label,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            if (selectMode)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: AnimatedContainer(
                  duration: AppAnimations.toggle,
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected
                        ? AppColors.eco
                        : Colors.transparent,
                    border: Border.all(
                      color: selected
                          ? AppColors.eco
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.3)
                              : Colors.black.withValues(alpha: 0.25)),
                      width: 1.6,
                    ),
                  ),
                  child: selected
                      ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                      : null,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: AnimatedOpacity(
                  duration: AppAnimations.toggle,
                  opacity: unread ? 1 : 0,
                  child: ExcludeSemantics(
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.eco,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (selectMode) return content;

    return Dismissible(
      key: ValueKey<int>(notification.id),
      direction: DismissDirection.horizontal,
      background: _SwipeBackground(
        alignment: Alignment.centerRight,
        icon: Icons.archive_rounded,
        color: AppColors.sky,
        isDark: isDark,
      ),
      secondaryBackground: _SwipeBackground(
        alignment: Alignment.centerLeft,
        icon: Icons.delete_rounded,
        color: AppColors.rose,
        isDark: isDark,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              backgroundColor:
                  AppColors.surface,
              title: const Text('Delete notification?'),
              content: const Text('This removes it permanently.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete'),
                ),
              ],
            ),
          );
          return confirmed ?? false;
        }
        return true;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          onArchived();
        } else {
          onDeleted();
        }
      },
      child: content,
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.alignment,
    required this.icon,
    required this.color,
    required this.isDark,
  });

  final Alignment alignment;
  final IconData icon;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sPlus),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      alignment: alignment,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0x14 / 255),
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: color.withValues(alpha: 0x30 / 255)),
      ),
      child: Icon(icon, color: color, size: AppIconSizes.action),
    );
  }
}

// ── Avatar + type badge ─────────────────────────────────────────────

class _AvatarWithBadge extends StatelessWidget {
  const _AvatarWithBadge({required this.notification, required this.isDark});

  final AppNotification notification;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Avatar(photoId: notification.avatar, size: 44),
        Positioned(
          right: -4,
          bottom: -4,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: notification.type.color,
              border: Border.all(color: bg, width: 2),
            ),
            child: Icon(notification.type.icon, size: 10, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

// ── Selection action bar ────────────────────────────────────────────

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({required this.state, required this.notifier});

  final NotificationsState state;
  final NotificationsNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark
        ? AppColors.darkSurface
        : AppColors.lightSurface;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.button),
            ),
            border: Border(
              top: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
              ),
            ),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _SelectionAction(
                icon: Icons.done_all_rounded,
                label: 'Read',
                color: AppColors.eco,
                onTap: state.selected.isEmpty
                    ? null
                    : () => notifier.bulkAction('read'),
              ),
              _SelectionAction(
                icon: Icons.archive_rounded,
                label: 'Archive',
                color: AppColors.sky,
                onTap: state.selected.isEmpty
                    ? null
                    : () => notifier.bulkAction('archive'),
              ),
              _SelectionAction(
                icon: Icons.delete_rounded,
                label: 'Delete',
                color: AppColors.rose,
                onTap: state.selected.isEmpty
                    ? null
                    : () => notifier.bulkAction('delete'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionAction extends StatelessWidget {
  const _SelectionAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.mPlus),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: onTap == null ? color.withValues(alpha: 0.3) : color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: onTap == null
                    ? color.withValues(alpha: 0.3)
                    : color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── States ──────────────────────────────────────────────────────────

class _SkeletonList extends StatelessWidget {
  const _SkeletonList();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base =
        isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Column(
        children: [
          for (var i = 0; i < 5; i++)
            Container(
              height: 88,
              margin: const EdgeInsets.only(bottom: AppSpacing.sPlus),
              decoration: BoxDecoration(
                color: base,
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
            ),
        ],
      ),
    );
  }
}

class _LoadingMore extends StatelessWidget {
  const _LoadingMore();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.l),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      ),
    );
  }
}

class _EndOfList extends StatelessWidget {
  const _EndOfList({required this.isDark, required this.muted});

  final bool isDark;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
      child: Center(
        child: Text(
          'You\'re all caught up',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.caption,
            color: muted,
          ),
        ),
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sPlus),
        decoration: BoxDecoration(
          color: AppColors.amber.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded, color: AppColors.amber, size: 18),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(
                'Offline — showing saved notifications',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  color: AppColors.amber,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.isDark, required this.muted, required this.onRetry});

  final bool isDark;
  final Color muted;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.rose.withValues(alpha: 0x10 / 255),
              border: Border.all(color: AppColors.rose.withValues(alpha: 0.25 / 255)),
            ),
            child: const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.rose,
              size: 30,
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          Text(
            'Couldn\'t load notifications',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            'Check your connection and try again',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: muted,
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          FilledButton.icon(
            onPressed: onRetry,
            style: FilledButton.styleFrom(backgroundColor: AppColors.eco),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.isDark, required this.muted});

  final bool isDark;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 120),
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.eco.withValues(alpha: 0x10 / 255),
                border: Border.all(color: AppColors.eco.withValues(alpha: 0.25 / 255)),
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: AppColors.eco,
                size: 30,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              "You're all caught up",
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.titleS,
                fontWeight: FontWeight.w800,
                letterSpacing: AppTypography.trackingTightSmall,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            Text(
              'New activity will show up here',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
