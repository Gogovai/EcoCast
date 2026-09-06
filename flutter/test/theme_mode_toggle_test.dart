import 'package:ecocast/providers/theme_mode_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('theme toggle updates light and dark immediately', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeModeProvider.overrideWith(
            () => ThemeModeNotifier(initialMode: ThemeMode.light),
          ),
        ],
        child: const _ThemeToggleProbe(),
      ),
    );

    expect(
      Theme.of(tester.element(find.text('Theme probe'))).brightness,
      Brightness.light,
    );
    expect(find.text('light'), findsOneWidget);

    // State changes synchronously; no navigation or restart is required.
    await tester.tap(find.byKey(const ValueKey('toggle-theme')));
    await tester.pump();

    expect(
      Theme.of(tester.element(find.text('Theme probe'))).brightness,
      Brightness.dark,
    );
    expect(find.text('dark'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('toggle-theme')));
    await tester.pump();

    expect(
      Theme.of(tester.element(find.text('Theme probe'))).brightness,
      Brightness.light,
    );
    expect(find.text('light'), findsOneWidget);
  });
}

class _ThemeToggleProbe extends ConsumerWidget {
  const _ThemeToggleProbe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return MaterialApp(
      theme: ThemeData(brightness: Brightness.light),
      darkTheme: ThemeData(brightness: Brightness.dark),
      themeMode: mode,
      home: Scaffold(
        body: Column(
          children: [
            const Text('Theme probe'),
            Text(mode.name),
            FilledButton(
              key: const ValueKey('toggle-theme'),
              onPressed: ref.read(themeModeProvider.notifier).toggle,
              child: const Text('Toggle'),
            ),
          ],
        ),
      ),
    );
  }
}
