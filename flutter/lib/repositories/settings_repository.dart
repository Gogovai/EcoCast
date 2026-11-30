import 'package:ecocast/core/utils/password_policy.dart';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    this.autoDownloadLimit = '5',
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
    this.sleepTimerDefault = 'Off',
    this.storageLocation = 'internal',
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
  final String autoDownloadLimit;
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
  final String sleepTimerDefault;
  final String storageLocation;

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
    'accent_color', 'font_scale', 'button_scaling', 'sleep_timer_default',
    'storage_location', 'auto_download_limit',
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
    String? autoDownloadLimit,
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
    String? sleepTimerDefault,
    String? storageLocation,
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
      autoDownloadLimit: autoDownloadLimit ?? this.autoDownloadLimit,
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
      sleepTimerDefault: sleepTimerDefault ?? this.sleepTimerDefault,
      storageLocation: storageLocation ?? this.storageLocation,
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

// Ã¢â€â‚¬Ã¢â€â‚¬ Supabase implementation Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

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
    'auto_download_limit',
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
    'sleep_timer_default',
    'storage_location',
  ];

  /// Preferences that describe THIS device (download caps, storage location,
  /// sleep-timer default) instead of the account. They are persisted locally
  /// so a single absent server column can never blank the whole settings
  /// screen or reject unrelated saves.
  static const Set<String> _deviceKeys = {
    'auto_download_limit',
    'sleep_timer_default',
    'storage_location',
  };

  static const String _devicePrefsKey = 'ecocast.device_settings.v1';

  /// Account-scoped columns only — guaranteed by the migrations.
  static final List<String> _remoteColumns =
      _columns.where((c) => !_deviceKeys.contains(c)).toList(growable: false);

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
        'auto_download_limit': s.autoDownloadLimit,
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
        'sleep_timer_default': s.sleepTimerDefault,
        'storage_location': s.storageLocation,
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
        autoDownloadLimit: row['auto_download_limit'] as String? ?? '5',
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
        sleepTimerDefault: row['sleep_timer_default'] as String? ?? 'Off',
        storageLocation: row['storage_location'] as String? ?? 'internal',
      );

  @override
  Future<AppSettings> load() async {
    final row = await _client
        .from('settings')
        .select(_remoteColumns.join(','))
        .eq('user_id', _userId)
        .maybeSingle();
    final base = row == null ? const AppSettings() : _fromRow(row);
    return _withDevicePrefs(base);
  }

  Future<Map<String, dynamic>> _devicePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_devicePrefsKey);
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : const {};
    } catch (_) {
      return const {};
    }
  }

  Future<AppSettings> _withDevicePrefs(AppSettings s) async {
    final prefs = await _devicePrefs();
    return s.copyWith(
      autoDownloadLimit:
          prefs['auto_download_limit'] as String? ?? s.autoDownloadLimit,
      sleepTimerDefault:
          prefs['sleep_timer_default'] as String? ?? s.sleepTimerDefault,
      storageLocation:
          prefs['storage_location'] as String? ?? s.storageLocation,
    );
  }

  Future<void> _writeDevicePrefs(Map<String, dynamic> patch) async {
    final prefs = await SharedPreferences.getInstance();
    final merged = <String, dynamic>{...await _devicePrefs(), ...patch};
    await prefs.setString(_devicePrefsKey, jsonEncode(merged));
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
    final row = _toRow(settings)
      ..removeWhere((key, _) => _deviceKeys.contains(key));
    await _client.from('settings').upsert(row);
    await _writeDevicePrefs({
      'auto_download_limit': settings.autoDownloadLimit,
      'sleep_timer_default': settings.sleepTimerDefault,
      'storage_location': settings.storageLocation,
    });
  }

  @override
  Future<void> savePatch(Map<String, dynamic> patch) async {
    final device = <String, dynamic>{};
    final remote = <String, dynamic>{};
    patch.forEach((key, value) {
      (_deviceKeys.contains(key) ? device : remote)[key] = value;
    });
    if (device.isNotEmpty) await _writeDevicePrefs(device);
    if (remote.isEmpty) return;
    // The RPC whitelists every key server-side and rejects unknown columns.
    final res =
        await _client.rpc('save_settings', params: {'p_patch': remote});
    if (res is Map && res['ok'] == false) {
      throw StateError('Settings update rejected: ${res['reason']}');
    }
  }

  @override
  Future<void> reset() async {
    final row = _toRow(const AppSettings())
      ..remove('user_id')
      ..removeWhere((key, _) => _deviceKeys.contains(key));
    await _client.from('settings').update(row).eq('user_id', _userId);
    await _writeDevicePrefs({
      'auto_download_limit': const AppSettings().autoDownloadLimit,
      'sleep_timer_default': const AppSettings().sleepTimerDefault,
      'storage_location': const AppSettings().storageLocation,
    });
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
    if (!meetsPasswordLength(newPassword)) {
      return const SettingsActionResult(success: false, message: passwordLengthError);
    }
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
    // `profiles` would be ambiguous Ã¢â‚¬â€ fetch ids first, then batch-resolve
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

// Ã¢â€â‚¬Ã¢â€â‚¬ Riverpod providers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final client = SupabaseConfig.tryResolveClient();
  if (client != null) {
    return SupabaseSettingsRepository(client: client);
  }
  if (!SupabaseConfig.isConfigured) {
    throw StateError('Supabase is not configured. Build with production credentials.');
  }
  throw StateError(
    'Supabase is configured but the client could not be resolved. '
    'Ensure Supabase.init() completed successfully.',
  );
});