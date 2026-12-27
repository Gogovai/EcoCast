/// Extended Share Repository for all content types.
library;

import '../core/share/content_key.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/share/share.dart';

/// Extended share repository interface supporting all content types.
abstract class UniversalShareRepository {
  /// Get or generate a share link for any content type.
  Future<String> getShareLink(ShareContent content);

  /// Get share statistics for content.
  Future<ShareStats> getShareStats(ShareContent content);

  /// Get recent share events for content.
  Future<List<ShareEvent>> getRecentShares(ShareContent content);

  /// Record a share event.
  Future<void> recordShare(ShareContent content, SharePlatform platform);

  /// Get platform-specific share link.
  Future<String> getPlatformLink(
    SharePlatform platform,
    ShareContent content,
  );

  /// Get QR code data for content.
  Future<String> getQrCodeData(ShareContent content);
}

/// Supabase implementation of the universal share repository.
class SupabaseUniversalShareRepository implements UniversalShareRepository {
  SupabaseUniversalShareRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<String> getShareLink(ShareContent content) async {
    // For live rooms, use existing logic
    if (content.type == ShareContentType.liveRoom) {
      return _getLiveRoomShareLink(content.id);
    }
    // For other content types, generate canonical URL
    await prepareShareKey(content);
    return generateShareUrl(content);
  }

  Future<String> _getLiveRoomShareLink(String roomId) async {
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
  Future<ShareStats> getShareStats(ShareContent content) async {
    // For live rooms, use existing logic
    if (content.type == ShareContentType.liveRoom) {
      return _getLiveRoomShareStats(content.id);
    }
    // For other types, query the universal shares table
    return _getUniversalShareStats(content);
  }

  Future<ShareStats> _getLiveRoomShareStats(String roomId) async {
    final uuid = await _getRoomUuid(roomId);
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

  Future<ShareStats> _getUniversalShareStats(ShareContent content) async {
    final contentType = content.type.name;
    final contentId = content.id;
    final rows = await _client
        .from('content_shares')
        .select('platform,created_at')
        .eq('content_type', contentType)
        .eq('content_id', contentId)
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
  Future<List<ShareEvent>> getRecentShares(ShareContent content) async {
    if (content.type == ShareContentType.liveRoom) {
      return _getLiveRoomRecentShares(content.id);
    }
    return _getUniversalRecentShares(content);
  }

  Future<List<ShareEvent>> _getLiveRoomRecentShares(String roomId) async {
    final uuid = await _getRoomUuid(roomId);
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

  Future<List<ShareEvent>> _getUniversalRecentShares(ShareContent content) async {
    final contentType = content.type.name;
    final contentId = content.id;
    final rows = await _client
        .from('content_shares')
        .select('platform,created_at')
        .eq('content_type', contentType)
        .eq('content_id', contentId)
        .order('created_at', ascending: false)
        .limit(20);
    return rows.map((row) {
      return ShareEvent(
        platform: _platformFrom(row['platform'] as String?) ?? SharePlatform.copyLink,
        sharedAt: DateTime.tryParse(row['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        roomTitle: content.title,
      );
    }).toList();
  }

  @override
  Future<void> recordShare(ShareContent content, SharePlatform platform) async {
    final contentType = content.type.name;
    final contentId = content.id;
    final user = _client.auth.currentUser;
    if (user == null) return;

    if (content.type == ShareContentType.liveRoom) {
      final uuid = await _getRoomUuid(content.id);
      if (uuid == null) return;
      await _client.from('live_room_shares').insert({
        'room_id': uuid,
        'user_id': user.id,
        'platform': platform.name,
      });
    } else {
      await _client.from('content_shares').insert({
        'content_type': contentType,
        'content_id': contentId,
        'user_id': user.id,
        'platform': platform.name,
      });
    }
  }

  @override
  Future<String> getPlatformLink(SharePlatform platform, ShareContent content) async {
    final link = await getShareLink(content);
    final encoded = Uri.encodeComponent(link);
    final title = Uri.encodeComponent('Join ${content.title} on EcoCast');
    return switch (platform) {
      SharePlatform.whatsApp => 'https://wa.me/?text=$title%20$encoded',
      SharePlatform.facebook => 'https://www.facebook.com/sharer/sharer.php?u=$encoded',
      SharePlatform.x => 'https://twitter.com/intent/tweet?text=$title&url=$encoded',
      SharePlatform.telegram => 'https://t.me/share/url?url=$encoded&text=$title',
      SharePlatform.instagram => link,
      SharePlatform.linkedIn => 'https://www.linkedin.com/sharing/share-offsite/?url=$encoded',
      SharePlatform.sms => 'sms:?body=$title%20$encoded',
      SharePlatform.email => 'mailto:?subject=$title&body=$encoded',
      SharePlatform.nativeShare => link,
      SharePlatform.qrCode => link,
      _ => link,
    };
  }

  @override
  Future<String> getQrCodeData(ShareContent content) async {
    return getShareLink(content);
  }

  Future<String?> _getRoomUuid(String publicId) async {
    final row = await _client
        .from('live_audio_rooms')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    return row?['Id'] as String?;
  }

  static SharePlatform? _platformFrom(String? value) {
    if (value == null) return null;
    for (final platform in SharePlatform.values) {
      if (platform.name == value) return platform;
    }
    return null;
  }
}

final universalShareRepositoryProvider = Provider<UniversalShareRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) {
    throw StateError('UniversalShareRepository requires Supabase.');
  }
  return SupabaseUniversalShareRepository(client: client);
});