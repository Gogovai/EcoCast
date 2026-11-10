// ═══════════════════════════════════════════════════════════════════
// Widget tests: the episode discussion composer (EpisodeCommentInput)
//
// Message-app lifecycle contract (spec §3 / §6 / §10):
//
//   • idle send control is visibly disabled and cannot submit
//   • typing enables send; whitespace-only drafts stay unsendable
//   • the draft is cleared ONLY after the backend accepts the comment
//   • a failed send preserves the draft and surfaces clear feedback
//   • rapid taps during an in-flight post never duplicate the comment
//   • long text grows the composer to a capped height, then scrolls
//     internally instead of covering the screen
//   • bottom safe-area is applied exactly once and never stacked on the
//     open keyboard
// ═══════════════════════════════════════════════════════════════════
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/core/theme/app_spacing.dart';
import 'package:ecocast/features/podcast/episode_detail_page.dart';
import 'package:ecocast/repositories/comment_repository.dart';

/// Backend spy for episode comments: records accepted posts, can fail on
/// demand and can hold a post behind a gate so the pending state is visible.
class _FakeCommentRepository implements CommentRepository {
  final List<String> posted = [];
  int calls = 0;
  bool fail = false;
  Completer<void>? gate;

  @override
  Future<void> postComment(int episodeId, String text) async {
    calls++;
    final gate = this.gate;
    if (gate != null) await gate.future;
    if (fail) throw StateError('network_down');
    posted.add(text);
  }

  @override
  Future<List<Comment>> getComments(int episodeId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpComposer(
  WidgetTester tester,
  _FakeCommentRepository repo, {
  int? episodeId = 5,
  Size viewport = const Size(360, 640),
  ValueNotifier<int?>? episodeTarget,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [commentRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(
          resizeToAvoidBottomInset: true,
          body: Column(
            children: [
              const Expanded(child: SizedBox()),
              if (episodeTarget == null)
                EpisodeCommentInput(episodeId: episodeId)
              else
                ValueListenableBuilder<int?>(
                  valueListenable: episodeTarget,
                  builder: (_, target, _) =>
                      EpisodeCommentInput(episodeId: target),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Finder get _sendButton => find.bySemanticsLabel('Post comment');
Finder get _field => find.byType(TextField);

void main() {
  group('Episode composer send states', () {
    testWidgets('the send target is accessible by touch and keyboard', (
      tester,
    ) async {
      final repo = _FakeCommentRepository();
      await _pumpComposer(tester, repo);
      expect(tester.getSize(_sendButton).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(_sendButton).height, greaterThanOrEqualTo(44));
      await tester.enterText(_field, 'a keyboard thought');
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.pump();
      expect(repo.posted, ['a keyboard thought']);
    });

    testWidgets('a completed send preserves edits made while posting', (
      tester,
    ) async {
      final repo = _FakeCommentRepository()..gate = Completer<void>();
      await _pumpComposer(tester, repo);
      await tester.enterText(_field, 'first thought');
      await tester.pump();
      await tester.tap(_sendButton);
      await tester.pump();
      await tester.enterText(_field, 'a second thought');
      repo.gate!.complete();
      await tester.pump();
      await tester.pump();
      expect(repo.posted, ['first thought']);
      expect(
        tester.widget<TextField>(_field).controller!.text,
        'a second thought',
      );
    });

    testWidgets('an older episode send cannot clear the next episode draft', (
      tester,
    ) async {
      final repo = _FakeCommentRepository()..gate = Completer<void>();
      final episode = ValueNotifier<int?>(5);
      addTearDown(episode.dispose);
      await _pumpComposer(tester, repo, episodeTarget: episode);
      await tester.enterText(_field, 'episode five thought');
      await tester.pump();
      await tester.tap(_sendButton);
      await tester.pump();
      episode.value = 6;
      await tester.pump();
      expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
      await tester.enterText(_field, 'episode six thought');
      repo.gate!.complete();
      await tester.pump();
      await tester.pump();
      expect(
        tester.widget<TextField>(_field).controller!.text,
        'episode six thought',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('leaving during a pending send does not use disposed state', (
      tester,
    ) async {
      final repo = _FakeCommentRepository()..gate = Completer<void>();
      await _pumpComposer(tester, repo);
      await tester.enterText(_field, 'a thought before leaving');
      await tester.pump();
      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      repo.gate!.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('idle send is disabled; typing enables it', (tester) async {
      final repo = _FakeCommentRepository();
      await _pumpComposer(tester, repo);

      expect(find.text('Add a comment...'), findsOneWidget);

      // Idle: the send control exists but is semantically disabled —
      // it must not look or behave like a working button.
      expect(_sendButton, findsOneWidget);
      expect(
        tester
            .getSemantics(_sendButton)
            .getSemanticsData()
            .flagsCollection
            .isEnabled,
        ui.Tristate.isFalse,
      );
      await tester.tap(_sendButton);
      await tester.pump();
      expect(repo.calls, 0);

      // Real text → enabled and submittable.
      await tester.enterText(_field, 'hello episode');
      await tester.pump();
      expect(
        tester
            .getSemantics(_sendButton)
            .getSemanticsData()
            .flagsCollection
            .isEnabled,
        ui.Tristate.isTrue,
      );

      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(repo.calls, 1);
      expect(repo.posted.single, 'hello episode');
      // Success clears the draft.
      expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    });

    testWidgets('whitespace-only drafts cannot be submitted', (tester) async {
      final repo = _FakeCommentRepository();
      await _pumpComposer(tester, repo);

      await tester.enterText(_field, '    ');
      await tester.pump();
      expect(
        tester
            .getSemantics(_sendButton)
            .getSemanticsData()
            .flagsCollection
            .isEnabled,
        ui.Tristate.isFalse,
      );
      await tester.tap(_sendButton);
      await tester.pump();
      expect(repo.calls, 0);
    });

    testWidgets('failed post preserves the draft and shows feedback', (
      tester,
    ) async {
      final repo = _FakeCommentRepository()..fail = true;
      await _pumpComposer(tester, repo);

      await tester.enterText(_field, 'important thought');
      await tester.pump();
      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      // The draft survives the failure and clear feedback is shown.
      expect(
        tester.widget<TextField>(_field).controller!.text,
        'important thought',
      );
      expect(find.textContaining('try again'), findsOneWidget);
      expect(repo.posted, isEmpty);

      // Retry after the backend recovers succeeds without duplicates.
      repo.fail = false;
      await tester.tap(_sendButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(repo.posted, ['important thought']);
      expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    });

    testWidgets('rapid taps during an in-flight post never duplicate', (
      tester,
    ) async {
      final repo = _FakeCommentRepository();
      final gate = Completer<void>();
      repo.gate = gate;
      await _pumpComposer(tester, repo);

      await tester.enterText(_field, 'only once');
      await tester.pump();
      await tester.tap(_sendButton);
      await tester.pump();

      // Pending state: spinner shows, draft stays, second tap is a no-op.
      expect(
        find.descendant(
          of: _sendButton,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(_field).controller!.text, 'only once');
      await tester.tap(_sendButton, warnIfMissed: false);
      await tester.pump();
      expect(repo.calls, 1);

      gate.complete();
      repo.gate = null;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(repo.posted, ['only once']);
      expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    });

    testWidgets('a null episode id keeps the composer usable but inert', (
      tester,
    ) async {
      final repo = _FakeCommentRepository();
      await _pumpComposer(tester, repo, episodeId: null);

      await tester.enterText(_field, 'no target');
      await tester.pump();
      await tester.tap(_sendButton);
      await tester.pump();
      expect(repo.calls, 0);
      // Draft preserved — nothing was consumed.
      expect(tester.widget<TextField>(_field).controller!.text, 'no target');
    });
  });

  group('Episode composer layout', () {
    testWidgets('long text grows to a capped height, then scrolls internally', (
      tester,
    ) async {
      final repo = _FakeCommentRepository();
      await _pumpComposer(tester, repo, viewport: const Size(500, 800));

      await tester.enterText(_field, 'short');
      await tester.pump();
      final singleLine = tester.getRect(_field).height;

      await tester.enterText(
        _field,
        List.generate(6, (i) => 'episode comment line ${i + 1}').join('\n'),
      );
      await tester.pump();
      final grown = tester.getRect(_field).height;
      expect(grown, greaterThan(singleLine));

      // Past the 4-line cap the height stops growing (internal scroll).
      await tester.enterText(
        _field,
        List.generate(
          30,
          (i) => 'an even longer episode comment ${i + 1}',
        ).join('\n'),
      );
      await tester.pump();
      expect(tester.getRect(_field).height, closeTo(grown, 1.0));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'safe area is applied exactly once and never stacked on the keyboard',
      (tester) async {
        final repo = _FakeCommentRepository();
        await _pumpComposer(tester, repo);

        // Idle: one bottom safe-area inset above the physical bottom.
        tester.view.viewPadding = const FakeViewPadding(bottom: 34);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          tester.getRect(_field).bottom,
          closeTo(640 - 34 - AppSpacing.s, 2.0),
        );

        // Keyboard open: the viewInset alone positions the composer —
        // the 34px safe-area must not stack on top of the keyboard.
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          tester.getRect(_field).bottom,
          closeTo(640 - 260 - AppSpacing.s, 2.0),
        );
      },
    );
  });
}
