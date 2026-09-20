import 'dart:async';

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
import 'repositories/offline_cache_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb && kDebugMode) {
    SemanticsBinding.instance.ensureSemantics();
  }

  debugPrint('EcoCast environment: ${SupabaseConfig.env.label} '
      '(${SupabaseConfig.isConfigured ? 'Supabase configured' : 'demo mode'})');
  final configWarning = SupabaseConfig.configWarning;
  if (configWarning != null) debugPrint('⚠️  EcoCast config: $configWarning');

  // Minimal init: just Hive (fast) so the app can render the splash immediately.
  await Hive.initFlutter();

  final darkTheme = AppTheme.dark;
  assert(darkTheme.brightness == Brightness.dark);

  final container = ProviderContainer();
  runApp(UncontrolledProviderScope(
    container: container,
    child: const EcocastApp(),
  ));

  // Heavy init runs AFTER runApp() so the UI thread is never blocked.
  await _backgroundInit(container);
}

/// All expensive initialization happens here, after the first frame renders.
Future<void> _backgroundInit(ProviderContainer container) async {
  // 1. Supabase — network + auth token read (non-blocking to UI).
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

  // 2. Audio engine — lazy init, only when playback is first requested.
  //    Skip AudioService.init() on startup to avoid Android ANR.
  //    EcoCastAudioEngine.instance.init() is now called on first play().

  // 3. Offline cache — open all Hive boxes in parallel.
  try {
    await container.read(offlineSyncCoordinatorProvider).start();
  } catch (e) {
    debugPrint('Offline sync init error: $e');
  }

  // 4. FCM — fire-and-forget.
  unawaited(container.read(fcmServiceProvider).start());
}
