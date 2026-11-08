import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/live/share_data.dart';
import 'package:ecocast/features/live/share_provider.dart';
import 'package:ecocast/repositories/share_repository.dart';

class _AnalyticsUnavailableRepository implements ShareRepository {
  @override
  Future<String> getShareLink(int roomId) async =>
      'https://ecocast.vercel.app/live-room/$roomId';

  @override
  Future<String> getInviteCode(int roomId) async =>
      throw StateError('Invite code service unavailable');

  @override
  Future<ShareStats> getShareStats(int roomId) async =>
      throw StateError('Share analytics unavailable');

  @override
  Future<List<ShareEvent>> getRecentShares(int roomId) async =>
      throw StateError('Recent shares unavailable');

  @override
  Future<void> recordShare(int roomId, SharePlatform platform) async {}

  @override
  Future<String> getPlatformLink(
    SharePlatform platform,
    int roomId,
    String roomTitle,
  ) => getShareLink(roomId);
}

void main() {
  test('live-room link remains shareable if optional services fail', () async {
    final container = ProviderContainer(
      overrides: [
        shareRepositoryProvider.overrideWithValue(
          _AnalyticsUnavailableRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(shareProvider.notifier).loadData(91);

    final state = container.read(shareProvider);
    expect(state.isLoading, isFalse);
    expect(state.errorMessage, isNull);
    expect(state.shareLink, 'https://ecocast.vercel.app/live-room/91');
    expect(state.recentShares, isEmpty);
    expect(state.stats, isNull);
  });
}
