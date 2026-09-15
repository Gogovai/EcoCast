import 'dart:async';

import 'package:ecocast/features/live/comments/comment_models.dart';
import 'package:ecocast/features/live/comments/comment_repository.dart';

/// Shared mock for widget tests that need live comment functionality.
class MockLiveCommentRepository implements LiveCommentRepository {
  final _controller = StreamController<LiveComment>.broadcast();

  @override
  Stream<LiveComment> commentStream(int roomId) => _controller.stream;

  @override
  Future<void> sendComment(int roomId, LiveComment comment) async {
    _controller.add(comment);
  }

  @override
  Future<void> setPinned(int roomId, String commentId, bool pinned) async {}

  @override
  Future<void> deleteComment(int roomId, String commentId) async {}

  @override
  Future<void> muteUser(int roomId, String userId, {String? reason}) async {}

  @override
  Future<void> unmuteUser(int roomId, String userId) async {}

  @override
  Future<void> blockUser(String userId) async {}

  @override
  Future<void> unblockUser(String userId) async {}

  @override
  Future<List<MutedUser>> getMutedUsers(int roomId) async => [];

  @override
  Future<List<BlockedUser>> getBlockedUsers() async => [];

  @override
  Future<void> setChatMode(int roomId, ChatMode mode) async {}

  @override
  Future<ChatMode> getChatMode(int roomId) async => ChatMode.normal;

  void dispose() {
    _controller.close();
  }
}
