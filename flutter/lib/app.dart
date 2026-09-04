import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'providers/theme_mode_provider.dart';
import 'repositories/authentication_repository.dart';
import 'theme/app_theme.dart';

/// Root application widget — hosts the new EchoCast UI on top of the shared
/// Supabase data layer.
///
/// Uses a [GoRouter] so the new screens get deep-linkable routes while the
/// legacy feature pages (Creator Studio, Wallet, Admin…) stay reachable.
/// An auth gate redirects signed-out users to the sign-in screen and
/// signed-in users to the shell.
class EcocastApp extends ConsumerWidget {
  const EcocastApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    // Boot-time auth subscription: keeps the auth element alive for the whole
    // app session so sign-in/up/out emissions always reach [authUserProvider]
    // and the router redirect re-runs.
    ref.watch(authUserProvider);

    // Light / Dark / System — the selected mode comes from
    // [themeModeProvider] (persisted locally) and applies app-wide. The
    // Material layer and every legacy page resolve their colors from these
    // ThemeData; the new shell screens resolve surfaces through the same
    // brightness so the whole app follows the selection.
    final themeMode = ref.watch(themeModeProvider);

    // Mirror MaterialApp's own resolution so the static palette (used by the
    // new shell screens) follows the same Light / Dark / System selection.
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final effectiveBrightness = switch (themeMode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => platformBrightness,
    };
    AppColors.setBrightness(effectiveBrightness);

    return MaterialApp.router(
      title: 'EchoCast',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
