import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'repositories/authentication_repository.dart';
import 'theme/app_theme.dart';

/// Root application widget — hosts the new EcoCast UI on top of the shared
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

    // Dark-only by design: EcoCast ships a single dark theme. There is no
    // light mode and no system-brightness following.
    return MaterialApp.router(
      title: 'EcoCast',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: router,
    );
  }
}
