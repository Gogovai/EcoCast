import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/theme/app_colors.dart';
import '../core/utils/db_parse.dart';
import '../features/creator/creator_data.dart';
import '../features/creator/creator_verification_data.dart';
import '../features/home/home_data.dart';
import '../features/profile/profile_data.dart';

/// Abstract interface for creator profile and creator-center data.
abstract class CreatorRepository {
  /// Get the signed-in creator profile.
  Future<Creator> getProfile();

  /// Update the creator's profile.
  Future<void> updateProfile(Creator creator);

  /// Get profile bio.
  String getBio();

  /// Whether the signed-in user is a creator (`users.role`, authoritative).
  Future<bool> isCreator();

  /// Get profile stats.
  Future<Map<String, String>> getStats();

  /// Get activity feed.
  Future<List<ProfileActivity>> getActivity();

  /// Whether the creator is verified.
  bool isVerified();

  // ── Creator Center ──────────────────────────────────────────────────

  /// Benefits of becoming a creator.
  Future<List<CreatorBenefit>> getBenefits();

  /// Requirements for becoming a creator.
  Future<List<String>> getRequirements();

  /// Available creator categories.
  Future<List<String>> getCreatorCategories();

  /// Verification steps.
  Future<List<String>> getVerificationSteps();

  /// Economy stats.
  Future<List<EconomyStat>> getEconomyStats();

  /// Earnings breakdown.
  Future<List<EarningsRow>> getEarningsRows();

  /// Total earnings.
  String getEarningsTotal();

  // ── Creator Verification ─────────────────────────────────────────────

  /// Verification level tiers (Normal / Verified / Premium Verified).
  Future<List<VerificationLevel>> getVerificationLevels();

  /// Verification checklist progress.
  Future<List<VerificationStep>> getVerificationProgress();

  /// Document slots for the verification upload.
  Future<List<DocumentSlot>> getDocumentSlots();

  /// Benefits of getting verified.
  Future<List<VerificationBenefit>> getVerificationBenefits();

  /// Creator-level ladder (New Voice → Icon).
  Future<List<CreatorTier>> getCreatorTiers();

  /// The mock creator's current level on the ladder.
  int getCurrentTierLevel();

  /// The mock creator's current XP toward the next level.
  double getCurrentXp();

  // ── Creator Activation ────────────────────────────────────────────────

  /// Activates the signed-in user as a Creator.
  ///
  /// Creates the `creator_profile`, assigns the Creator role and unlocks the
  /// creator features (Studio, Live Streaming, Podcast upload, Wallet,
  /// Analytics). Returns `true` on success.
  Future<bool> activateCreator();
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation.
///
/// Reads the creator profile from the `users` / `profiles` /
/// `creator_profiles` tables and performs creator activation via the
/// `become_creator` RPC. Static Creator-Center content (benefits,
/// requirements, categories, verification, economy, earnings) is
/// presentation copy with no backing table — it stays on the mock constants.
class SupabaseCreatorRepository implements CreatorRepository {
  SupabaseCreatorRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Cached verified flag (the interface exposes a sync getter).
  bool _isVerified = false;

  /// Cached profile bio, populated by [_loadCreator] (the interface exposes
  /// a sync getter for it).
  String _bio = '';

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('CreatorRepository requires a signed-in user.');
    }
    return user.id;
  }

  /// Maps the DB user/profile row onto the UI [Creator] model.
  ///
  /// Real identity first — the demo creator is never surfaced: when the DB
  /// has no name, the account's own username / email local-part is used, and
  /// an unset avatar stays empty (the UI renders a neutral placeholder).
  Future<Creator> _loadCreator() async {
    final userId = _userId;
    final authUser = _client.auth.currentUser;
    final user = await _client
        .from('users')
        .select('id,full_name,username,avatar_url,role')
        .eq('id', userId)
        .maybeSingle();
    final profile = await _client
        .from('profiles')
        .select('display_name,username,bio,avatar_url')
        .eq('id', userId)
        .maybeSingle();
    final creatorProfile = await _client
        .from('creator_profiles')
        .select('is_verified,categories')
        .eq('user_id', userId)
        .maybeSingle();

    _isVerified = creatorProfile?['is_verified'] as bool? ?? false;
    _bio = (profile?['bio'] as String?) ?? '';

    // Real follower / podcast counts from the backend; 0 while unavailable.
    var followers = '0';
    var podcasts = 0;
    try {
      final stats = await getStats();
      final formatted = stats['followers'] ?? '';
      followers = formatted.isNotEmpty ? formatted : '0';
      podcasts = int.tryParse(stats['episodes'] ?? '') ?? 0;
    } catch (_) {}

    final dbAvatar =
        (user?['avatar_url'] as String?) ??
        (profile?['avatar_url'] as String?) ??
        '';

    final fullName = (user?['full_name'] as String?) ?? '';
    final displayName = (profile?['display_name'] as String?) ?? '';
    final dbUsername =
        (user?['username'] as String?) ??
        (profile?['username'] as String?) ??
        '';

    final emailLocal = (authUser?.email ?? '').split('@').first;
    final fallbackName = dbUsername.isNotEmpty ? dbUsername : emailLocal;
    final name = fullName.isNotEmpty
        ? fullName
        : (displayName.isNotEmpty ? displayName : fallbackName);
    final username = dbUsername.isNotEmpty
        ? dbUsername
        : (emailLocal.isNotEmpty ? emailLocal : 'user');
    final handle = username.startsWith('@') ? username : '@$username';

    final categories = (creatorProfile?['categories'] as List?) ?? [];
    final category = categories.isNotEmpty ? categories.first as String : '';

    return Creator(
      // The model's id is an int with no DB equivalent for a user UUID; it is
      // only carried through the UI and never used to fetch or navigate.
      id: 0,
      name: name.isEmpty ? handle : name,
      handle: handle,
      avatar: dbAvatar,
      followers: followers,
      category: category,
      verified: _isVerified,
      podcasts: podcasts,
    );
  }

  @override
  Future<Creator> getProfile() => _loadCreator();

  @override
  Future<void> updateProfile(Creator creator) async {
    final name = creator.name;
    final username = creator.handle.replaceFirst('@', '');
    await _client.from('profiles').upsert({
      'id': _userId,
      'display_name': name,
      'username': username,
    });
    await _client
        .from('users')
        .update({'full_name': name, 'username': username})
        .eq('id', _userId);
  }

  @override
  String getBio() => _bio;

  /// Reads the authoritative role from `users.role` (never user-editable).
  @override
  Future<bool> isCreator() async {
    final row = await _client
        .from('users')
        .select('role')
        .eq('id', _userId)
        .maybeSingle();
    return row?['role'] == 'creator';
  }

  /// Backend-driven profile stats via the `get_profile_stats` RPC.
  @override
  Future<Map<String, String>> getStats() async {
    final row = await _client.rpc(
      'get_profile_stats',
      params: {'p_user_id': _userId},
    );
    final map = (row as Map?) ?? const {};
    int numOrZero(Object? value) => (value as num?)?.toInt() ?? 0;
    return {
      'followers': _formatCount(numOrZero(map['followers'])),
      'following': _formatCount(numOrZero(map['following'])),
      'episodes': '${numOrZero(map['episodes_published'])}',
      'plays': _formatCount(numOrZero(map['plays'])),
    };
  }

  /// Backend-driven activity feed from the user's notifications.
  @override
  Future<List<ProfileActivity>> getActivity() async {
    final rows = await _client
        .from('notifications')
        .select('type,body,avatar,created_at')
        .eq('user_id', _userId)
        .eq('is_archived', false)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(_activityFromRow).toList();
  }

  static ProfileActivity _activityFromRow(Map<String, dynamic> row) {
    final type = row['type'] as String? ?? 'system';
    final (icon, color) = switch (type) {
      'follow' => (Icons.person_add_rounded, AppColors.eco),
      'like' || 'reaction' => (Icons.favorite_rounded, AppColors.coral),
      'comment' ||
      'reply' ||
      'mention' => (Icons.comment_rounded, AppColors.indigo),
      'gift' || 'tip' => (Icons.card_giftcard_rounded, AppColors.amber),
      'live' => (Icons.radio_button_checked_rounded, AppColors.coral),
      'withdrawal' => (Icons.account_balance_wallet_rounded, AppColors.sky),
      'verified' ||
      'verification' => (Icons.verified_rounded, AppColors.indigo),
      _ => (Icons.trending_up_rounded, AppColors.eco),
    };
    return ProfileActivity(
      icon: icon,
      iconColor: color,
      text: row['body'] as String? ?? '',
      time: _relativeTime(dbDateTime(row['created_at'])),
    );
  }

  static String _relativeTime(DateTime? date) {
    if (date == null) return '';
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    if (diff.inDays < 365) return '${(diff.inDays / 7).round()}w';
    return '${(diff.inDays / 365).round()}y';
  }

  static String _formatCount(int count) {
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '$count';
  }

  @override
  bool isVerified() => _isVerified;

  @override
  Future<List<CreatorBenefit>> getBenefits() async => const [
    CreatorBenefit(icon: Icons.attach_money_rounded, color: AppColors.eco, title: 'Earn on every listen', subtitle: 'Gifts, tips & paid follows'),
    CreatorBenefit(icon: Icons.sensors_rounded, color: AppColors.coral, title: 'Go live anytime', subtitle: 'Host rooms with thousands'),
    CreatorBenefit(icon: Icons.insights_rounded, color: AppColors.indigo, title: 'Deep analytics', subtitle: 'Know what your audience loves'),
    CreatorBenefit(icon: Icons.groups_rounded, color: AppColors.amber, title: 'Grow a community', subtitle: 'Followers turn into fans'),
  ];

  @override
  Future<List<String>> getRequirements() async => const [
    'A verified email address',
    'Public profile & profile photo',
    '18+ and a valid payout account',
    'At least one published episode or live stream',
  ];

  @override
  Future<List<String>> getCreatorCategories() async => const [
    'Technology',
    'Business',
    'Health',
    'Comedy',
    'Science',
    'Finance',
    'Music',
    'Education',
  ];

  @override
  Future<List<String>> getVerificationSteps() async => const [
    'Government-issued ID',
    'Selfie match check',
    'Review within 48 hours',
    'Verified badge on your profile',
  ];

  @override
  Future<List<EconomyStat>> getEconomyStats() async => const [
    EconomyStat(value: '\$2.4M', label: 'Paid to creators'),
    EconomyStat(value: '48h', label: 'Payout speed'),
    EconomyStat(value: '0%', label: 'Platform fee on tips'),
  ];

  @override
  Future<List<EarningsRow>> getEarningsRows() async => const [
    EarningsRow(icon: Icons.card_giftcard_rounded, color: AppColors.gold, label: 'Gifts & tips', value: '\$412.00', percent: 0.42),
    EarningsRow(icon: Icons.favorite_rounded, color: AppColors.rose, label: 'Paid follows', value: '\$268.00', percent: 0.27),
    EarningsRow(icon: Icons.radio_rounded, color: AppColors.coral, label: 'Live rooms', value: '\$196.00', percent: 0.20),
    EarningsRow(icon: Icons.mic_rounded, color: AppColors.indigo, label: 'Ad revenue', value: '\$108.00', percent: 0.11),
  ];

  @override
  String getEarningsTotal() => '\$984.00';

  @override
  Future<List<VerificationLevel>> getVerificationLevels() async => [
    VerificationLevel(kind: CreatorLevel.normal, title: 'Normal', tagline: 'Just getting started', icon: Icons.person_outline_rounded, color: AppColors.textTertiary, priceLabel: 'Free', hasBadge: false, highlights: ['Standard profile', 'Basic analytics', 'Standard payout limits']),
    VerificationLevel(kind: CreatorLevel.verified, title: 'Verified', tagline: 'Blue badge & trust', icon: Icons.verified_rounded, color: AppColors.sky, priceLabel: 'Free', hasBadge: true, highlights: ['Blue badge on your profile', 'Higher visibility in feeds', 'Priority support']),
    VerificationLevel(kind: CreatorLevel.premium, title: 'Premium Verified', tagline: 'Everything, elevated', icon: Icons.workspace_premium_rounded, color: AppColors.gold, priceLabel: '\$4.99/mo', hasBadge: true, highlights: ['Premium badge + glow', '2× payout limits & lower fees', 'Early access to new features']),
  ];

  @override
  Future<List<VerificationStep>> getVerificationProgress() async => const [
    VerificationStep(title: 'Documents uploaded', subtitle: 'Government ID + proof of address', icon: Icons.description_rounded, color: AppColors.indigo, done: true),
    VerificationStep(title: 'Identity check', subtitle: 'Selfie match · takes ~2 minutes', icon: Icons.face_retouching_natural_rounded, color: AppColors.sky, done: true),
    VerificationStep(title: 'Human review', subtitle: 'Usually completed within 48 hours', icon: Icons.hourglass_top_rounded, color: AppColors.amber, done: false),
    VerificationStep(title: 'Badge goes live', subtitle: 'Your badge appears on your profile', icon: Icons.verified_rounded, color: AppColors.eco, done: false),
  ];

  @override
  Future<List<DocumentSlot>> getDocumentSlots() async => const [
    DocumentSlot(title: 'Government ID', subtitle: 'Passport or driver licence', icon: Icons.badge_rounded, color: AppColors.indigo, documentType: 'government_id', uploaded: true),
    DocumentSlot(title: 'Proof of address', subtitle: 'Utility bill · last 3 months', icon: Icons.home_rounded, color: AppColors.sky, documentType: 'proof_of_address', uploaded: false),
  ];

  @override
  Future<List<VerificationBenefit>> getVerificationBenefits() async => const [
    VerificationBenefit(icon: Icons.verified_rounded, color: AppColors.sky, title: 'Blue badge', subtitle: 'An instantly recognizable checkmark on your profile.'),
    VerificationBenefit(icon: Icons.visibility_rounded, color: AppColors.indigo, title: 'More visibility', subtitle: 'Ranked higher in search results and discovery feeds.'),
    VerificationBenefit(icon: Icons.trending_up_rounded, color: AppColors.eco, title: 'Better payouts', subtitle: 'Higher withdrawal limits and lower platform fees.'),
    VerificationBenefit(icon: Icons.support_agent_rounded, color: AppColors.amber, title: 'Priority support', subtitle: 'Faster human help whenever you need it.'),
  ];

  @override
  Future<List<CreatorTier>> getCreatorTiers() async => const [
    CreatorTier(level: 1, name: 'New Voice', minXp: 0),
    CreatorTier(level: 2, name: 'Rising', minXp: 500),
    CreatorTier(level: 3, name: 'Established', minXp: 1500),
    CreatorTier(level: 4, name: 'Star', minXp: 4000),
    CreatorTier(level: 5, name: 'Icon', minXp: 10000),
  ];

  @override
  int getCurrentTierLevel() => 3;

  @override
  double getCurrentXp() => 2450;

  @override
  Future<bool> activateCreator() async {
    // `become_creator` returns a jsonb object — any non-null response is
    // success; errors surface as thrown [PostgrestException]s.
    final result = await _client.rpc('become_creator');
    if (result == null) return false;

    // Trust but verify: re-read `users.role` and only report success when
    // the promotion actually persisted. This guards against pre-migration
    // databases still running the old RPC that silently no-oped when the
    // user's `users` row was missing.
    return await isCreator();
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final creatorRepositoryProvider = Provider<CreatorRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client == null) {
    throw StateError(
      'CreatorRepository requires Supabase. Ensure Supabase.init() completed.',
    );
  }
  return SupabaseCreatorRepository(client: client);
});
