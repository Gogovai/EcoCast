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

  // Crashlytics setup + Hive + Supabase — all independent after Firebase.
  if (!kDebugMode) {
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }

  debugPrint('EcoCast environment: ${SupabaseConfig.env.label} '
      '(${SupabaseConfig.isConfigured ? 'Supabase configured' : 'demo mode'})');
  final configWarning = SupabaseConfig.configWarning;
  if (configWarning != null) debugPrint('EcoCast config: $configWarning');

  // Hive + Supabase init in parallel — both are independent.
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
        } catch (e) {
          debugPrint('Supabase init error: $e');
        }
      }(),
  ]);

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

/// Non-critical background init after the first frame.
Future<void> _backgroundInit(ProviderContainer container) async {
  // Log app open — fire-and-forget.
  if (!kDebugMode) {
    unawaited(FirebaseAnalytics.instance.logAppOpen());
  }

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
