import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/app_routes.dart';
import '../data/ecocast.dart';
import '../features/live/live_data.dart';
import '../features/live/live_room_list_provider.dart';
import '../features/live/live_room_screen.dart' show LiveRoomRouteArgs;
import '../features/notifications/notifications_data.dart';
import '../features/home/home_provider.dart' show unreadNotificationsProvider;
import '../repositories/live_repository.dart';
import '../repositories/notification_repository.dart';
import '../repositories/offline_cache_repository.dart';
import '../responsive/responsive.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../features/home/widgets/mini_player.dart';
import '../features/player/player_provider.dart';

/// Notification Center converted exactly from the EcoCast notifications page,
/// now fed by the shared [NotificationRepository] (Supabase `notifications`
/// table with Realtime refresh).
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _allRead = false;
  bool _deletingAll = false;
  int _filterIndex = 0;
  List<AppNotification> _notifications = [];
  bool _loading = true;
  String? _error;
  StreamSubscription<NotificationEvent>? _sub;

  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';

  static const _filters = ['All', 'Episodes', 'Live', 'Gifts', 'Social'];

  /// Channel for each filter chip (null = all).
  static NotifChannel? _channelFor(int index) => switch (index) {
        1 => NotifChannel.podcasts,
        2 => NotifChannel.live,
        3 => NotifChannel.wallet,
        4 => NotifChannel.social,
        _ => null,
      };

  @override
  void initState() {
    super.initState();
    _load();
    _sub = ref
        .read(notificationRepositoryProvider)
        .onNotificationsChanged()
        .listen((_) => _load());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _sub?.cancel();
    super.dispose();
  }

  /// Debounced backend search — the query goes to the `search_notifications`
  /// RPC, not a client-side filter over the first page.
  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _query = value.trim());
      _load();
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    if (_query.isEmpty) return;
    setState(() => _query = '');
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = _notifications.isEmpty);
    try {
      final repo = ref.read(notificationRepositoryProvider);
      final items = _query.isNotEmpty
          ? await repo.searchNotifications(_query)
          : await repo.getNotifications(channel: _channelFor(_filterIndex));
      if (!mounted) return;
      setState(() {
        _notifications = items;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load notifications.';
      });
    }
  }

  void _markAllRead() {
    setState(() => _allRead = true);
    ref.read(notificationRepositoryProvider).markAllRead().catchError((_) {});
  }

  /// Delete a single notification only after a clear user confirmation.
  Future<void> _deleteNotification(AppNotification notification) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete notification?'),
        content: const Text('This notification will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(notificationRepositoryProvider).delete(notification.id);
      try {
        await ref.read(offlineCacheRepositoryProvider).remove(
          CacheArea.notifications, CacheArea.singleKey,
        );
      } catch (_) { /* Cache cleanup is best effort. */ }
      if (!mounted) return;
      setState(() {
        _notifications.removeWhere((n) => n.id == notification.id);
      });
      ref.invalidate(unreadNotificationsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notification deleted')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete notification. Try again.')),
      );
    }
  }

  /// Clear every notification owned by this account, even if it is filtered
  /// out, beyond the first page, or previously archived.
  Future<void> _clearAllNotifications() async {
    if (_deletingAll) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear all notifications?'),
        content: const Text(
          'All your notifications, including archived items, will be '
          'permanently deleted. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deletingAll = true);
    try {
      await ref.read(notificationRepositoryProvider).deleteAll();
      try {
        await ref.read(offlineCacheRepositoryProvider).remove(
          CacheArea.notifications, CacheArea.singleKey,
        );
      } catch (_) { /* Server delete succeeded; cache cleanup is best effort. */ }
      if (!mounted) return;
      setState(() {
        _notifications = [];
        _allRead = false;
        _deletingAll = false;
      });
      ref.invalidate(unreadNotificationsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All notifications cleared')),
      );
      // Reset filtered and search views as well so no stale results linger.
      await _load();
    } catch (_) {
      if (!mounted) return;
      setState(() => _deletingAll = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not clear notifications. Try again.')),
      );
    }
  }

  /// Archive a notification (declutters the inbox) with an Undo snackbar.
  void _archive(AppNotification n) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(notificationRepositoryProvider);
    await repo.markArchived(n.id).catchError((_) {});
    if (!mounted) return;
    setState(() => _notifications.removeWhere((x) => x.id == n.id));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Notification archived'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => repo.restore(n.id).catchError((_) {}),
          ),
        ),
      );
  }

  /// Groups notifications by day, newest first, preserving backend order.
  List<AppNotification> get _today =>
      _notifications.where((n) => n.group == NotifGroup.today).toList();
  List<AppNotification> get _yesterday =>
      _notifications.where((n) => n.group == NotifGroup.yesterday).toList();
  List<AppNotification> get _earlier => _notifications
      .where((n) =>
          n.group == NotifGroup.week || n.group == NotifGroup.earlier)
      .toList();

  /// Reads a metadata value as an int — the mock fixtures carry ids as
  /// strings while Supabase JSON returns numbers, so both must parse.
  int? _metaInt(AppNotification n, String key) {
    final value = n.metadata[key];
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  /// Resolves a live-room deep link against the real backend: the loaded
  /// catalog first, then a by-id fetch, then the demo seed rooms.
  Future<void> _openRoom(int roomId) async {
    final catalog = ref.read(liveRoomListProvider).rooms;
    LiveRoom room;
    try {
      room = catalog.firstWhere((r) => r.id == roomId);
    } catch (_) {
      try {
        room = await ref.read(liveRepositoryProvider).getLiveRoom(roomId);
      } catch (_) {
        return;
      }
    }
    if (!mounted) return;
    context.push(AppRoutes.liveRoom, extra: LiveRoomRouteArgs(room: room));
  }

  /// Builds an action for a notification, or null when there is none.
  (String, void Function())? _actionFor(AppNotification n) {
    final roomId = _metaInt(n, 'room_id');
    if (n.channel == NotifChannel.live && roomId != null) {
      return ('Join Room', () => _openRoom(roomId));
    }
    final podcastId = _metaInt(n, 'podcast_id');
    if (podcastId != null) {
      return (
        'Open Podcast',
        () => context.push(
          AppRoutes.podcast.replaceFirst(':id', '$podcastId'),
        ),
      );
    }
    return null;
  }

  /// Maps a repository notification onto the new UI's card widget.
  Widget _cardFor(AppNotification n) {
    final action = _actionFor(n);
    final avatar = n.avatar.isEmpty ? null : avatarUrl(n.avatar, width: 100);
    final title = n.title.isEmpty ? n.type.channel.label : n.title;
    return _NotificationCard(
      unread: !n.read && !_allRead,
      read: n.read || _allRead,
      icon: n.type.icon,
      iconColor: n.type.color,
      iconBackground: n.type.color.withValues(alpha: 0.3),
      avatarUrl: avatar,
      title: title,
      time: relativeTime(n.createdAt, n.time),
      text: n.text,
      actionLabel: action?.$1,
      actionStyle: n.channel == NotifChannel.live
          ? _ActionStyle.white
          : _ActionStyle.glass,
      onAction: action?.$2,
      onArchive: () => _archive(n),
      onDelete: () => _deleteNotification(n),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: ResponsiveFrame(
          maxWidth: AppResponsive.maxColumnWidth,
          child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              GlassIconButton(
                                icon: Icons.chevron_left,
                                iconSize: 20,
                                color: AppColors.textSecondary,
                                onTap: () => Navigator.of(context).pop(),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Notifications',
                                style: TextStyle(
                                  fontFamily: AppFonts.display,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Notification actions',
                            icon: const Icon(Icons.more_vert_rounded),
                            enabled: !_deletingAll,
                            onSelected: (action) {
                              if (action == 'read') {
                                _markAllRead();
                              } else if (action == 'clear') {
                                _clearAllNotifications();
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'read',
                                child: Text('Mark all as read'),
                              ),
                              PopupMenuItem(
                                value: 'clear',
                                child: Text('Clear all notifications'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (var i = 0; i < _filters.length; i++) ...[
                              GestureDetector(
                                onTap: () {
                                  setState(() => _filterIndex = i);
                                  _load();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: i == _filterIndex
                                        ? AppColors.evergreen
                                        : AppColors.surface,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: i == _filterIndex
                                          ? Colors.transparent
                                          : AppColors.border,
                                    ),
                                  ),
                                  child: Text(
                                    _filters[i],
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: i == _filterIndex
                                          ? Colors.white
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: 16),
                            Icon(
                              Icons.search,
                              size: 18,
                              color: AppColors.textTertiary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                onChanged: _onSearchChanged,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppColors.textPrimary,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Search notifications...',
                                  hintStyle: TextStyle(
                                    fontSize: 14,
                                    color: AppColors.textTertiary,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty)
                              GestureDetector(
                                onTap: _clearSearch,
                                child: Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Icon(
                                    Icons.close,
                                    size: 16,
                                    color: AppColors.textTertiary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.evergreen,
                          ),
                        )
                      : _error != null && _notifications.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.notifications_off_outlined,
                                      size: 40,
                                      color: AppColors.textDim,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      _error!,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textTertiary,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    GestureDetector(
                                      onTap: _load,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 24,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.evergreen,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: const Text(
                                          'Retry',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : _notifications.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(32),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _query.isNotEmpty
                                              ? Icons.search_off_rounded
                                              : Icons.notifications_none_rounded,
                                          size: 40,
                                          color: AppColors.textDim,
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          _query.isNotEmpty
                                              ? 'No notifications match "$_query"'
                                              : 'You\'re all caught up!',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: AppColors.textTertiary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : ListView(
                                  padding: const EdgeInsets.only(bottom: 140),
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (_today.isNotEmpty) ...[
                                            const _DateLabel('Today'),
                                            for (final n in _today)
                                              _cardFor(n),
                                          ],
                                          if (_yesterday.isNotEmpty) ...[
                                            const _DateLabel('Yesterday'),
                                            for (final n in _yesterday)
                                              _cardFor(n),
                                          ],
                                          if (_earlier.isNotEmpty) ...[
                                            const _DateLabel('Earlier'),
                                            for (final n in _earlier)
                                              _cardFor(n),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: MiniPlayer(
                onOpen: () => context.push(AppRoutes.player),
                onClose: () => ref.read(playerProvider.notifier).stop(),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

enum _ActionStyle { white, glass, purple }

class _DateLabel extends StatelessWidget {
  const _DateLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
          color: AppColors.textTertiary,
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    this.icon,
    this.iconColor,
    this.iconBackground,
    this.avatarUrl,
    required this.title,
    required this.time,
    required this.text,
    this.actionLabel,
    this.actionStyle = _ActionStyle.glass,
    this.onAction,
    this.onArchive,
    this.onDelete,
    this.unread = false,
    this.read = false,
  });

  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackground;
  final String? avatarUrl;
  final String title;
  final String time;
  final String text;
  final String? actionLabel;
  final _ActionStyle actionStyle;
  final VoidCallback? onAction;
  final VoidCallback? onArchive;
  final VoidCallback? onDelete;
  final bool unread;
  final bool read;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: read ? 0.7 : 1.0,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: unread
              ? const Border(
                  left: BorderSide(color: AppColors.evergreen, width: 2),
                )
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _NotificationIcon(
              icon: icon,
              iconColor: iconColor,
              iconBackground: iconBackground,
              avatarUrl: avatarUrl,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          time,
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    text,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (actionLabel != null) ...[
                    const SizedBox(height: 12),
                    _NotificationAction(
                      label: actionLabel!,
                      style: actionStyle,
                      onTap: onAction,
                    ),
                  ],
                  if (onDelete != null) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded, size: 15),
                      label: const Text('Delete'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.coral,
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                  if (onArchive != null) ...[
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: onArchive,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.archive_outlined,
                            size: 14,
                            color: AppColors.textTertiary,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Archive',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (unread)
              const Padding(
                padding: EdgeInsets.only(left: 8, top: 2),
                child: SizedBox(
                  width: 8,
                  height: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.evergreen,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NotificationIcon extends StatelessWidget {
  const _NotificationIcon({
    this.icon,
    this.iconColor,
    this.iconBackground,
    this.avatarUrl,
  });

  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackground;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    final Widget inner;
    if (avatarUrl != null) {
      inner = ClipOval(
        child: Image.network(
          avatarUrl!,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surfaceSubtle),
        ),
      );
    } else {
      inner = Icon(icon, size: 24, color: iconColor);
    }

    final shape = avatarUrl != null ? BoxShape.circle : BoxShape.rectangle;
    final radius = avatarUrl != null ? null : BorderRadius.circular(12);

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: radius,
        color: iconBackground ?? Colors.transparent,
      ),
      child: inner,
    );
  }
}

class _NotificationAction extends StatelessWidget {
  const _NotificationAction({
    required this.label,
    required this.style,
    this.onTap,
  });

  final String label;
  final _ActionStyle style;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    switch (style) {
      case _ActionStyle.white:
        bg = AppColors.surface;
        fg = AppColors.textPrimary;
      case _ActionStyle.purple:
        bg = AppColors.evergreen;
        fg = Colors.white;
      case _ActionStyle.glass:
        bg = AppColors.surface;
        fg = AppColors.textPrimary;
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: style == _ActionStyle.glass
              ? Border.all(color: Colors.white.withValues(alpha: 0.1))
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
