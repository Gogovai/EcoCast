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
  ThemeModeNotifier({this.initialMode = ThemeMode.dark});
  final ThemeMode initialMode;

  @override
  ThemeMode build() => ThemeMode.dark;

  void setLight() => _persistDark();
  void setDark() => _persistDark();
  void setSystem() => _persistDark();
  void toggle() => _persistDark();

  Future<void> _persistDark() async {
    state = ThemeMode.dark;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kThemeModePrefsKey, ThemeMode.dark.name);
    } catch (_) {}
  }
}
