import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';

/// User preferences persisted to Supabase (per-user `settings` row).
/// Every field maps 1:1 to a server column; defaults mirror the DDL.
class AppSettings {
  const AppSettings({
    // Account / privacy
    this.privateAccount = false,
    this.showActivity = true,
    this.showFollowers = true,
    this.showFollowing = true,
    this.allowMessages = true,
    this.hidePlaylists = false,
    this.hideEarnings = false,
    // Notifications
    this.pushEnabled = true,
    this.emailNotifications = true,
    this.marketingEmails = false,
    this.newEpisodeAlerts = true,
    this.newFollowerAlerts = true,
    this.commentAlerts = true,
    this.replyAlerts = true,
    this.mentionAlerts = true,
    this.liveAlerts = true,
    this.creatorUploadAlerts = true,
    this.transactionAlerts = true,
    this.withdrawalAlerts = true,
    this.verificationAlerts = true,
    this.weeklyDigest = false,
    this.systemAnnouncements = true,
    this.giftAlerts = false,
    // Downloads
    this.wifiOnly = true,
    this.autoDownload = false,
    this.deleteFinishedDownloads = false,
    this.downloadQuality = 'High',
    // Playback
    this.autoplay = true,
    this.crossfade = false,
    this.gaplessPlayback = false,
    this.rememberPosition = true,
    this.normalizeVolume = false,
    this.silenceTrimming = false,
    this.streamingQuality = 'Auto',
    this.wifiOnlyStreaming = false,
    this.playbackSpeed = '1.0×',
    this.skipForward = '15s',
    // Appearance
    this.accentColor = 'eco',
    this.dynamicColors = false,
    this.fontScale = '100%',
    this.reduceMotion = false,
    this.highContrast = false,
    this.compactMode = false,
    // Security
    this.appLockEnabled = false,
    this.biometricEnabled = false,
    // Accessibility
    this.largeText = false,
    this.screenReaderLabels = false,
    this.colorBlindMode = false,
    this.buttonScaling = '100%',
    this.language = 'English',
  });

  final bool privateAccount;
  final bool showActivity;
  final bool showFollowers;
  final bool showFollowing;
  final bool allowMessages;
  final bool hidePlaylists;
  final bool hideEarnings;

  final bool pushEnabled;
  final bool emailNotifications;
  final bool marketingEmails;
  final bool newEpisodeAlerts;
  final bool newFollowerAlerts;
  final bool commentAlerts;
  final bool replyAlerts;
  final bool mentionAlerts;
  final bool liveAlerts;
  final bool creatorUploadAlerts;
  final bool transactionAlerts;
  final bool withdrawalAlerts;
  final bool verificationAlerts;
  final bool weeklyDigest;
  final bool systemAnnouncements;
  final bool giftAlerts;

  final bool wifiOnly;
  final bool autoDownload;
  final bool deleteFinishedDownloads;
  final String downloadQuality;

  final bool autoplay;
  final bool crossfade;
  final bool gaplessPlayback;
  final bool rememberPosition;
  final bool normalizeVolume;
  final bool silenceTrimming;
  final String streamingQuality;
  final bool wifiOnlyStreaming;
  final String playbackSpeed;
  final String skipForward;

  final String accentColor;
  final bool dynamicColors;
  final String fontScale;
  final bool reduceMotion;
  final bool highContrast;
  final bool compactMode;

  final bool appLockEnabled;
  final bool biometricEnabled;

  final bool largeText;
  final bool screenReaderLabels;
  final bool colorBlindMode;
  final String buttonScaling;
  final String language;

  /// Keys whose JSON patch values are plain booleans (the RPC validates them).
  static const Set<String> boolKeys = {
    'private_account', 'show_activity', 'show_followers', 'show_following',
    'allow_messages', 'hide_playlists', 'hide_earnings', 'push_enabled',
    'email_notifications', 'marketing_emails', 'new_episode_alerts',
    'new_follower_alerts', 'comment_alerts', 'reply_alerts', 'mention_alerts',
    'live_alerts', 'creator_upload_alerts', 'transaction_alerts',
    'withdrawal_alerts', 'verification_alerts', 'weekly_digest',
    'system_announcements', 'gift_alerts', 'wifi_only', 'auto_download',
    'delete_finished_downloads', 'autoplay', 'crossfade', 'gapless_playback',
    'remember_position', 'normalize_volume', 'silence_trimming',
    'wifi_only_streaming', 'dynamic_colors', 'reduce_motion', 'high_contrast',
    'compact_mode', 'app_lock_enabled', 'biometric_enabled', 'large_text',
    'screen_reader_labels', 'color_blind_mode',
  };

  /// Keys whose JSON patch values are strings (enum-like, validated by key).
  static const Set<String> stringKeys = {
    'download_quality', 'playback_speed', 'skip_forward', 'streaming_quality',
    'accent_color', 'font_scale', 'button_scaling',
  };

  AppSettings copyWith({
    bool? privateAccount,
    bool? showActivity,
    bool? showFollowers,
    bool? showFollowing,
    bool? allowMessages,
    bool? hidePlaylists,
    bool? hideEarnings,
    bool? pushEnabled,
    bool? emailNotifications,
    bool? marketingEmails,
    bool? newEpisodeAlerts,
    bool? newFollowerAlerts,
    bool? commentAlerts,
    bool? replyAlerts,
    bool? mentionAlerts,
    bool? liveAlerts,
    bool? creatorUploadAlerts,
    bool? transactionAlerts,
    bool? withdrawalAlerts,
    bool? verificationAlerts,
    bool? weeklyDigest,
    bool? systemAnnouncements,
    bool? giftAlerts,
    bool? wifiOnly,
    bool? autoDownload,
    bool? deleteFinishedDownloads,
    String? downloadQuality,
    bool? autoplay,
    bool? crossfade,
    bool? gaplessPlayback,
    bool? rememberPosition,
    bool? normalizeVolume,
    bool? silenceTrimming,
    String? streamingQuality,
    bool? wifiOnlyStreaming,
    String? playbackSpeed,
    String? skipForward,
    String? accentColor,
    bool? dynamicColors,
    String? fontScale,
    bool? reduceMotion,
    bool? highContrast,
    bool? compactMode,
    bool? appLockEnabled,
    bool? biometricEnabled,
    bool? largeText,
    bool? screenReaderLabels,
    bool? colorBlindMode,
    String? buttonScaling,
    String? language,
  }) {
    return AppSettings(
      privateAccount: privateAccount ?? this.privateAccount,
      showActivity: showActivity ?? this.showActivity,
      showFollowers: showFollowers ?? this.showFollowers,
      showFollowing: showFollowing ?? this.showFollowing,
      allowMessages: allowMessages ?? this.allowMessages,
      hidePlaylists: hidePlaylists ?? this.hidePlaylists,
      hideEarnings: hideEarnings ?? this.hideEarnings,
      pushEnabled: pushEnabled ?? this.pushEnabled,
      emailNotifications: emailNotifications ?? this.emailNotifications,
      marketingEmails: marketingEmails ?? this.marketingEmails,
      newEpisodeAlerts: newEpisodeAlerts ?? this.newEpisodeAlerts,
      newFollowerAlerts: newFollowerAlerts ?? this.newFollowerAlerts,
      commentAlerts: commentAlerts ?? this.commentAlerts,
      replyAlerts: replyAlerts ?? this.replyAlerts,
      mentionAlerts: mentionAlerts ?? this.mentionAlerts,
      liveAlerts: liveAlerts ?? this.liveAlerts,
      creatorUploadAlerts: creatorUploadAlerts ?? this.creatorUploadAlerts,
      transactionAlerts: transactionAlerts ?? this.transactionAlerts,
      withdrawalAlerts: withdrawalAlerts ?? this.withdrawalAlerts,
      verificationAlerts: verificationAlerts ?? this.verificationAlerts,
      weeklyDigest: weeklyDigest ?? this.weeklyDigest,
      systemAnnouncements: systemAnnouncements ?? this.systemAnnouncements,
      giftAlerts: giftAlerts ?? this.giftAlerts,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      autoDownload: autoDownload ?? this.autoDownload,
      deleteFinishedDownloads:
          deleteFinishedDownloads ?? this.deleteFinishedDownloads,
      downloadQuality: downloadQuality ?? this.downloadQuality,
      autoplay: autoplay ?? this.autoplay,
      crossfade: crossfade ?? this.crossfade,
      gaplessPlayback: gaplessPlayback ?? this.gaplessPlayback,
      rememberPosition: rememberPosition ?? this.rememberPosition,
      normalizeVolume: normalizeVolume ?? this.normalizeVolume,
      silenceTrimming: silenceTrimming ?? this.silenceTrimming,
      streamingQuality: streamingQuality ?? this.streamingQuality,
      wifiOnlyStreaming: wifiOnlyStreaming ?? this.wifiOnlyStreaming,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      skipForward: skipForward ?? this.skipForward,
      accentColor: accentColor ?? this.accentColor,
      dynamicColors: dynamicColors ?? this.dynamicColors,
      fontScale: fontScale ?? this.fontScale,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      highContrast: highContrast ?? this.highContrast,
      compactMode: compactMode ?? this.compactMode,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      largeText: largeText ?? this.largeText,
      screenReaderLabels: screenReaderLabels ?? this.screenReaderLabels,
      colorBlindMode: colorBlindMode ?? this.colorBlindMode,
      buttonScaling: buttonScaling ?? this.buttonScaling,
      language: language ?? this.language,
    );
  }
}

/// A blocked user entry (id + resolved display name for the UI).
class BlockedUser {
  const BlockedUser({
    required this.userId,
    required this.displayName,
    required this.username,
    this.avatarUrl,
  });

  final String userId;
  final String displayName;
  final String username;
  final String? avatarUrl;
}

/// Result of a settings mutation (e.g. username change).
class SettingsActionResult {
  const SettingsActionResult({
    required this.success,
    this.message,
    this.value,
  });

  final bool success;
  final String? message;
  final String? value;
}

/// Abstract interface for user settings persistence.
abstract class SettingsRepository {
  /// Load saved settings (single batched read).
  Future<AppSettings> load();

  /// Persist a full settings snapshot (upsert).
  Future<void> save(AppSettings settings);

  /// Persist a partial change through the validated `save_settings` RPC.
  Future<void> savePatch(Map<String, dynamic> patch);

  /// The account-synced pricing region (ISO country code, or null when
  /// unset). Follows the user across devices.
  Future<String?> getPricingRegion();

  /// Persist the pricing region to the account (synced across devices).
  Future<void> savePricingRegion(String countryCode);

  /// Reset to defaults.
  Future<void> reset();

  /// Change the user's username (unique + format-validated server-side).
  Future<SettingsActionResult> changeUsername(String username);

  /// Change the auth email (sends a verification email to the new address).
  Future<SettingsActionResult> changeEmail(String email);

  /// Change the auth phone number (OTP verification required by Supabase).
  Future<SettingsActionResult> changePhone(String phone);

  /// Re-authenticate (required before sensitive account actions).
  Future<bool> reauthenticate(String password);

  /// Change password after re-authentication.
  Future<SettingsActionResult> changePassword(
    String currentPassword,
    String newPassword,
  );

  /// List users the caller has blocked.
  Future<List<BlockedUser>> getBlockedUsers();

  /// Block a user.
  Future<void> blockUser(String userId);

  /// Unblock a user.
  Future<void> unblockUser(String userId);

  /// Export a GDPR-style archive of the caller's data.
  Future<Map<String, dynamic>> exportAccountData();

  /// Clear a data area ('search_history' | 'playback_history' |
  /// 'notifications' | 'all').
  Future<void> clearData(String area);

  /// Register (or refresh) the device's push-notification token. Upserts into
  /// the `push_tokens` table (owner-scoped) so the `push-notify` Edge
  /// Function can reach this device.
  Future<void> registerPushToken(String token, String platform);
}

/// Mock implementation — stores settings in memory.
class MockSettingsRepository implements SettingsRepository {
  // Private named params can't use initializing formals — the field is
  // mutated by savePricingRegion, so it stays non-final.
  // ignore: prefer_initializing_formals
  MockSettingsRepository({String? pricingRegion}) : _pricingRegion = pricingRegion;

  AppSettings _settings = const AppSettings();
  String? _pricingRegion;
  final List<BlockedUser> _blocked = [
    BlockedUser(
      userId: 'blocked-1',
      displayName: 'Spam Bot',
      username: 'spambot',
    ),
  ];

  @override
  Future<AppSettings> load() async =>
      Future.delayed(const Duration(milliseconds: 20), () => _settings);

  @override
  Future<String?> getPricingRegion() async {
    await Future.delayed(const Duration(milliseconds: 20));
    return _pricingRegion;
  }

  @override
  Future<void> savePricingRegion(String countryCode) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _pricingRegion = countryCode.toUpperCase();
  }

  @override
  Future<void> save(AppSettings settings) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _settings = settings;
  }

  @override
  Future<void> savePatch(Map<String, dynamic> patch) async {
    await Future.delayed(const Duration(milliseconds: 20));
    // Merge the patch into the in-memory snapshot using the copyWith keys.
    for (final entry in patch.entries) {
      _settings = _applyKey(_settings, entry.key, entry.value);
    }
  }

  @override
  Future<void> reset() async {
    await Future.delayed(const Duration(milliseconds: 20));
    _settings = const AppSettings();
  }

  @override
  Future<SettingsActionResult> changeUsername(String username) async {
    await Future.delayed(const Duration(milliseconds: 20));
    if (username.length < 3) {
      return const SettingsActionResult(
        success: false,
        message: 'Username must be at least 3 characters.',
      );
    }
    return SettingsActionResult(
      success: true,
      value: username.toLowerCase(),
    );
  }

  @override
  Future<SettingsActionResult> changeEmail(String email) async {
    await Future.delayed(const Duration(milliseconds: 20));
    if (!email.contains('@')) {
      return const SettingsActionResult(
        success: false,
        message: 'Enter a valid email address.',
      );
    }
    return SettingsActionResult(success: true, value: email);
  }

  @override
  Future<SettingsActionResult> changePhone(String phone) async {
    await Future.delayed(const Duration(milliseconds: 20));
    return SettingsActionResult(success: true, value: phone);
  }

  @override
  Future<bool> reauthenticate(String password) async {
    await Future.delayed(const Duration(milliseconds: 20));
    return password.isNotEmpty;
  }

  @override
  Future<SettingsActionResult> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    await Future.delayed(const Duration(milliseconds: 20));
    if (!await reauthenticate(currentPassword)) {
      return const SettingsActionResult(
        success: false,
        message: 'Current password is incorrect.',
      );
    }
    if (newPassword.length < 8) {
      return const SettingsActionResult(
        success: false,
        message: 'Password must be at least 8 characters.',
      );
    }
    return const SettingsActionResult(success: true);
  }

  @override
  Future<List<BlockedUser>> getBlockedUsers() async {
    await Future.delayed(const Duration(milliseconds: 20));
    return [..._blocked];
  }

  @override
  Future<void> blockUser(String userId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    if (!_blocked.any((b) => b.userId == userId)) {
      _blocked.add(BlockedUser(
        userId: userId,
        displayName: 'Blocked User',
        username: 'user$userId',
      ));
    }
  }

  @override
  Future<void> unblockUser(String userId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _blocked.removeWhere((b) => b.userId == userId);
  }

  @override
  Future<Map<String, dynamic>> exportAccountData() async {
    await Future.delayed(const Duration(milliseconds: 20));
    return {
      'user_id': 'demo-user',
      'exported_at': DateTime.now().toIso8601String(),
      'profile': {'display_name': 'Demo Creator'},
    };
  }

  @override
  Future<void> clearData(String area) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  @override
  Future<void> registerPushToken(String token, String platform) async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  /// Applies a single snake_case patch key to the settings snapshot.
  static AppSettings _applyKey(AppSettings s, String key, Object? value) {
    final v = value is String ? value : (value == true);
    return switch (key) {
      'private_account' => s.copyWith(privateAccount: v as bool),
      'show_activity' => s.copyWith(showActivity: v as bool),
      'show_followers' => s.copyWith(showFollowers: v as bool),
      'show_following' => s.copyWith(showFollowing: v as bool),
      'allow_messages' => s.copyWith(allowMessages: v as bool),
      'hide_playlists' => s.copyWith(hidePlaylists: v as bool),
      'hide_earnings' => s.copyWith(hideEarnings: v as bool),
      'push_enabled' => s.copyWith(pushEnabled: v as bool),
      'email_notifications' => s.copyWith(emailNotifications: v as bool),
      'marketing_emails' => s.copyWith(marketingEmails: v as bool),
      'new_episode_alerts' => s.copyWith(newEpisodeAlerts: v as bool),
      'new_follower_alerts' => s.copyWith(newFollowerAlerts: v as bool),
      'comment_alerts' => s.copyWith(commentAlerts: v as bool),
      'reply_alerts' => s.copyWith(replyAlerts: v as bool),
      'mention_alerts' => s.copyWith(mentionAlerts: v as bool),
      'live_alerts' => s.copyWith(liveAlerts: v as bool),
      'creator_upload_alerts' => s.copyWith(creatorUploadAlerts: v as bool),
      'transaction_alerts' => s.copyWith(transactionAlerts: v as bool),
      'withdrawal_alerts' => s.copyWith(withdrawalAlerts: v as bool),
      'verification_alerts' => s.copyWith(verificationAlerts: v as bool),
      'weekly_digest' => s.copyWith(weeklyDigest: v as bool),
      'system_announcements' => s.copyWith(systemAnnouncements: v as bool),
      'gift_alerts' => s.copyWith(giftAlerts: v as bool),
      'wifi_only' => s.copyWith(wifiOnly: v as bool),
      'auto_download' => s.copyWith(autoDownload: v as bool),
      'delete_finished_downloads' => s.copyWith(deleteFinishedDownloads: v as bool),
      'download_quality' => s.copyWith(downloadQuality: value as String),
      'autoplay' => s.copyWith(autoplay: v as bool),
      'crossfade' => s.copyWith(crossfade: v as bool),
      'gapless_playback' => s.copyWith(gaplessPlayback: v as bool),
      'remember_position' => s.copyWith(rememberPosition: v as bool),
      'normalize_volume' => s.copyWith(normalizeVolume: v as bool),
      'silence_trimming' => s.copyWith(silenceTrimming: v as bool),
      'streaming_quality' => s.copyWith(streamingQuality: value as String),
      'wifi_only_streaming' => s.copyWith(wifiOnlyStreaming: v as bool),
      'playback_speed' => s.copyWith(playbackSpeed: value as String),
      'skip_forward' => s.copyWith(skipForward: value as String),
      'accent_color' => s.copyWith(accentColor: value as String),
      'dynamic_colors' => s.copyWith(dynamicColors: v as bool),
      'font_scale' => s.copyWith(fontScale: value as String),
      'reduce_motion' => s.copyWith(reduceMotion: v as bool),
      'high_contrast' => s.copyWith(highContrast: v as bool),
      'compact_mode' => s.copyWith(compactMode: v as bool),
      'app_lock_enabled' => s.copyWith(appLockEnabled: v as bool),
      'biometric_enabled' => s.copyWith(biometricEnabled: v as bool),
      'large_text' => s.copyWith(largeText: v as bool),
      'screen_reader_labels' => s.copyWith(screenReaderLabels: v as bool),
      'color_blind_mode' => s.copyWith(colorBlindMode: v as bool),
      'button_scaling' => s.copyWith(buttonScaling: value as String),
      'language' => s.copyWith(language: value as String),
      _ => s,
    };
  }
}

// ── Supabase implementation ────────────────────────────────────────────

/// Supabase-backed implementation persisting settings to the `settings`
/// table (one row per auth user, keyed by `auth.uid()`).
class SupabaseSettingsRepository implements SettingsRepository {
  SupabaseSettingsRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const List<String> _columns = [
    'private_account',
    'show_activity',
    'show_followers',
    'show_following',
    'allow_messages',
    'hide_playlists',
    'hide_earnings',
    'push_enabled',
    'email_notifications',
    'marketing_emails',
    'new_episode_alerts',
    'new_follower_alerts',
    'comment_alerts',
    'reply_alerts',
    'mention_alerts',
    'live_alerts',
    'creator_upload_alerts',
    'transaction_alerts',
    'withdrawal_alerts',
    'verification_alerts',
    'weekly_digest',
    'system_announcements',
    'gift_alerts',
    'wifi_only',
    'auto_download',
    'delete_finished_downloads',
    'download_quality',
    'autoplay',
    'crossfade',
    'gapless_playback',
    'remember_position',
    'normalize_volume',
    'silence_trimming',
    'streaming_quality',
    'wifi_only_streaming',
    'playback_speed',
    'skip_forward',
    'accent_color',
    'dynamic_colors',
    'font_scale',
    'reduce_motion',
    'high_contrast',
    'compact_mode',
    'app_lock_enabled',
    'biometric_enabled',
    'large_text',
    'screen_reader_labels',
    'color_blind_mode',
    'button_scaling',
  ];

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('SettingsRepository requires a signed-in user.');
    }
    return user.id;
  }

  Map<String, dynamic> _toRow(AppSettings s) => {
        'user_id': _userId,
        'private_account': s.privateAccount,
        'show_activity': s.showActivity,
        'show_followers': s.showFollowers,
        'show_following': s.showFollowing,
        'allow_messages': s.allowMessages,
        'hide_playlists': s.hidePlaylists,
        'hide_earnings': s.hideEarnings,
        'push_enabled': s.pushEnabled,
        'email_notifications': s.emailNotifications,
        'marketing_emails': s.marketingEmails,
        'new_episode_alerts': s.newEpisodeAlerts,
        'new_follower_alerts': s.newFollowerAlerts,
        'comment_alerts': s.commentAlerts,
        'reply_alerts': s.replyAlerts,
        'mention_alerts': s.mentionAlerts,
        'live_alerts': s.liveAlerts,
        'creator_upload_alerts': s.creatorUploadAlerts,
        'transaction_alerts': s.transactionAlerts,
        'withdrawal_alerts': s.withdrawalAlerts,
        'verification_alerts': s.verificationAlerts,
        'weekly_digest': s.weeklyDigest,
        'system_announcements': s.systemAnnouncements,
        'gift_alerts': s.giftAlerts,
        'wifi_only': s.wifiOnly,
        'auto_download': s.autoDownload,
        'delete_finished_downloads': s.deleteFinishedDownloads,
        'download_quality': s.downloadQuality,
        'autoplay': s.autoplay,
        'crossfade': s.crossfade,
        'gapless_playback': s.gaplessPlayback,
        'remember_position': s.rememberPosition,
        'normalize_volume': s.normalizeVolume,
        'silence_trimming': s.silenceTrimming,
        'streaming_quality': s.streamingQuality,
        'wifi_only_streaming': s.wifiOnlyStreaming,
        'playback_speed': s.playbackSpeed,
        'skip_forward': s.skipForward,
        'accent_color': s.accentColor,
        'dynamic_colors': s.dynamicColors,
        'font_scale': s.fontScale,
        'reduce_motion': s.reduceMotion,
        'high_contrast': s.highContrast,
        'compact_mode': s.compactMode,
        'app_lock_enabled': s.appLockEnabled,
        'biometric_enabled': s.biometricEnabled,
        'large_text': s.largeText,
        'screen_reader_labels': s.screenReaderLabels,
        'color_blind_mode': s.colorBlindMode,
        'button_scaling': s.buttonScaling,
        'language': s.language,
      };

  AppSettings _fromRow(Map<String, dynamic> row) => AppSettings(
        privateAccount: row['private_account'] as bool? ?? false,
        showActivity: row['show_activity'] as bool? ?? true,
        showFollowers: row['show_followers'] as bool? ?? true,
        showFollowing: row['show_following'] as bool? ?? true,
        allowMessages: row['allow_messages'] as bool? ?? true,
        hidePlaylists: row['hide_playlists'] as bool? ?? false,
        hideEarnings: row['hide_earnings'] as bool? ?? false,
        pushEnabled: row['push_enabled'] as bool? ?? true,
        emailNotifications: row['email_notifications'] as bool? ?? true,
        marketingEmails: row['marketing_emails'] as bool? ?? false,
        newEpisodeAlerts: row['new_episode_alerts'] as bool? ?? true,
        newFollowerAlerts: row['new_follower_alerts'] as bool? ?? true,
        commentAlerts: row['comment_alerts'] as bool? ?? true,
        replyAlerts: row['reply_alerts'] as bool? ?? true,
        mentionAlerts: row['mention_alerts'] as bool? ?? true,
        liveAlerts: row['live_alerts'] as bool? ?? true,
        creatorUploadAlerts: row['creator_upload_alerts'] as bool? ?? true,
        transactionAlerts: row['transaction_alerts'] as bool? ?? true,
        withdrawalAlerts: row['withdrawal_alerts'] as bool? ?? true,
        verificationAlerts: row['verification_alerts'] as bool? ?? true,
        weeklyDigest: row['weekly_digest'] as bool? ?? false,
        systemAnnouncements: row['system_announcements'] as bool? ?? true,
        giftAlerts: row['gift_alerts'] as bool? ?? false,
        wifiOnly: row['wifi_only'] as bool? ?? true,
        autoDownload: row['auto_download'] as bool? ?? false,
        deleteFinishedDownloads: row['delete_finished_downloads'] as bool? ?? false,
        downloadQuality: row['download_quality'] as String? ?? 'High',
        autoplay: row['autoplay'] as bool? ?? true,
        crossfade: row['crossfade'] as bool? ?? false,
        gaplessPlayback: row['gapless_playback'] as bool? ?? false,
        rememberPosition: row['remember_position'] as bool? ?? true,
        normalizeVolume: row['normalize_volume'] as bool? ?? false,
        silenceTrimming: row['silence_trimming'] as bool? ?? false,
        streamingQuality: row['streaming_quality'] as String? ?? 'Auto',
        wifiOnlyStreaming: row['wifi_only_streaming'] as bool? ?? false,
        playbackSpeed: row['playback_speed'] as String? ?? '1.0×',
        skipForward: row['skip_forward'] as String? ?? '15s',
        accentColor: row['accent_color'] as String? ?? 'eco',
        dynamicColors: row['dynamic_colors'] as bool? ?? false,
        fontScale: row['font_scale'] as String? ?? '100%',
        reduceMotion: row['reduce_motion'] as bool? ?? false,
        highContrast: row['high_contrast'] as bool? ?? false,
        compactMode: row['compact_mode'] as bool? ?? false,
        appLockEnabled: row['app_lock_enabled'] as bool? ?? false,
        biometricEnabled: row['biometric_enabled'] as bool? ?? false,
        largeText: row['large_text'] as bool? ?? false,
        screenReaderLabels: row['screen_reader_labels'] as bool? ?? false,
        colorBlindMode: row['color_blind_mode'] as bool? ?? false,
        buttonScaling: row['button_scaling'] as String? ?? '100%',
        language: row['language'] as String? ?? 'English',
      );

  @override
  Future<AppSettings> load() async {
    final row = await _client
        .from('settings')
        .select(_columns.join(','))
        .eq('user_id', _userId)
        .maybeSingle();
    return row == null ? const AppSettings() : _fromRow(row);
  }

  @override
  Future<String?> getPricingRegion() async {
    final row = await _client
        .from('settings')
        .select('pricing_region')
        .eq('user_id', _userId)
        .maybeSingle();
    final region = row?['pricing_region'] as String?;
    return (region == null || region.isEmpty) ? null : region;
  }

  @override
  Future<void> savePricingRegion(String countryCode) async {
    // Goes through the validated `save_settings` RPC (whitelists the key).
    final res = await _client.rpc('save_settings', params: {
      'p_patch': {'pricing_region': countryCode.toUpperCase()},
    });
    if (res is Map && res['ok'] == false) {
      throw StateError('Settings update rejected: ${res['reason']}');
    }
  }

  @override
  Future<void> save(AppSettings settings) async {
    await _client.from('settings').upsert(_toRow(settings));
  }

  @override
  Future<void> savePatch(Map<String, dynamic> patch) async {
    // The RPC whitelists every key server-side and rejects unknown columns.
    final res = await _client.rpc('save_settings', params: {'p_patch': patch});
    if (res is Map && res['ok'] == false) {
      throw StateError('Settings update rejected: ${res['reason']}');
    }
  }

  @override
  Future<void> reset() async {
    await _client
        .from('settings')
        .update(_toRow(const AppSettings())..remove('user_id'))
        .eq('user_id', _userId);
  }

  @override
  Future<SettingsActionResult> changeUsername(String username) async {
    final result = await _client.rpc(
      'change_username',
      params: {'p_username': username},
    );
    if (result is Map && (result['ok'] as bool? ?? false)) {
      return SettingsActionResult(
        success: true,
        value: result['username'] as String?,
      );
    }
    final reason = result is Map ? result['reason'] as String? : null;
    return SettingsActionResult(
      success: false,
      message: switch (reason) {
        'username_taken' => 'That username is already taken.',
        'invalid_length' => 'Username must be 3–24 characters.',
        'invalid_chars' => 'Use letters, numbers, dots and underscores only.',
        _ => 'Username could not be changed. Please try again.',
      },
    );
  }

  @override
  Future<SettingsActionResult> changeEmail(String email) async {
    try {
      await _client.auth.updateUser(UserAttributes(email: email));
      return SettingsActionResult(success: true, value: email);
    } on AuthException catch (e) {
      return SettingsActionResult(success: false, message: e.message);
    } catch (_) {
      return const SettingsActionResult(
        success: false,
        message: 'Email could not be changed. Please try again.',
      );
    }
  }

  @override
  Future<SettingsActionResult> changePhone(String phone) async {
    try {
      await _client.auth.updateUser(UserAttributes(phone: phone));
      return SettingsActionResult(success: true, value: phone);
    } on AuthException catch (e) {
      return SettingsActionResult(success: false, message: e.message);
    } catch (_) {
      return const SettingsActionResult(
        success: false,
        message: 'Phone could not be changed. Please try again.',
      );
    }
  }

  @override
  Future<bool> reauthenticate(String password) async {
    final email = _client.auth.currentUser?.email;
    if (email == null) return false;
    try {
      await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<SettingsActionResult> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    if (!await reauthenticate(currentPassword)) {
      return const SettingsActionResult(
        success: false,
        message: 'Current password is incorrect.',
      );
    }
    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
      return const SettingsActionResult(success: true);
    } on AuthException catch (e) {
      return SettingsActionResult(success: false, message: e.message);
    } catch (_) {
      return const SettingsActionResult(
        success: false,
        message: 'Password could not be changed. Please try again.',
      );
    }
  }

  @override
  Future<List<BlockedUser>> getBlockedUsers() async {
    // `blocked_users` has two FKs to auth.users, so a PostgREST embed to
    // `profiles` would be ambiguous — fetch ids first, then batch-resolve
    // names from `profiles` (public read) in one query.
    final rows = await _client
        .from('blocked_users')
        .select('blocked_user_id')
        .eq('user_id', _userId)
        .order('created_at', ascending: false);
    if (rows.isEmpty) return const [];

    final ids = rows.map((r) => r['blocked_user_id'] as String).toList();
    final profileRows = await _client
        .from('profiles')
        .select('id,display_name,username,avatar_url')
        .inFilter('id', ids);
    final profiles = <String, Map<String, dynamic>>{
      for (final p in profileRows) p['id'] as String: p,
    };

    return rows.map((r) {
      final userId = r['blocked_user_id'] as String;
      final profile = profiles[userId] ?? const {};
      return BlockedUser(
        userId: userId,
        displayName: profile['display_name'] as String? ?? 'Blocked user',
        username: profile['username'] as String? ?? '',
        avatarUrl: profile['avatar_url'] as String?,
      );
    }).toList();
  }

  @override
  Future<void> blockUser(String userId) async {
    await _client.from('blocked_users').insert({
      'user_id': _userId,
      'blocked_user_id': userId,
    });
  }

  @override
  Future<void> unblockUser(String userId) async {
    await _client
        .from('blocked_users')
        .delete()
        .eq('user_id', _userId)
        .eq('blocked_user_id', userId);
  }

  @override
  Future<Map<String, dynamic>> exportAccountData() async {
    final result = await _client.rpc('export_account_data');
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  @override
  Future<void> clearData(String area) async {
    await _client.rpc('clear_account_data', params: {'p_area': area});
  }

  @override
  Future<void> registerPushToken(String token, String platform) async {
    if (token.isEmpty) return;
    await _client.from('push_tokens').upsert({
      'user_id': _userId,
      'token': token,
      'platform': platform,
    });
  }
}

// ── Riverpod providers ────────────────────────────────────────────────

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseSettingsRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    return MockSettingsRepository();
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});