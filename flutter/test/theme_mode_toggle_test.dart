import 'package:ecocast/providers/theme_mode_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('theme mode is permanently dark', () {
    final container = ProviderContainer(
      overrides: [
        themeModeProvider.overrideWith(
          () => ThemeModeNotifier(initialMode: ThemeMode.light),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.dark);

    final notifier = container.read(themeModeProvider.notifier);
    notifier.setLight();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    notifier.setSystem();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    notifier.toggle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
  });
}
