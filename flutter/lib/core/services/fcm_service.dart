import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../repositories/notification_repository.dart';
import '../config/supabase_config.dart';

/// Owns the Firebase Cloud Messaging / APNs device-token lifecycle.
///
/// Flow:
///   app start → Firebase.initializeApp → notification permission
///   → device token (FCM on Android, raw APNs on iOS)
///   → register_push_token(token, 'android' | 'ios') → push_tokens
///   token refresh → re-register
///   sign-out → unregister_push_token(token)
///
/// Guarantees:
///   • A token is never registered before an authenticated Supabase user
///     exists — every register path checks `auth.currentUser`.
///   • Graceful when Firebase is not configured yet (no google-services.json
///     / GoogleService-Info.plist): initialization is skipped, the app works
///     normally, and push delivery turns on automatically once the config is
///     dropped in.
///   • Android registers the FCM token; iOS registers the raw APNs device
///     token (delivered by push-notify via APNs HTTP/2 with an ES256 JWT).
///   • Web registers an FCM token when the service worker and VAPID key are configured.
class FcmService {
  FcmService({required this.notifications});

  final NotificationRepository notifications;

  bool _started = false;
  bool _firebaseReady = false;
  String? _currentToken;
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<String>? _tokenRefreshSub;

  /// Called when a foreground FCM message arrives. Set by the app shell to
  /// display in-app notification banners.
  void Function(RemoteMessage message)? onForegroundMessage;

  /// Initializes Firebase messaging and binds token registration to the
  /// Supabase auth lifecycle. Safe to call once at app startup; never throws.
  ///
  /// Firebase is already initialized in `main.dart` with
  /// `DefaultFirebaseOptions.currentPlatform`.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Web push uses the checked-in Firebase messaging service worker.
    // A custom Firebase Web Push (VAPID) key can be injected at build time.
    if (!kIsWeb && !Platform.isAndroid && !Platform.isIOS) return;

    // Demo mode (no real Supabase credentials) has no auth state to bind to.
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;

    _firebaseReady = true;

    // Token refresh → re-register.
    _tokenRefreshSub =
        FirebaseMessaging.instance.onTokenRefresh.listen((_) {
      unawaited(_onTokenRefresh());
    });

    // Foreground messages — log to Analytics + invoke callback for in-app banner.
    FirebaseMessaging.onMessage.listen((msg) {
      FirebaseAnalytics.instance.logEvent(
        name: 'fcm_foreground_message',
        parameters: {'message_id': msg.messageId ?? ''},
      );
      onForegroundMessage?.call(msg);
    });

    // Notification taps (background/terminated) — log to Analytics.
    FirebaseMessaging.onMessageOpenedApp.listen((msg) {
      FirebaseAnalytics.instance.logEvent(
        name: 'fcm_notification_tap',
        parameters: {'message_id': msg.messageId ?? ''},
      );
    });

    // Register when a user signs in / a session is restored, unregister on
    // sign-out. The initial emission (INITIAL_SESSION) covers cold starts
    // with a persisted session.
    _authSub = client.auth.onAuthStateChange.listen((state) {
      if (state.session?.user != null) {
        unawaited(_onAuthenticated());
      } else if (state.event == AuthChangeEvent.signedOut) {
        unawaited(unregisterCurrentDevice());
      }
    }, onError: (Object error) {
      debugPrint('[fcm] auth stream temporarily unavailable: $error');
    });

    // Covers the already-restored-session case if the stream emitted
    // before this listener attached.
    if (client.auth.currentUser != null) {
      unawaited(_onAuthenticated());
    }
  }

  /// Requests notification permission from a user-initiated settings action
  /// and registers the current device token. Returns false when Firebase,
  /// Supabase auth, or browser/OS permission is unavailable.
  Future<bool> requestPermissionAndRegister() async {
    final client = SupabaseConfig.tryResolveClient();
    if (!_firebaseReady || client?.auth.currentUser == null) return false;
    try {
      await _onAuthenticated();
      return _currentToken != null;
    } catch (error) {
      debugPrint('FcmService: explicit push registration failed: $error');
      return false;
    }
  }

  /// Requests notification permission and registers the current device
  /// token for the signed-in user.
  Future<void> _onAuthenticated() async {
    if (!_firebaseReady) return;

    if (kIsWeb || Platform.isIOS) {
      // Browser and iOS notification permission is managed by Firebase.
      final settings = await FirebaseMessaging.instance
          .requestPermission(alert: true, badge: true, sound: true);
      final status = settings.authorizationStatus;
      if (status != AuthorizationStatus.authorized &&
          status != AuthorizationStatus.provisional) {
        debugPrint('FcmService: notification permission not granted.');
        return;
      }
    } else {
      // Android 13+ requires a runtime permission; older Android grants
      // POST_NOTIFICATIONS at install time.
      final status = await Permission.notification.status;
      if (status.isDenied || status.isPermanentlyDenied) {
        final result = await Permission.notification.request();
        if (!result.isGranted) {
          debugPrint('FcmService: notification permission denied; skipping.');
          return;
        }
      }
    }

    final token = await _deviceToken();
    if (token != null) {
      await _onToken(token, platform: _platformName);
    }
  }

  /// The token refreshed (FCM or APNs rotation) — re-register for the
  /// signed-in user.
  Future<void> _onTokenRefresh() async {
    if (!_firebaseReady) return;
    final token = await _deviceToken();
    if (token != null) {
      await _onToken(token, platform: _platformName);
    }
  }

  /// Fetches the platform's device token: the FCM registration token on
  /// Android, the raw APNs device token (hex) on iOS. APNs registration can
  /// land a moment after launch, so iOS polls briefly.
  Future<String?> _deviceToken() async {
    try {
      final messaging = FirebaseMessaging.instance;
      if (kIsWeb) {
        const vapidKey = String.fromEnvironment('FCM_VAPID_KEY');
        // Chrome/Web Push requires the public VAPID key from Firebase
        // Console. Keep the fallback attempt for projects whose SDK config
        // already supplies a default, but make missing deployment config
        // visible in logs instead of silently treating push as configured.
        if (vapidKey.isEmpty) {
          debugPrint(
            'FcmService: FCM_VAPID_KEY is empty; configure the Firebase Web '
            'Push public key with --dart-define=FCM_VAPID_KEY=...',
          );
        }
        return await messaging.getToken(
          vapidKey: vapidKey.isEmpty ? null : vapidKey,
        );
      }
      if (Platform.isIOS) {
        var token = await messaging.getAPNSToken();
        for (var i = 0; i < 10 && token == null; i++) {
          await Future.delayed(const Duration(milliseconds: 300));
          token = await messaging.getAPNSToken();
        }
        return token;
      }
      return await messaging.getToken();
    } catch (e) {
      debugPrint('FcmService: token fetch failed: $e');
      return null;
    }
  }

  String get _platformName =>
      kIsWeb ? 'web' : (Platform.isIOS ? 'ios' : 'android');

  /// Registers [token] only when an authenticated Supabase user exists.
  Future<void> _onToken(String token, {required String platform}) async {
    _currentToken = token;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null || client.auth.currentUser == null) {
      // No authenticated user yet — do not register (the server RPC is
      // auth-scoped and would reject a null uid). The token stays cached
      // so a later sign-out can clean it up.
      return;
    }
    try {
      await notifications.registerPushToken(token, platform: platform);
      await FirebaseAnalytics.instance.logEvent(
        name: 'fcm_token_registered',
        parameters: {'platform': platform},
      );
    } catch (e) {
      debugPrint('FcmService: register_push_token failed: $e');
    }
  }

  /// Unregisters the last-known token on sign-out.
  Future<void> unregisterCurrentDevice() async {
    final token = _currentToken;
    _currentToken = null;
    if (token == null) return;
    try {
      await notifications.unregisterPushToken(token);
    } catch (e) {
      debugPrint('FcmService: unregister_push_token failed: $e');
    }
  }

  void dispose() {
    _authSub?.cancel();
    _tokenRefreshSub?.cancel();
  }
}

/// Riverpod provider — one instance for the app lifetime, started from
/// `main()` after Supabase is initialized.
final fcmServiceProvider = Provider<FcmService>((ref) {
  final repo = ref.watch(notificationRepositoryProvider);
  return FcmService(notifications: repo);
});
