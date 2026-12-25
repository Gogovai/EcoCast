import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:ecocast/core/widgets/creator_check.dart';
import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'long stage speaker identity and reply fit a narrow chat bubble',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final comment = LiveComment(
        id: 'comment-1',
        roomId: 22,
        authorId: 'user-1',
        authorName: 'A very very long podcast speaker name that does not fit',
        authorAvatar: '',
        authorRole: CommentAuthorRole.host,
        text: 'The microphone should stay accessible.',
        replyToName: 'An exceptionally long username for the reply preview',
        timestamp: DateTime(2026, 11, 7),
        isPinned: true,
        isHighlighted: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveVerifiedProvider('user-1').overrideWith((ref) async => true),
            goldCreatorsProvider.overrideWith((ref) async => {'user-1'}),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 260,
                  child: CommentBubble(comment: comment),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CreatorCheck), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.text('Host'), findsOneWidget);
      expect(find.text(comment.text), findsOneWidget);
    },
  );
}
