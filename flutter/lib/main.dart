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
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/player/audio_engine.dart';
import 'repositories/offline_cache_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb && kDebugMode) {
    SemanticsBinding.instance.ensureSemantics();
  }

  await Hive.initFlutter();

  debugPrint('EcoCast environment: ${SupabaseConfig.env.label} '
      '(${SupabaseConfig.isConfigured ? 'Supabase configured' : 'demo mode'})');
  final configWarning = SupabaseConfig.configWarning;
  if (configWarning != null) debugPrint('⚠️  EcoCast config: $configWarning');

  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  await EcoCastAudioEngine.instance.init();

  const ThemeMode initialThemeMode = ThemeMode.dark;

  // AppColors is a legacy-compatible token layer used by existing widgets.
  // Initialize both ThemeData singletons under their intended brightness so
  // their construction cannot inherit the wrong global token state.
  AppColors.setBrightness(Brightness.light);
  final lightTheme = AppTheme.light;
  AppColors.setBrightness(Brightness.dark);
  final darkTheme = AppTheme.dark;
  assert(lightTheme.brightness == Brightness.light);
  assert(darkTheme.brightness == Brightness.dark);

  const effectiveBrightness = Brightness.dark;
  AppColors.setBrightness(effectiveBrightness);

  final container = ProviderContainer(
    overrides: [
      themeModeProvider.overrideWith(
        () => ThemeModeNotifier(initialMode: ThemeMode.dark),
      ),
    ],
  );
  await container.read(offlineSyncCoordinatorProvider).start();

  unawaited(container.read(fcmServiceProvider).start());
  runApp(UncontrolledProviderScope(
    container: container,
    child: const EcocastApp(),
  ));
}
