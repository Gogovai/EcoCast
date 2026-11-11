import 'package:ecocast/features/live/comments/comment_input_widget.dart';
import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/room_membership_provider.dart';
import 'package:ecocast/features/live/live_reaction.dart';
import 'package:ecocast/features/live/live_reaction_provider.dart';
import 'package:ecocast/features/live/widgets/floating_reactions_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('idle floating reactions do not request animation frames',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 164,
                height: 280,
                child: FloatingReactionsLayer(roomId: 7),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'No reaction should mean no constantly repainting ticker.');
    expect(tester.takeException(), isNull);
  });

  testWidgets('incoming reaction does not start a ticker while building',
      (tester) async {
    final container = ProviderContainer(
      overrides: [
        liveReactionProvider.overrideWith(_TestLiveReactionNotifier.new),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 164,
              height: 280,
              child: FloatingReactionsLayer(roomId: 7),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    container.read(liveReactionProvider.notifier).send(ReactionType.heart);
    await tester.pump();
    expect(tester.takeException(), isNull,
        reason: 'Ticker must not mark AnimatedBuilder dirty during build.');
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('320px Android browser width keeps one pill and actions',
      (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomFanClubMembershipProvider(7)
              .overrideWith((ref) async => false),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Expanded(child: SizedBox.shrink()),
                CommentInputWidget(
                  roomId: 7,
                  currentUserId: 'listener',
                  currentUserName: 'Listener',
                  currentUserAvatar: '',
                  currentUserRole: CommentAuthorRole.viewer,
                  idleActions: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LiveFooterActionButton(
                        iconName: 'phone-call',
                        label: 'Call in',
                        onTap: null,
                      ),
                      LiveFooterActionButton(
                        iconName: 'share-2',
                        label: 'Share',
                        onTap: null,
                      ),
                      LiveFooterActionButton(
                        iconName: 'gift',
                        label: 'Gift',
                        onTap: null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.border, InputBorder.none);
    expect(field.decoration?.focusedBorder, InputBorder.none);
    expect(field.decoration?.filled, isFalse);
    expect(find.text('Say something...'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _TestLiveReactionNotifier extends LiveReactionNotifier {
  @override
  LiveReactionState build() => const LiveReactionState();

  @override
  void send(ReactionType type) {
    state = state.copyWith(
      pending: [
        ...state.pending,
        LiveReaction(
          id: state.pending.length + 1,
          type: type,
          timestamp: DateTime.now(),
        ),
      ],
    );
  }
}
