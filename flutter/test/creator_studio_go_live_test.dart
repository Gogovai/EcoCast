import 'package:ecocast/features/creator/creator_studio_page.dart';
import 'package:ecocast/features/creator/studio_provider.dart';
import 'package:ecocast/repositories/studio_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _QuietStudioRepository implements StudioRepository {
  @override
  Stream<void> get onStudioChanges => const Stream.empty();

  @override
  void subscribeToChanges() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StudioWithoutData extends StudioNotifier {
  @override
  StudioState build() => const StudioState(isLoading: false);

  @override
  Future<void> loadAll({bool showLoader = true}) async {}
}

void main() {
  testWidgets('Creator Studio opens and dismisses the Go Live setup', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          studioRepositoryProvider.overrideWithValue(_QuietStudioRepository()),
          studioProvider.overrideWith(_StudioWithoutData.new),
        ],
        child: const MaterialApp(home: CreatorStudioPage()),
      ),
    );
    await tester.pumpAndSettle();

    final shortcut = find.text('Go\nLive');
    await tester.ensureVisible(shortcut);
    await tester.tap(shortcut);
    await tester.pumpAndSettle();

    final topic = find.widgetWithText(TextField, 'Topic');
    final submit = find.widgetWithText(FilledButton, 'Go Live');
    expect(topic, findsOneWidget);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await tester.enterText(topic, 'Creator Studio QA');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(topic, findsNothing);
    expect(shortcut, findsOneWidget);
  });
}
