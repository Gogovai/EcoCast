import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/settings_repository.dart';
import '../../repositories/authentication_repository.dart';

/// State for the Settings module: the loaded snapshot, load status, and a
/// small in-flight queue of pending patches (for optimistic UI + debounce).
class SettingsState {
  const SettingsState({
    this.settings = const AppSettings(),
    this.isLoading = true,
    this.isSaving = false,
    this.error,
    this.lastSavedAt,
  });

  final AppSettings settings;
  final bool isLoading;
  final bool isSaving;

  /// Non-null when the last load failed (drives the error + retry view).
  final String? error;
  final DateTime? lastSavedAt;

  SettingsState copyWith({
    AppSettings? settings,
    bool? isLoading,
    bool? isSaving,
    String? Function()? error,
    DateTime? lastSavedAt,
  }) {
    return SettingsState(
      settings: settings ?? this.settings,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      error: error != null ? error() : this.error,
      lastSavedAt: lastSavedAt ?? this.lastSavedAt,
    );
  }
}

class SettingsNotifier extends Notifier<SettingsState> {
  Timer? _debounce;
  final Map<String, dynamic> _pendingPatches = {};

  /// Consecutive flush failures per patch key, used to give up on a patch
  /// that can never succeed (e.g. server-rejected) instead of retrying it on
  /// every load forever. Reset when a patch saves or the user changes the key.
  final Map<String, int> _patchFailures = {};
  int _generation = 0;
  int _loadGeneration = 0;
  String? _ownerId;

  bool _isCurrent(int generation) =>
      ref.mounted &&
      generation == _generation &&
      ref.read(currentUserProvider)?.id == _ownerId;

  SettingsRepository get _repo => ref.read(settingsRepositoryProvider);

  @override
  SettingsState build() {
    _ownerId = ref.watch(currentUserProvider.select((user) => user?.id));
    _generation++;
    _debounce?.cancel();
    _pendingPatches.clear();
    _patchFailures.clear();
    ref.onDispose(() {
      _generation++;
      _debounce?.cancel();
      _pendingPatches.clear();
      _patchFailures.clear();
    });
    return const SettingsState();
  }

  /// Loads the persisted snapshot. Failures land in [SettingsState.error]
  /// (never an infinite spinner). Any patches that failed to flush earlier
  /// are retried first so offline toggles reconcile on reconnect.
  Future<void> load() async {
    final generation = _generation;
    final loadGeneration = ++_loadGeneration;
    final repo = _repo;
    if (_pendingPatches.isNotEmpty) {
      await _flushPatches();
    }
    if (!_isCurrent(generation)) return;
    state = state.copyWith(isLoading: true, error: () => null);
    try {
      final settings = await repo.load();
      if (!_isCurrent(generation) || loadGeneration != _loadGeneration) return;
      state = state.copyWith(
        settings: settings,
        isLoading: false,
        error: () => null,
      );
    } catch (_) {
      if (!_isCurrent(generation) || loadGeneration != _loadGeneration) return;
      state = state.copyWith(
        isLoading: false,
        error: () => 'Could not load your settings. Check your connection and try again.',
      );
    }
  }

  /// Optimistically applies a patch to the snapshot, then debounces the
  /// server write (rapid toggle groups coalesce into one `save_settings`
  /// call). If the write fails, the patch stays applied in memory — the next
  /// successful save or reload reconciles it.
  void applyPatch(Map<String, dynamic> patch) {
    if (!_isCurrent(_generation) || _ownerId == null) return;
    var next = state.settings;
    for (final entry in patch.entries) {
      next = _applyKey(next, entry.key, entry.value);
    }
    _pendingPatches.addAll(patch);
    // A fresh user action resets the retry budget for these keys.
    _patchFailures.removeWhere((k, _) => patch.containsKey(k));
    state = state.copyWith(settings: next, isSaving: true);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _flushPatches);
  }

  Future<void> _flushPatches() async {
    final generation = _generation;
    if (!_isCurrent(generation)) return;
    final repo = _repo;
    if (_pendingPatches.isEmpty) return;
    final patch = Map<String, dynamic>.of(_pendingPatches);
    _pendingPatches.clear();
    try {
      await repo.savePatch(patch);
      if (!_isCurrent(generation)) return;
      _patchFailures.clear();
      state = state.copyWith(isSaving: false, lastSavedAt: DateTime.now());
    } catch (_) {
      if (!_isCurrent(generation)) return;
      // Re-queue keys that haven't exhausted their retry budget so an
      // offline toggle is never silently dropped — but give up after a few
      // consecutive rejections instead of retrying on every load forever.
      // The local (on-screen) state stays correct either way.
      final retry = <String, dynamic>{};
      for (final entry in patch.entries) {
        final fails = (_patchFailures[entry.key] ?? 0) + 1;
        _patchFailures[entry.key] = fails;
        if (fails <= 3) retry[entry.key] = entry.value;
      }
      if (retry.isNotEmpty) {
        for (final entry in retry.entries) {
          _pendingPatches.putIfAbsent(entry.key, () => entry.value);
        }
      }
      state = state.copyWith(isSaving: false);
    }
  }

  /// Persists a patch immediately (for actions where the user expects an
  /// instant server round-trip, e.g. username change).
  Future<void> saveNow(Map<String, dynamic> patch) async {
    final generation = _generation;
    final repo = _repo;
    await _flushPatches();
    if (!_isCurrent(generation)) return;
    try {
      await repo.savePatch(patch);
      if (!_isCurrent(generation)) return;
      var next = state.settings;
      for (final entry in patch.entries) {
        next = _applyKey(next, entry.key, entry.value);
      }
      state = state.copyWith(settings: next, lastSavedAt: DateTime.now());
    } catch (_) {
      if (!_isCurrent(generation)) return;
      state = state.copyWith(
        error: () => 'Could not save that change. Please try again.',
      );
    }
  }

  /// Persists the true defaults (`const AppSettings()`) and applies them to
  /// the snapshot — booleans and strings alike.
  Future<void> resetToDefaults() async {
    final generation = _generation;
    final repo = _repo;
    _pendingPatches.clear();
    _debounce?.cancel();
    try {
      await repo.save(const AppSettings());
      if (!_isCurrent(generation)) return;
      state = state.copyWith(
        settings: const AppSettings(),
        isSaving: false,
        lastSavedAt: DateTime.now(),
      );
    } catch (_) {
      if (!_isCurrent(generation)) return;
      state = state.copyWith(
        error: () => 'Could not reset settings. Please try again.',
      );
    }
  }

  Future<SettingsActionResult> changeUsername(String username) async {
    final generation = _generation;
    final result = await _repo.changeUsername(username);
    if (_isCurrent(generation) && result.success) {
      state = state.copyWith(error: () => null);
    }
    return result;
  }

  Future<SettingsActionResult> changeEmail(String email) {
    return _repo.changeEmail(email);
  }

  Future<SettingsActionResult> changePhone(String phone) {
    return _repo.changePhone(phone);
  }

  Future<bool> reauthenticate(String password) {
    return _repo.reauthenticate(password);
  }

  Future<SettingsActionResult> changePassword(
    String currentPassword,
    String newPassword,
  ) {
    return _repo.changePassword(currentPassword, newPassword);
  }

  Future<List<BlockedUser>> getBlockedUsers() {
    return _repo.getBlockedUsers();
  }

  Future<void> blockUser(String userId) {
    return _repo.blockUser(userId);
  }

  Future<void> unblockUser(String userId) {
    return _repo.unblockUser(userId);
  }

  Future<Map<String, dynamic>> exportAccountData() {
    return _repo.exportAccountData();
  }

  Future<void> clearData(String area) async {
    final generation = _generation;
    await _repo.clearData(area);
    if (!_isCurrent(generation)) return;
    state = state.copyWith(lastSavedAt: DateTime.now());
  }

  void reset() {
    _generation++;
    _debounce?.cancel();
    _patchFailures.clear();
    _pendingPatches.clear();
    state = const SettingsState();
  }

  /// Applies a single snake_case key to the settings snapshot.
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
      'auto_download_limit' => s.copyWith(autoDownloadLimit: value as String),
      'delete_finished_downloads' => s.copyWith(
        deleteFinishedDownloads: v as bool,
      ),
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
      'sleep_timer_default' => s.copyWith(sleepTimerDefault: value as String),
      _ => s,
    };
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);
