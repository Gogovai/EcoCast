import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'features/player/player_provider.dart';
import 'features/notifications/notifications_provider.dart';
import 'features/wallet/wallet_provider.dart';
import 'features/settings/settings_provider.dart';
import 'repositories/authentication_repository.dart';
import 'theme/app_theme.dart';

/// Root application widget — hosts the new EcoCast UI on top of the shared
/// Supabase data layer.
///
/// Uses a [GoRouter] so the new screens get deep-linkable routes while the
/// legacy feature pages (Creator Studio, Wallet, Admin…) stay reachable.
/// An auth gate redirects signed-out users to the sign-in screen and
/// signed-in users to the shell.
class EcocastApp extends ConsumerStatefulWidget {
  const EcocastApp({super.key});

  @override
  ConsumerState<EcocastApp> createState() => _EcocastAppState();
}

class _EcocastAppState extends ConsumerState<EcocastApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(settingsProvider.notifier).load());
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    // Boot-time auth subscription: keeps the auth element alive for the whole
    // app session so sign-in/up/out emissions always reach [authUserProvider]
    // and the router redirect re-runs.
    ref.watch(authUserProvider);
    ref.listen(currentUserProvider, (previous, next) {
      if (previous?.id != next?.id) {
        // Session-independent providers otherwise retain the previous user's
        // playback, financial data and notification feed in this process.
        if (previous != null) {
          ref.read(playerProvider.notifier).stop();
          ref.read(playerProvider.notifier).clearQueue();
        }
        ref.invalidate(notificationsProvider);
        ref.invalidate(walletProvider);
        ref.invalidate(settingsProvider);
        ref.read(settingsProvider.notifier).load();
      }
    });
    ref.listen(settingsProvider, (previous, next) {
      final playbackSpeed = next.settings.playbackSpeed;
      if (previous?.settings.playbackSpeed == playbackSpeed) return;

      final speed = double.tryParse(playbackSpeed.replaceAll('×', '')) ?? 1.0;
      ref.read(playerProvider.notifier).setSpeed(speed);
    });
    final settings = ref.watch(settingsProvider).settings;
    final userScale =
        ((double.tryParse(settings.fontScale.replaceAll('%', '')) ?? 100) / 100)
            .clamp(0.8, 1.4)
            .toDouble();

    // Dark-only by design: EcoCast ships a single dark theme. There is no
    // light mode and no system-brightness following.
    return MaterialApp.router(
      title: 'EcoCast',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: router,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: _PreferenceTextScaler(mediaQuery.textScaler, userScale),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

class _PreferenceTextScaler extends TextScaler {
  const _PreferenceTextScaler(this.systemScaler, this.preferenceScale);

  final TextScaler systemScaler;
  final double preferenceScale;

  @override
  double scale(double fontSize) =>
      systemScaler.scale(fontSize * preferenceScale);

  @override
  double get textScaleFactor => systemScaler.scale(14 * preferenceScale) / 14;

  @override
  bool operator ==(Object other) =>
      other is _PreferenceTextScaler &&
      other.systemScaler == systemScaler &&
      other.preferenceScale == preferenceScale;

  @override
  int get hashCode => Object.hash(systemScaler, preferenceScale);
}
