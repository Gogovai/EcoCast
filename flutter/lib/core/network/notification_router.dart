import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/supabase_config.dart';

/// Routes notifications to the correct in-app destination.
///
/// Handles three scenarios:
/// 1. **Foreground** — app is open, FCM message arrives via `onMessage`
/// 2. **Background** — app is in background, tap opens the app via `onMessageOpenedApp`
/// 3. **Terminated** — app was killed, tap opens via `getInitialMessage`
///
/// Each message payload must contain:
/// - `type`: the notification category (e.g. `new_episode`, `live_started`,
///   `gift_received`, `comment_reply`, `follow`)
/// - Optional `id` / `podcastId` / `roomId` for deep-linking
class NotificationRouter {
  NotificationRouter({required this.router});

  final GoRouter router;

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _tapSub;
  bool _started = false;

  /// Begin listening for notification taps. Call once after `GoRouter` is
  /// available (i.e. inside a widget `initState` or a post-frame callback).
  void start() {
    if (_started) return;
    _started = true;

    // ── Foreground messages ────────────────────────────────────────
    _foregroundSub = FirebaseMessaging.onMessage.listen(_onForeground);

    // ── Background / terminated tap ────────────────────────────────
    _tapSub = FirebaseMessaging.onMessageOpenedApp.listen(onTap);

    // Cold-start from terminated state.
    unawaited(
      FirebaseMessaging.instance
          .getInitialMessage()
          .then<void>((message) {
            if (message != null) onTap(message);
          })
          .catchError((Object error, StackTrace stackTrace) {
            debugPrint(
              'NotificationRouter: failed to read initial notification: $error',
            );
          }),
    );
  }

  /// Logs foreground messages to Analytics (silent — no UI disruption).
  void _onForeground(RemoteMessage message) {
    debugPrint('NotificationRouter: foreground message: ${message.messageId}');
    FirebaseAnalytics.instance.logEvent(
      name: 'notification_received',
      parameters: {
        'type': message.data['type'] ?? 'unknown',
        'foreground': true,
      },
    );
  }

  /// Routes a notification tap to the correct screen.
  void onTap(RemoteMessage message) {
    final data = message.data;
    final type = (data['type'] as String? ?? '').toLowerCase();
    final id = data['id'] as String?;

    debugPrint('NotificationRouter: tap type=$type id=$id');

    FirebaseAnalytics.instance.logEvent(
      name: 'notification_tap',
      parameters: {'type': type, 'id': id ?? ''},
    );

    if (!SupabaseConfig.isConfigured) {
      debugPrint(
        'NotificationRouter: backend unavailable; opening notifications.',
      );
      router.go('/notifications');
      return;
    }

    switch (type) {
      case 'new_episode':
      case 'newepisode':
        final podcastId =
            data['podcastId'] as String? ??
            data['podcast_id'] as String? ??
            id;
        if (podcastId != null && podcastId.isNotEmpty) {
          router.go('/podcast/$podcastId');
        } else {
          router.go('/notifications');
        }
      case 'episode_comment':
      case 'episodecomment':
        final podcastId =
            data['podcastId'] as String? ??
            data['podcast_id'] as String? ??
            id;
        if (podcastId != null && podcastId.isNotEmpty) {
          router.go('/podcast/$podcastId');
        } else {
          router.go('/notifications');
        }
      case 'live':
      case 'live_started':
      case 'livestarted':
        final roomId =
            data['roomId'] as String? ??
            data['room_id'] as String? ??
            id;
        if (roomId != null && roomId.isNotEmpty) {
          router.go('/live-room/$roomId');
        } else {
          router.go('/notifications');
        }
      case 'gift_received':
      case 'giftreceived':
        router.go('/wallet');
      case 'follow':
        router.go('/profile');
      case 'comment_reply':
      case 'commentreply':
        router.go('/notifications');
      case 'moderation':
        router.go('/admin/moderation');
      default:
        router.go('/notifications');
    }
  }

  void dispose() {
    _foregroundSub?.cancel();
    _tapSub?.cancel();
  }
}

/// Creates and starts a notification router for the active app router.
final notificationRouterProvider =
    Provider.family<NotificationRouter, GoRouter>((ref, router) {
      final notificationRouter = NotificationRouter(router: router)..start();
      ref.onDispose(notificationRouter.dispose);
      return notificationRouter;
    });
