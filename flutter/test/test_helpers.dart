import 'dart:async';

import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';
import 'package:ecocast/features/onboarding/onboarding_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seeds a clean in-memory preferences store that already has the first-launch
/// onboarding marked as seen, so the app boots past the onboarding pages onto
/// the sign-in screen (a returning user).
///
/// Pass [overrides] to add or replace further values, e.g.
/// `seedPrefs({OnboardingPrefs.key: false})` to exercise first launch.
void seedPrefs([Map<String, Object> overrides = const {}]) {
  SharedPreferences.setMockInitialValues({
    OnboardingPrefs.key: true,
    ...overrides,
  });
}

/// The one mock live-comment repository for widget tests.
///
/// Behaves like the Supabase implementation for the parts the UI depends on:
/// the stream is scoped to a room, sends echo back through it, chat mode and
/// mutes are remembered per room, and pinning re-emits the updated comment.
///
/// Suites that need a different backend contract (e.g. a server that assigns
/// its own message id) should define their own double in their test file
/// instead of forking this one.
class MockLiveCommentRepository implements LiveCommentRepository {
  final _comments = <LiveComment>[];
  final _controller = StreamController<LiveComment>.broadcast();
  final _chatModes = <int, ChatMode>{};
  final _mutedUsers = <int, List<MutedUser>>{};

  @override
  Stream<LiveComment> commentStream(int roomId) async* {
    yield* _controller.stream.where((c) => c.roomId == roomId);
  }

  @override
  Stream<LiveComment> resumeCommentStream(
    int roomId, {
    DateTime? after,
  }) async* {
    for (final comment in _comments.where(
      (comment) =>
          comment.roomId == roomId &&
          (after == null || !comment.timestamp.isBefore(after)),
    )) {
      yield comment;
    }
    yield* commentStream(roomId);
  }

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    _comments.add(comment);
    _controller.add(comment);
  }

  @override
  Future<void> setPinned(int roomId, String commentId, bool pinned) async {
    final index = _comments.indexWhere((c) => c.id == commentId);
    if (index != -1) {
      _comments[index] = _comments[index].copyWith(isPinned: pinned);
      _controller.add(_comments[index]);
    }
  }

  @override
  Future<void> deleteComment(int roomId, String commentId) async {
    _comments.removeWhere((c) => c.id == commentId);
  }

  @override
  Future<void> muteUser(int roomId, String userId, {String? reason}) async {
    _mutedUsers.putIfAbsent(roomId, () => []);
    _mutedUsers[roomId]!.add(
      MutedUser(
        userId: userId,
        mutedBy: 'mock-moderator',
        mutedAt: DateTime.now(),
        reason: reason,
      ),
    );
  }

  @override
  Future<void> unmuteUser(int roomId, String userId) async {
    _mutedUsers[roomId]?.removeWhere((m) => m.userId == userId);
  }

  @override
  Future<void> blockUser(String userId) async {}

  @override
  Future<void> unblockUser(String userId) async {}

  @override
  Future<List<MutedUser>> getMutedUsers(int roomId) async =>
      _mutedUsers[roomId] ?? [];

  @override
  Future<List<BlockedUser>> getBlockedUsers() async => const [];

  @override
  Future<void> setChatMode(int roomId, ChatMode mode) async {
    _chatModes[roomId] = mode;
  }

  @override
  Future<ChatMode> getChatMode(int roomId) async =>
      _chatModes[roomId] ?? ChatMode.normal;

  void dispose() {
    _controller.close();
  }
}
