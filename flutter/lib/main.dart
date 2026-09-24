import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/supabase_config.dart';
import 'core/services/fcm_service.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'repositories/authentication_repository.dart';
import 'repositories/offline_cache_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb && kDebugMode) {
    SemanticsBinding.instance.ensureSemantics();
  }

  // Initialize Firebase before anything else that depends on it.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Crashlytics + Analytics — production error capture.
  await _setupCrashlytics();

  debugPrint('EcoCast environment: ${SupabaseConfig.env.label} '
      '(${SupabaseConfig.isConfigured ? 'Supabase configured' : 'demo mode'})');
  final configWarning = SupabaseConfig.configWarning;
  if (configWarning != null) debugPrint('EcoCast config: $configWarning');

  // Initialize Hive (fast) and Supabase (network) before runApp so all
  // Riverpod providers can resolve the client on first build.
  await Hive.initFlutter();

  if (SupabaseConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
    } catch (e) {
      debugPrint('Supabase init error: $e');
    }
  }

  final darkTheme = AppTheme.dark;
  assert(darkTheme.brightness == Brightness.dark);

  final container = ProviderContainer();
  runApp(UncontrolledProviderScope(
    container: container,
    child: const EcocastApp(),
  ));

  // Post-launch background tasks (non-critical).
  _backgroundInit(container);
}

/// Configures Firebase Crashlytics and Analytics.
/// - Flutter framework errors → Crashlytics
/// - Dart zone errors → Crashlytics (runZonedGuarded)
/// - No-op in debug mode (errors stay in console for development speed)
Future<void> _setupCrashlytics() async {
  if (kDebugMode) return;

  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;

  // Global error handler for errors caught by runZonedGuarded.
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  // Log app open event to Analytics.
  await FirebaseAnalytics.instance.logAppOpen();
}

/// Non-critical background init after the first frame.
Future<void> _backgroundInit(ProviderContainer container) async {
  // Offline cache — open all Hive boxes in parallel.
  try {
    await container.read(offlineSyncCoordinatorProvider).start();
  } catch (e) {
    debugPrint('Offline sync init error: $e');
  }

  // FCM — fire-and-forget.
  unawaited(container.read(fcmServiceProvider).start());

  // Heal stale profile rows — e.g. Google accounts whose profiles.avatar_url
  // predates the OAuth picture sync (stage/header avatars fell back to the
  // generic person icon). Avatar-only and failure-tolerant.
  unawaited(
    SupabaseAuthenticationRepository.backfillAvatarFromMetadata(),
  );
}
