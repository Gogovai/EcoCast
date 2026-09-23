import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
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
import 'repositories/offline_cache_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb && kDebugMode) {
    SemanticsBinding.instance.ensureSemantics();
  }

  // Initialize Firebase before anything else that depends on it.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  debugPrint('EcoCast environment: ${SupabaseConfig.env.label} '
      '(${SupabaseConfig.isConfigured ? 'Supabase configured' : 'demo mode'})');
  final configWarning = SupabaseConfig.configWarning;
  if (configWarning != null) debugPrint('⚠️  EcoCast config: $configWarning');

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
}
