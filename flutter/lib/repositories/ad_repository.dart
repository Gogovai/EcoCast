/// Ad Marketplace repository â€” dynamic ad insertion.
///
/// Abstract interface with two implementations:
///   - MockAdRepository â€” in-memory demo state (demo / widget tests).
///   - SupabaseAdRepository -- reads the ads, ad_placements, and
///     ad_impressions tables with the RLS policies defined in
///     20260920000002_add_ad_marketplace.sql.

library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

// ======================================================================
// Models
// ======================================================================

class Ad {
  const Ad({
    required this.id,
    required this.advertiserId,
    required this.title,
    this.body,
    required this.audioUrl,
    this.imageUrl,
    this.targetUrl,
    required this.durationSeconds,
    this.impressionLimit,
    this.impressionsCount = 0,
    this.clicksCount = 0,
    this.status = 'active',
    this.category,
    this.regions = const [],
    required this.startDate,
    this.endDate,
    this.budgetCoins = 0,
    this.spentCoins = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String advertiserId;
  final String title;
  final String? body;
  final String audioUrl;
  final String? imageUrl;
  final String? targetUrl;
  final int durationSeconds;
  final int? impressionLimit;
  final int impressionsCount;
  final int clicksCount;
  final String status;
  final String? category;
  final List<String> regions;
  final DateTime startDate;
  final DateTime? endDate;
  final int budgetCoins;
  final int spentCoins;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Ad.fromJson(Map<String, dynamic> json) => Ad(
        id: json['id'] as String,
        advertiserId: json['advertiser_id'] as String,
        title: json['title'] as String,
        body: json['body'] as String?,
        audioUrl: json['audio_url'] as String,
        imageUrl: json['image_url'] as String?,
        targetUrl: json['target_url'] as String?,
        durationSeconds: (json['duration_seconds'] as num).toInt(),
        impressionLimit: (json['impression_limit'] as num?)?.toInt(),
        impressionsCount: (json['impressions_count'] as num?)?.toInt() ?? 0,
        clicksCount: (json['clicks_count'] as num?)?.toInt() ?? 0,
        status: json['status'] as String? ?? 'active',
        category: json['category'] as String?,
        regions: (json['regions'] as List<dynamic>?)?.cast<String>() ?? const [],
        startDate: DateTime.parse(json['start_date'] as String),
        endDate: json['end_date'] != null
            ? DateTime.parse(json['end_date'] as String)
            : null,
        budgetCoins: (json['budget_coins'] as num?)?.toInt() ?? 0,
        spentCoins: (json['spent_coins'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );
}

class AdPlacement {
  const AdPlacement({
    required this.id,
    required this.adId,
    this.episodeId,
    this.podcastId,
    this.position = 'pre-roll',
    required this.insertedAt,
  });

  final String id;
  final String adId;
  final String? episodeId;
  final String? podcastId;
  final String position;
  final DateTime insertedAt;

  factory AdPlacement.fromJson(Map<String, dynamic> json) => AdPlacement(
        id: json['id'] as String,
        adId: json['ad_id'] as String,
        episodeId: json['episode_id'] as String?,
        podcastId: json['podcast_id'] as String?,
        position: json['position'] as String? ?? 'pre-roll',
        insertedAt: DateTime.parse(json['inserted_at'] as String),
      );
}

class AdImpression {
  const AdImpression({
    required this.id,
    required this.adId,
    this.userId,
    this.episodeId,
    required this.impressionType,
    required this.createdAt,
  });

  final String id;
  final String adId;
  final String? userId;
  final String? episodeId;
  final String impressionType;
  final DateTime createdAt;

  factory AdImpression.fromJson(Map<String, dynamic> json) => AdImpression(
        id: json['id'] as String,
        adId: json['ad_id'] as String,
        userId: json['user_id'] as String?,
        episodeId: json['episode_id'] as String?,
        impressionType: json['impression_type'] as String? ?? 'impression',
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

class AdStats {
  const AdStats({
    required this.adId,
    required this.impressions,
    required this.clicks,
    required this.ctr,
    required this.completes,
    required this.completeRate,
    required this.spentCoins,
    required this.budgetCoins,
  });

  final String adId;
  final int impressions;
  final int clicks;
  final double ctr;
  final int completes;
  final double completeRate;
  final int spentCoins;
  final int budgetCoins;
}

// ======================================================================
// Abstract interface
// ======================================================================

abstract class AdRepository {
  /// Returns active ads placed in a specific episode (via d_placements).
  Future<List<Ad>> getAdsForEpisode(String episodeId);

  /// Records an impression, click, or complete event for an ad.
  Future<void> recordImpression(String adId, String? episodeId, String type);

  /// All ads owned by the signed-in advertiser.
  Future<List<Ad>> getMyAds();

  /// Creates a new ad campaign.
  Future<Ad> createAd({
    required String title,
    String? body,
    required String audioUrl,
    String? imageUrl,
    String? targetUrl,
    required int durationSeconds,
    int? impressionLimit,
    String? category,
    List<String>? regions,
    DateTime? startDate,
    DateTime? endDate,
    int budgetCoins = 0,
  });

  /// Updates fields on an existing ad.
  Future<void> updateAd(
    String adId, {
    String? title,
    String? body,
    String? audioUrl,
    String? imageUrl,
    String? targetUrl,
    int? durationSeconds,
    int? impressionLimit,
    String? status,
    String? category,
    List<String>? regions,
    DateTime? endDate,
    int? budgetCoins,
  });

  /// Pauses an active ad.
  Future<void> pauseAd(String adId);

  /// Resumes a paused ad.
  Future<void> resumeAd(String adId);

  /// Aggregate stats for a single ad campaign.
  Future<AdStats> getAdStats(String adId);
}

// ======================================================================
// Mock implementation
// ======================================================================

// ======================================================================
// Supabase implementation
// ======================================================================

class SupabaseAdRepository implements AdRepository {
  SupabaseAdRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('AdRepository methods require a signed-in user.');
    }
    return user.id;
  }

  static const List<String> _adColumns = [
    'id',
    'advertiser_id',
    'title',
    'body',
    'audio_url',
    'image_url',
    'target_url',
    'duration_seconds',
    'impression_limit',
    'impressions_count',
    'clicks_count',
    'status',
    'category',
    'regions',
    'start_date',
    'end_date',
    'budget_coins',
    'spent_coins',
    'created_at',
    'updated_at',
  ];

  Ad _adFromRow(Map<String, dynamic> row) => Ad.fromJson(row);

  static final RegExp _episodeUuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}
    if (placementRows.isEmpty) return const [];
    final adIds =
        placementRows.map((r) => r['ad_id'] as String).toList();
    final rows = await _client
        .from('ads')
        .select(_adColumns.join(','))
        .inFilter('id', adIds)
        .eq('status', 'active')
        .lte('start_date', DateTime.now().toIso8601String());
    return rows.map(_adFromRow).toList();
  }

  @override
  Future<void> recordImpression(
    String adId,
    String? episodeId,
    String type,
  ) async {
    final episodeUuid = await _resolveEpisodeUuid(episodeId);
    await _client.from('ad_impressions').insert({
      'ad_id': adId,
      'user_id': _client.auth.currentUser?.id,
      'episode_id': episodeUuid,
      'impression_type': type,
    });
    final field = type == 'click' ? 'clicks_count' : 'impressions_count';
    final row = await _client
        .from('ads')
        .select(field)
        .eq('id', adId)
        .single();
    final current = (row[field] as num?)?.toInt() ?? 0;
    await _client
        .from('ads')
        .update({field: current + 1})
        .eq('id', adId);
  }

  @override
  Future<List<Ad>> getMyAds() async {
    final uid = _userId;
    final rows = await _client
        .from('ads')
        .select(_adColumns.join(','))
        .eq('advertiser_id', uid)
        .order('created_at', ascending: false);
    return rows.map(_adFromRow).toList();
  }

  @override
  Future<Ad> createAd({
    required String title,
    String? body,
    required String audioUrl,
    String? imageUrl,
    String? targetUrl,
    required int durationSeconds,
    int? impressionLimit,
    String? category,
    List<String>? regions,
    DateTime? startDate,
    DateTime? endDate,
    int budgetCoins = 0,
  }) async {
    final uid = _userId;
    final row = await _client
        .from('ads')
        .insert({
          'advertiser_id': uid,
          'title': title,
          'body': body,
          'audio_url': audioUrl,
          'image_url': imageUrl,
          'target_url': targetUrl,
          'duration_seconds': durationSeconds,
          'impression_limit': impressionLimit,
          'category': category,
          'regions': regions ?? [],
          'start_date': (startDate ?? DateTime.now()).toIso8601String(),
          'end_date': endDate?.toIso8601String(),
          'budget_coins': budgetCoins,
        })
        .select()
        .single();
    return _adFromRow(row);
  }

  @override
  Future<void> updateAd(
    String adId, {
    String? title,
    String? body,
    String? audioUrl,
    String? imageUrl,
    String? targetUrl,
    int? durationSeconds,
    int? impressionLimit,
    String? status,
    String? category,
    List<String>? regions,
    DateTime? endDate,
    int? budgetCoins,
  }) async {
    final updates = <String, dynamic>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (title != null) updates['title'] = title;
    if (body != null) updates['body'] = body;
    if (audioUrl != null) updates['audio_url'] = audioUrl;
    if (imageUrl != null) updates['image_url'] = imageUrl;
    if (targetUrl != null) updates['target_url'] = targetUrl;
    if (durationSeconds != null) {
      updates['duration_seconds'] = durationSeconds;
    }
    if (impressionLimit != null) {
      updates['impression_limit'] = impressionLimit;
    }
    if (status != null) updates['status'] = status;
    if (category != null) updates['category'] = category;
    if (regions != null) updates['regions'] = regions;
    if (endDate != null) {
      updates['end_date'] = endDate.toIso8601String();
    }
    if (budgetCoins != null) updates['budget_coins'] = budgetCoins;
    await _client.from('ads').update(updates).eq('id', adId);
  }

  @override
  Future<void> pauseAd(String adId) async =>
      updateAd(adId, status: 'paused');

  @override
  Future<void> resumeAd(String adId) async =>
      updateAd(adId, status: 'active');

  @override
  Future<AdStats> getAdStats(String adId) async {
    final rows = await _client
        .from('ad_impressions')
        .select('impression_type')
        .eq('ad_id', adId);
    int impressions = 0;
    int clicks = 0;
    int completes = 0;
    for (final row in rows) {
      final type = row['impression_type'] as String?;
      if (type == 'impression') impressions++;
      if (type == 'click') clicks++;
      if (type == 'complete') completes++;
    }
    final adRow = await _client
        .from('ads')
        .select('budget_coins,spent_coins')
        .eq('id', adId)
        .single();
    return AdStats(
      adId: adId,
      impressions: impressions,
      clicks: clicks,
      ctr: impressions > 0 ? clicks / impressions : 0,
      completes: completes,
      completeRate: impressions > 0 ? completes / impressions : 0,
      spentCoins: (adRow['spent_coins'] as num?)?.toInt() ?? 0,
      budgetCoins: (adRow['budget_coins'] as num?)?.toInt() ?? 0,
    );
  }
}

// ======================================================================
// Riverpod provider
// ======================================================================

final adRepositoryProvider = Provider<AdRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseAdRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
,
  );

  /// The player exposes the numeric public episode ID, while ad placement
  /// foreign keys reference episodes.Id (UUID). Accept either form and
  /// resolve public IDs before querying UUID-backed tables.
  Future<String?> _resolveEpisodeUuid(String? episodeId) async {
    final value = episodeId?.trim() ?? '';
    if (value.isEmpty) return null;
    if (_episodeUuidPattern.hasMatch(value)) return value;

    final publicId = int.tryParse(value);
    if (publicId == null || publicId <= 0) return null;

    final row = await _client
        .from('episodes')
        .select('"Id"')
        .eq('PublicId', publicId)
        .maybeSingle();
    final uuid = row?['Id'];
    return uuid is String && _episodeUuidPattern.hasMatch(uuid)
        ? uuid
        : null;
  }

  @override
  Future<List<Ad>> getAdsForEpisode(String episodeId) async {
    final episodeUuid = await _resolveEpisodeUuid(episodeId);
    if (episodeUuid == null) return const [];

    final placementRows = await _client
        .from('ad_placements')
        .select('ad_id')
        .eq('episode_id', episodeUuid);
    if (placementRows.isEmpty) return const [];
    final adIds =
        placementRows.map((r) => r['ad_id'] as String).toList();
    final rows = await _client
        .from('ads')
        .select(_adColumns.join(','))
        .inFilter('id', adIds)
        .eq('status', 'active')
        .lte('start_date', DateTime.now().toIso8601String());
    return rows.map(_adFromRow).toList();
  }

  @override
  Future<void> recordImpression(
    String adId,
    String? episodeId,
    String type,
  ) async {
    await _client.from('ad_impressions').insert({
      'ad_id': adId,
      'user_id': _client.auth.currentUser?.id,
      'episode_id': episodeId,
      'impression_type': type,
    });
    final field = type == 'click' ? 'clicks_count' : 'impressions_count';
    final row = await _client
        .from('ads')
        .select(field)
        .eq('id', adId)
        .single();
    final current = (row[field] as num?)?.toInt() ?? 0;
    await _client
        .from('ads')
        .update({field: current + 1})
        .eq('id', adId);
  }

  @override
  Future<List<Ad>> getMyAds() async {
    final uid = _userId;
    final rows = await _client
        .from('ads')
        .select(_adColumns.join(','))
        .eq('advertiser_id', uid)
        .order('created_at', ascending: false);
    return rows.map(_adFromRow).toList();
  }

  @override
  Future<Ad> createAd({
    required String title,
    String? body,
    required String audioUrl,
    String? imageUrl,
    String? targetUrl,
    required int durationSeconds,
    int? impressionLimit,
    String? category,
    List<String>? regions,
    DateTime? startDate,
    DateTime? endDate,
    int budgetCoins = 0,
  }) async {
    final uid = _userId;
    final row = await _client
        .from('ads')
        .insert({
          'advertiser_id': uid,
          'title': title,
          'body': body,
          'audio_url': audioUrl,
          'image_url': imageUrl,
          'target_url': targetUrl,
          'duration_seconds': durationSeconds,
          'impression_limit': impressionLimit,
          'category': category,
          'regions': regions ?? [],
          'start_date': (startDate ?? DateTime.now()).toIso8601String(),
          'end_date': endDate?.toIso8601String(),
          'budget_coins': budgetCoins,
        })
        .select()
        .single();
    return _adFromRow(row);
  }

  @override
  Future<void> updateAd(
    String adId, {
    String? title,
    String? body,
    String? audioUrl,
    String? imageUrl,
    String? targetUrl,
    int? durationSeconds,
    int? impressionLimit,
    String? status,
    String? category,
    List<String>? regions,
    DateTime? endDate,
    int? budgetCoins,
  }) async {
    final updates = <String, dynamic>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (title != null) updates['title'] = title;
    if (body != null) updates['body'] = body;
    if (audioUrl != null) updates['audio_url'] = audioUrl;
    if (imageUrl != null) updates['image_url'] = imageUrl;
    if (targetUrl != null) updates['target_url'] = targetUrl;
    if (durationSeconds != null) {
      updates['duration_seconds'] = durationSeconds;
    }
    if (impressionLimit != null) {
      updates['impression_limit'] = impressionLimit;
    }
    if (status != null) updates['status'] = status;
    if (category != null) updates['category'] = category;
    if (regions != null) updates['regions'] = regions;
    if (endDate != null) {
      updates['end_date'] = endDate.toIso8601String();
    }
    if (budgetCoins != null) updates['budget_coins'] = budgetCoins;
    await _client.from('ads').update(updates).eq('id', adId);
  }

  @override
  Future<void> pauseAd(String adId) async =>
      updateAd(adId, status: 'paused');

  @override
  Future<void> resumeAd(String adId) async =>
      updateAd(adId, status: 'active');

  @override
  Future<AdStats> getAdStats(String adId) async {
    final rows = await _client
        .from('ad_impressions')
        .select('impression_type')
        .eq('ad_id', adId);
    int impressions = 0;
    int clicks = 0;
    int completes = 0;
    for (final row in rows) {
      final type = row['impression_type'] as String?;
      if (type == 'impression') impressions++;
      if (type == 'click') clicks++;
      if (type == 'complete') completes++;
    }
    final adRow = await _client
        .from('ads')
        .select('budget_coins,spent_coins')
        .eq('id', adId)
        .single();
    return AdStats(
      adId: adId,
      impressions: impressions,
      clicks: clicks,
      ctr: impressions > 0 ? clicks / impressions : 0,
      completes: completes,
      completeRate: impressions > 0 ? completes / impressions : 0,
      spentCoins: (adRow['spent_coins'] as num?)?.toInt() ?? 0,
      budgetCoins: (adRow['budget_coins'] as num?)?.toInt() ?? 0,
    );
  }
}

// ======================================================================
// Riverpod provider
// ======================================================================

final adRepositoryProvider = Provider<AdRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseAdRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});
