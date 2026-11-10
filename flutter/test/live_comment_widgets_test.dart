import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LiveComment _comment({CommentAuthorRole role = CommentAuthorRole.viewer}) =>
    LiveComment(
      id: 'server-message',
      roomId: 7,
      authorId: 'listener',
      authorName: 'A listener with a very long international display name',
      authorAvatar: '',
      authorRole: role,
      text: 'A thoughtful contribution from the audience.',
      timestamp: DateTime(2026),
      isPinned: true,
    );

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData.dark(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.8)),
    child: child!,
  ),
  home: Scaffold(body: child),
);

void main() {
  testWidgets(
    'pinned audience comments keep the author role and fit large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          Align(
            alignment: Alignment.topCenter,
            child: PinnedCommentBanner(comment: _comment(), onUnpin: () {}),
          ),
        ),
      );
      expect(find.text('Host'), findsNothing);
      expect(find.text('Mod'), findsNothing);
      final unpin = find.byTooltip('Unpin comment');
      expect(tester.getSize(unpin).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(unpin).height, greaterThanOrEqualTo(44));
      expect(tester.takeException(), isNull);
    },
  );

  for (final role in [CommentAuthorRole.host, CommentAuthorRole.moderator]) {
    testWidgets('pinned $role comments show the correct badge', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          Align(
            alignment: Alignment.topCenter,
            child: PinnedCommentBanner(comment: _comment(role: role)),
          ),
        ),
      );
      expect(
        find.text(role == CommentAuthorRole.host ? 'Host' : 'Mod'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'host moderation menu scrolls in a short viewport and closes once',
    (tester) async {
      tester.view.physicalSize = const Size(320, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var reports = 0;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                builder: (_) => CommentContextMenu(
                  comment: _comment(),
                  isHost: true,
                  isModerator: false,
                  isDark: true,
                  onPin: () {},
                  onUnpin: () {},
                  onDelete: () {},
                  onMute: () {},
                  onBlock: () {},
                  onReply: () {},
                  onCopy: () {},
                  onReport: () => reports++,
                ),
              ),
              child: const Text('Open actions'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open actions'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Report'), 100);
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(reports, 1);
      expect(find.text('Open actions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
