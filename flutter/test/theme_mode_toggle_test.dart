import 'package:ecocast/providers/theme_mode_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('theme toggle updates the active Material theme immediately',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          theme: ThemeData(brightness: Brightness.light),
          darkTheme: ThemeData(brightness: Brightness.dark),
          themeMode: ThemeMode.light,
          home: _ThemeToggleProbe(),
        ),
      ),
    );

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );
    expect(Theme.of(tester.element(find.text('Theme probe'))).brightness,
        Brightness.light);

    // The production notifier updates state synchronously before persistence,
    // so the visible theme must change on the same pump without navigation or
    // a restart.
    await tester.tap(find.byKey(const ValueKey('toggle-theme')));
    await tester.pump();

    expect(Theme.of(tester.element(find.text('Theme probe'))).brightness,
        Brightness.dark);
    expect(find.text('dark'), findsOneWidget);
  });
}

class _ThemeToggleProbe extends ConsumerWidget {
  const _ThemeToggleProbe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return Scaffold(
      body: Column(
        children: [
          const Text('Theme probe'),
          Text(mode.name),
          FilledButton(
            key: const ValueKey('toggle-theme'),
            onPressed: ref.read(themeModeProvider.notifier).setDark,
            child: const Text('Dark'),
          ),
        ],
      ),
    );
  }
}
