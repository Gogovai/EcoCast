import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_environment.dart';
import 'core/config/supabase_config.dart';
import 'core/services/fcm_service.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'repositories/authentication_repository.dart';
import 'repositories/offline_cache_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Public HTTPS share links and GoRouter must use the same clean paths.
  // Hosting rewrites unknown paths to index.html for direct links/refresh.
  if (kIsWeb) usePathUrlStrategy();

  // Keep the normal Flutter Web pointer-event path during debugging.
  // Forcing semantics on for every Chrome debug session can interfere with
  // pointer hit testing on some engine/browser combinations. Screen readers
  // can still opt in through Flutter's standard accessibility affordance.
  // Developers testing accessibility explicitly may enable this flag.
  const forceDebugWebSemantics = bool.fromEnvironment(
    'ENABLE_DEBUG_WEB_SEMANTICS',
    defaultValue: false,
  );
  if (kIsWeb && kDebugMode && forceDebugWebSemantics) {
    SemanticsBinding.instance.ensureSemantics();
  }

  debugPrint(
    'EcoCast environment: ${SupabaseConfig.env.label} '
    '(${SupabaseConfig.isConfigured ? 'Supabase configured' : 'demo mode'})',
  );
  final configWarning = SupabaseConfig.configWarning;
  if (configWarning != null) debugPrint('EcoCast config: $configWarning');

  // A misconfigured production build must never fall through to demo/mock
  // authentication. Show a real error instead of a fake working app.
  if (SupabaseConfig.env == AppEnvironment.production &&
      !SupabaseConfig.isConfigured) {
    _showBackendUnavailable();
    return;
  }

  var supabaseInitialized = false;
  // Keep optional Firebase web SDK loading from delaying the first frame.
  await Future.wait([
    Hive.initFlutter(),
    if (SupabaseConfig.isConfigured)
      () async {
        try {
          await Supabase.initialize(
            url: SupabaseConfig.url,
            publishableKey: SupabaseConfig.anonKey,
            authOptions: const FlutterAuthClientOptions(
              authFlowType: AuthFlowType.pkce,
            ),
          );
          supabaseInitialized = true;
        } catch (e) {
          debugPrint('Supabase init error: $e');
        }
      }(),
  ]);

  if (SupabaseConfig.env == AppEnvironment.production &&
      !supabaseInitialized) {
    _showBackendUnavailable();
    return;
  }

  final darkTheme = AppTheme.dark;
  assert(darkTheme.brightness == Brightness.dark);

  final container = ProviderContainer();
  runApp(
    UncontrolledProviderScope(container: container, child: const EcocastApp()),
  );

  unawaited(_initializeFirebaseServices(container));
  unawaited(_backgroundInit(container));
}

Future<void> _initializeFirebaseServices(ProviderContainer container) async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ).timeout(const Duration(seconds: 15));

    if (!kDebugMode) {
      // Crashlytics is native-only. On web its unsupported error handlers
      // could abort this method before FCM starts.
      if (!kIsWeb) {
        FlutterError.onError =
            FirebaseCrashlytics.instance.recordFlutterFatalError;
        PlatformDispatcher.instance.onError = (error, stack) {
          FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
          return true;
        };
      }
      try {
        await FirebaseAnalytics.instance.logAppOpen();
      } catch (error, stackTrace) {
        debugPrint(
          'Firebase Analytics failed to log app open: $error\\n$stackTrace',
        );
      }
    }

    await container.read(fcmServiceProvider).start();
  } catch (error, stackTrace) {
    debugPrint('Firebase services initialization failed: $error\n$stackTrace');
  }
}

Future<void> _backgroundInit(ProviderContainer container) async {
  // Offline cache — open all Hive boxes in parallel.
  try {
    await container.read(offlineSyncCoordinatorProvider).start();
  } catch (e) {
    debugPrint('Offline sync init error: $e');
  }

  // Heal stale profile rows — e.g. Google accounts whose profiles.avatar_url
  // predates the OAuth picture sync (stage/header avatars fell back to the
  // generic person icon). Avatar-only and failure-tolerant.
  unawaited(SupabaseAuthenticationRepository.backfillAvatarFromMetadata());
}

void _showBackendUnavailable() {
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Color(0xFF111315),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off_outlined, size: 48, color: Colors.white70),
                SizedBox(height: 16),
                Text(
                  'EcoCast is temporarily unavailable',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'The secure service could not initialize. '
                  'Refresh the page or reopen EcoCast to retry.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
