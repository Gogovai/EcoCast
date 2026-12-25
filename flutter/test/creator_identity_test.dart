import 'dart:async';

import 'package:ecocast/core/widgets/follow_button.dart';
import 'package:ecocast/core/widgets/skeleton.dart';
import 'package:ecocast/core/widgets/creator_check.dart';
import 'package:ecocast/core/widgets/avatar.dart';
import 'package:ecocast/features/live/widgets/live_identity.dart';
import 'package:ecocast/features/live/comments/comment_widgets.dart';
import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/home/home_data.dart' show Creator;
import 'package:ecocast/screens/discover_screen.dart';
import 'package:ecocast/repositories/follow_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Follows extends Fake implements FollowRepository {
  final ids = <String>{};
  final result = Completer<bool>();
  @override
  Future<bool> isFollowingUser(String userId) => result.future;
  @override
  Stream<bool> followStatusStream(String userId) => const Stream.empty();
  @override
  Future<void> followUser(String id) async {
    ids.add(id);
  }

  @override
  Future<void> unfollowUser(String id) async {
    ids.remove(id);
  }
}

void main() {
  testWidgets(
    'existing follower never sees a false Follow action while loading',
    (tester) async {
      final repo = _Follows();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [followRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: FollowButton(userId: 'creator', compact: true),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(SkeletonBlock), findsOneWidget);
      expect(find.text('Follow'), findsNothing);
      repo.result.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Unfollow'), findsOneWidget);
      expect(find.text('Follow'), findsNothing);
    },
  );

  for (final width in [132.0, 232.0]) {
    testWidgets('Portrait and UUID follow toggle stay separate at $width', (
      tester,
    ) async {
      final repo = _Follows();
      var opened = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            followRepositoryProvider.overrideWithValue(repo),
            discoverFollowingProvider.overrideWith(
              (ref) async => {...repo.ids},
            ),
            goldCreatorsProvider.overrideWith((ref) async => {'apostle'}),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: DiscoverCreatorTile(
                  onOpen: () {
                    opened = true;
                  },
                  width: width,
                  creator: const Creator(
                    userId: 'apostle',
                    id: 0,
                    name: 'APOSTLE KOBBY-CHRIS',
                    avatar: '',
                    handle: '@apostle',
                    followers: '43.4K',
                    verified: true,
                    category: 'Faith',
                    podcasts: 0,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(Avatar)), const Size.square(96));
      final name = find.text('APOSTLE KOBBY-CHRIS');
      expect(tester.getRect(name).width, lessThanOrEqualTo(width + 0.1));
      expect(
        tester.getCenter(name).dx,
        closeTo(tester.getCenter(find.byType(Avatar)).dx, 0.1),
      );
      expect(find.text('43.4K Followers'), findsOneWidget);
      expect(find.text('@apostle'), findsNothing);
      await tester.tap(find.text('Follow'));
      await tester.pumpAndSettle();
      expect(repo.ids, {'apostle'});
      await tester.tap(find.text('Unfollow'));
      await tester.pumpAndSettle();
      expect(repo.ids, isEmpty);
      expect(opened, isFalse);
      await tester.tap(find.byType(Avatar));
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'Comments distinguish gold, blue and unverified users with identical names',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goldCreatorsProvider.overrideWith((ref) async => {'gold'}),
            liveVerifiedProvider.overrideWith((ref, id) async => id != 'other'),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 290,
                child: Column(
                  children: [
                    for (final id in ['gold', 'blue', 'other'])
                      CommentBubble(
                        comment: LiveComment(
                          id: id,
                          roomId: 1,
                          authorId: id,
                          authorRole: CommentAuthorRole.viewer,
                          authorName: 'Apostle Kobby Chris',
                          authorAvatar: '',
                          text: 'Test',
                          timestamp: DateTime.utc(2026),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CreatorCheck), findsNWidgets(2));
      for (final check in ['gold', 'blue']) {
        final badge = find.byWidgetPredicate(
          (w) => w is CreatorCheck && w.userId == check,
        );
        expect(
          tester
              .widget<Icon>(
                find.descendant(of: badge, matching: find.byType(Icon)),
              )
              .color,
          check == 'gold' ? const Color(0xFFFFC64B) : const Color(0xFF489BFF),
        );
      }
      expect(tester.takeException(), isNull);
    },
  );
}
