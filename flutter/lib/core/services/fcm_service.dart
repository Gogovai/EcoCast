import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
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
///   • Web is skipped (needs a service-worker setup).
class FcmService {
  FcmService({required this.notifications});

  final NotificationRepository notifications;

  bool _started = false;
  bool _firebaseReady = false;
  String? _currentToken;
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<String>? _tokenRefreshSub;

  /// Initializes Firebase and binds token registration to the Supabase
  /// auth lifecycle. Safe to call once at app startup; never throws.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Android + iOS only: web requires a service-worker setup.
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    // Demo mode (no real Supabase credentials) has no auth state to bind to.
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;

    try {
      await Firebase.initializeApp();
      _firebaseReady = true;
    } catch (e) {
      // No google-services.json / GoogleService-Info.plist yet — push
      // activates automatically once the Firebase config is added. Never
      // crash app startup.
      debugPrint('FcmService: Firebase not configured, push disabled: $e');
      return;
    }

    // Device-token rotation (new FCM token on Android, new APNs token on
    // iOS — FCM refreshes follow APNs registration on iOS).
    _tokenRefreshSub =
        FirebaseMessaging.instance.onTokenRefresh.listen((_) {
      unawaited(_onTokenRefresh());
    });

    // Register when a user signs in / a session is restored, unregister on
    // sign-out. The initial emission (INITIAL_SESSION) covers cold starts
    // with a persisted session.
    _authSub = client.auth.onAuthStateChange.listen((state) {
      if (state.session?.user != null) {
        unawaited(_onAuthenticated());
      } else {
        unawaited(_onSignedOut());
      }
    });

    // Covers the already-restored-session case if the stream emitted
    // before this listener attached.
    if (client.auth.currentUser != null) {
      unawaited(_onAuthenticated());
    }
  }

  /// Requests notification permission and registers the current device
  /// token for the signed-in user.
  Future<void> _onAuthenticated() async {
    if (!_firebaseReady) return;

    if (Platform.isIOS) {
      // iOS permission prompt (alert/badge/sound).
      final settings = await FirebaseMessaging.instance
          .requestPermission(alert: true, badge: true, sound: true);
      final status = settings.authorizationStatus;
      if (status != AuthorizationStatus.authorized &&
          status != AuthorizationStatus.provisional) {
        debugPrint('FcmService: iOS notification permission not granted.');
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

  String get _platformName => Platform.isIOS ? 'ios' : 'android';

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
    } catch (e) {
      debugPrint('FcmService: register_push_token failed: $e');
    }
  }

  /// Unregisters the last-known token on sign-out.
  Future<void> _onSignedOut() async {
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
