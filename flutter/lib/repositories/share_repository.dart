import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/live/share_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Share repository — abstract interface + mock implementation.
//
// Ready for real share APIs (share_plus, url_launcher). Mock data
// simulates the share stats and platform links.
// ═══════════════════════════════════════════════════════════════════

abstract class ShareRepository {
  /// Get the shareable link for a room.
  Future<String> getShareLink(int roomId);

  /// Get share statistics for the room.
  Future<ShareStats> getShareStats(int roomId);

  /// Get recent share events.
  Future<List<ShareEvent>> getRecentShares(int roomId);

  /// Record a share event.
  Future<void> recordShare(int roomId, SharePlatform platform);

  /// Get the deep link URL for a platform.
  Future<String> getPlatformLink(SharePlatform platform, int roomId, String roomTitle);

  /// Get invite code for the room.
  Future<String> getInviteCode(int roomId);
}

/// Mock implementation.
class MockShareRepository implements ShareRepository {
  final Map<int, ShareStats> _stats = {};

  @override
  Future<String> getShareLink(int roomId) async {
    return 'https://ecocast.vercel.app/live-room/$roomId';
  }

  @override
  Future<ShareStats> getShareStats(int roomId) async {
    return _stats[roomId] ?? mockShareStats;
  }

  @override
  Future<List<ShareEvent>> getRecentShares(int roomId) async {
    return mockRecentShares;
  }

  @override
  Future<void> recordShare(int roomId, SharePlatform platform) async {
    final current = _stats[roomId] ?? mockShareStats;
    final breakdown = Map<SharePlatform, int>.from(current.breakdown);
    breakdown[platform] = (breakdown[platform] ?? 0) + 1;

    _stats[roomId] = ShareStats(
      totalShares: current.totalShares + 1,
      totalClicks: current.totalClicks,
      conversionRate: current.conversionRate,
      topPlatform: current.topPlatform,
      breakdown: breakdown,
    );
  }

  @override
  Future<String> getPlatformLink(
    SharePlatform platform,
    int roomId,
    String roomTitle,
  ) async {
    final link = await getShareLink(roomId);
    final encoded = Uri.encodeComponent(link);
    final title = Uri.encodeComponent('Join $roomTitle on EcoCast!');

    return switch (platform) {
      SharePlatform.whatsapp => 'https://wa.me/?text=$title%20$link',
      SharePlatform.facebook => 'https://www.facebook.com/sharer/sharer.php?u=$encoded',
      SharePlatform.x => 'https://twitter.com/intent/tweet?text=$title&url=$encoded',
      SharePlatform.telegram => 'https://t.me/share/url?url=$encoded&text=$title',
      SharePlatform.instagram => link, // Instagram doesn't support direct sharing URLs
      _ => link,
    };
  }

  @override
  Future<String> getInviteCode(int roomId) async {
    return 'ECO-$roomId-${DateTime.now().millisecondsSinceEpoch % 10000}';
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final shareRepositoryProvider = Provider<ShareRepository>((ref) {
  return MockShareRepository();
});
