import '../core/share/content_key.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../features/live/share_data.dart';

abstract class ShareRepository {
  Future<String> getShareLink(int roomId);
  Future<ShareStats> getShareStats(int roomId);
  Future<List<ShareEvent>> getRecentShares(int roomId);
  Future<void> recordShare(int roomId, SharePlatform platform);
  Future<String> getPlatformLink(SharePlatform platform, int roomId, String roomTitle);
  Future<String> getInviteCode(int roomId);
}

/// Production share repository. Share events are persisted in Supabase so
/// counts and recent shares are room-scoped and shared across clients.
class SupabaseShareRepository implements ShareRepository {
  SupabaseShareRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<String?> _roomUuid(int publicId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  @override
  Future<String> getShareLink(int roomId) async {
    final room = await _client
        .from('live_audio_rooms')
        .select('"Id","PublicId","Status"')
        .eq('PublicId', roomId)
        .maybeSingle();
    if (room == null || room['Status'] != 'live') {
      throw StateError('This live room is no longer active.');
    }
    final publicId = (room['PublicId'] as num).toInt();
    ContentKey.remember('live-room', publicId, room['Id']);
    final key = ContentKey.forId('live-room', publicId.toString());
    return 'https://ecocast.vercel.app/live-room/$key';
  }

  @override
  Future<ShareStats> getShareStats(int roomId) async {
    final uuid = await _roomUuid(roomId);
    if (uuid == null) return const ShareStats();
    final rows = await _client
        .from('live_room_shares')
        .select('platform,created_at')
        .eq('room_id', uuid)
        .order('created_at', ascending: false);
    final breakdown = <SharePlatform, int>{};
    for (final row in rows) {
      final platform = _platformFrom(row['platform'] as String?);
      if (platform != null) breakdown[platform] = (breakdown[platform] ?? 0) + 1;
    }
    SharePlatform? top;
    if (breakdown.isNotEmpty) {
      top = breakdown.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    }
    return ShareStats(
      totalShares: rows.length,
      totalClicks: 0,
      conversionRate: 0,
      topPlatform: top,
      breakdown: breakdown,
    );
  }

  @override
  Future<List<ShareEvent>> getRecentShares(int roomId) async {
    final uuid = await _roomUuid(roomId);
    if (uuid == null) return const [];
    final room = await _client
        .from('live_audio_rooms')
        .select('"Title"')
        .eq('"Id"', uuid)
        .maybeSingle();
    final title = room?['Title'] as String? ?? '';
    final rows = await _client
        .from('live_room_shares')
        .select('platform,created_at')
        .eq('room_id', uuid)
        .order('created_at', ascending: false)
        .limit(20);
    return rows.map((row) {
      return ShareEvent(
        platform: _platformFrom(row['platform'] as String?) ?? SharePlatform.copyLink,
        sharedAt: DateTime.tryParse(row['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        roomTitle: title,
      );
    }).toList();
  }

  @override
  Future<void> recordShare(int roomId, SharePlatform platform) async {
    final uuid = await _roomUuid(roomId);
    final user = _client.auth.currentUser;
    if (uuid == null || user == null) return;
    await _client.from('live_room_shares').insert({
      'room_id': uuid,
      'user_id': user.id,
      'platform': platform.name,
    });
  }

  @override
  Future<String> getPlatformLink(
    SharePlatform platform,
    int roomId,
    String roomTitle,
  ) async {
    final link = await getShareLink(roomId);
    final encoded = Uri.encodeComponent(link);
    final title = Uri.encodeComponent('Join $roomTitle on EcoCast');
    return switch (platform) {
      SharePlatform.whatsapp => 'https://wa.me/?text=$title%20$encoded',
      SharePlatform.whatsappBusiness => link,
      SharePlatform.facebook => 'https://www.facebook.com/sharer/sharer.php?u=$encoded',
      SharePlatform.x => 'https://x.com/intent/post?text=$title&url=$encoded',
      SharePlatform.telegram => 'https://t.me/share/url?url=$encoded&text=$title',
      SharePlatform.instagram => link,
      SharePlatform.inviteFriends => link,
      SharePlatform.nativeShare => link,
      SharePlatform.copyLink => link,
      SharePlatform.qrCode => link,
    };
  }

  @override
  Future<String> getInviteCode(int roomId) async => 'ECO-$roomId';

  static SharePlatform? _platformFrom(String? value) {
    for (final platform in SharePlatform.values) {
      if (platform.name == value) return platform;
    }
    return null;
  }
}

final shareRepositoryProvider = Provider<ShareRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) throw StateError('ShareRepository requires Supabase.');
  return SupabaseShareRepository(client: client);
});
