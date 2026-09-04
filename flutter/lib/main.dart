import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/supabase_config.dart';
import 'core/services/fcm_service.dart';
import 'core/theme/app_theme.dart';
import 'features/player/audio_engine.dart';
import 'providers/theme_mode_provider.dart';
import 'repositories/offline_cache_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Expose the semantics tree in debug web builds so automation (and screen
  // readers) can drive the app — Flutter web renders to a canvas, and without
  // this the DOM has no interactive nodes to test against.
  if (kIsWeb && kDebugMode) {
    SemanticsBinding.instance.ensureSemantics();
  }

  // Boot the offline cache (Hive) before any screen opens a box.
  await Hive.initFlutter();

  // Announce the active environment loudly — development must never
  // silently run against production (see AppEnvironment/SupabaseConfig).
  debugPrint('EcoCast environment: ${SupabaseConfig.env.label} '
      '(${SupabaseConfig.isConfigured ? 'Supabase configured' : 'demo mode'})');
  final configWarning = SupabaseConfig.configWarning;
  if (configWarning != null) debugPrint('⚠️  EcoCast config: $configWarning');

  // Boot Supabase for the active environment (explicit APP_ENV + credentials;
  // placeholders in demo mode). The client persists the session so login is
  // restored automatically after an app restart.
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  // Background audio engine (just_audio + audio_service): lockscreen /
  // notification / headset controls. Safe no-op where the platform has no
  // audio backend (widget tests, web previews).
  await EcoCastAudioEngine.instance.init();

  // Restore the persisted theme choice (Light / Dark / System) before the
  // first frame so the app boots in the user's selected mode.
  ThemeMode initialThemeMode = ThemeMode.system;
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(kThemeModePrefsKey);
    initialThemeMode = ThemeMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => ThemeMode.system,
    );
  } catch (_) {
    // Best-effort — defaults to System.
  }

  // AppTheme contains brightness-sensitive design tokens that are consumed by
  // a large amount of legacy UI through AppColors. Build both ThemeData
  // instances once, under their intended brightness, before MaterialApp can
  // lazily initialize them in an arbitrary order. This prevents the first
  // accessed theme from contaminating the other theme's colors.
  AppTheme.initialize();

  // Own the provider scope so the offline sync coordinator can be started
  // before the UI mounts: it watches real connectivity and refreshes the
  // Hive cache on reconnect.
  final container = ProviderContainer(
    overrides: [
      themeModeProvider.overrideWith(
        () => ThemeModeNotifier(initialMode: initialThemeMode),
      ),
    ],
  );
  await container.read(offlineSyncCoordinatorProvider).start();

  // FCM push: register the device token once an authenticated Supabase user
  // is available, refresh on token rotation, unregister on sign-out. Safe
  // no-op until the Firebase Android config (google-services.json) exists.
  unawaited(container.read(fcmServiceProvider).start());
  runApp(UncontrolledProviderScope(
    container: container,
    child: const EcocastApp(),
  ));
}
