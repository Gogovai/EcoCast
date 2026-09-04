import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kThemeModePrefsKey = 'ecocast.theme_mode';

/// Mirrors the React `dark` state with system-adaptive support and local
/// persistence: the selected [ThemeMode] survives app restarts via
/// [SharedPreferences]. The choice is device-local (never synced) so it works
/// offline and per-install.
final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  ThemeModeNotifier({this.initialMode = ThemeMode.system});

  /// Restored value passed in at construction (boot-time override). The
  /// notifier must never write `state` before it is mounted — the factory
  /// supplies this field instead.
  final ThemeMode initialMode;

  @override
  ThemeMode build() => initialMode;

  void setLight() => _set(ThemeMode.light);

  void setDark() => _set(ThemeMode.dark);

  /// Follow the operating-system brightness.
  void setSystem() => _set(ThemeMode.system);

  void toggle() =>
      _set(state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);

  Future<void> _set(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kThemeModePrefsKey, mode.name);
    } catch (_) {
      // Persistence is best-effort; the in-memory theme still applies.
    }
  }
}
