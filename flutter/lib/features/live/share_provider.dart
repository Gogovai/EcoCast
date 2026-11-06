import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/share_repository.dart';
import 'share_data.dart';

class ShareSheetState {
  const ShareSheetState({
    this.shareLink = '',
    this.inviteCode = '',
    this.stats,
    this.recentShares = const [],
    this.isLoading = true,
    this.showQrCode = false,
    this.showStats = false,
    this.copiedLink = false,
    this.lastSharedPlatform,
    this.errorMessage,
  });

  final String shareLink;
  final String inviteCode;
  final ShareStats? stats;
  final List<ShareEvent> recentShares;
  final bool isLoading;
  final bool showQrCode;
  final bool showStats;
  final bool copiedLink;
  final SharePlatform? lastSharedPlatform;
  final String? errorMessage;

  ShareSheetState copyWith({
    String? shareLink,
    String? inviteCode,
    ShareStats? Function()? stats,
    List<ShareEvent>? recentShares,
    bool? isLoading,
    bool? showQrCode,
    bool? showStats,
    bool? copiedLink,
    SharePlatform? Function()? lastSharedPlatform,
    String? Function()? errorMessage,
  }) {
    return ShareSheetState(
      shareLink: shareLink ?? this.shareLink,
      inviteCode: inviteCode ?? this.inviteCode,
      stats: stats != null ? stats() : this.stats,
      recentShares: recentShares ?? this.recentShares,
      isLoading: isLoading ?? this.isLoading,
      showQrCode: showQrCode ?? this.showQrCode,
      showStats: showStats ?? this.showStats,
      copiedLink: copiedLink ?? this.copiedLink,
      lastSharedPlatform: lastSharedPlatform != null ? lastSharedPlatform() : this.lastSharedPlatform,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

class ShareNotifier extends Notifier<ShareSheetState> {
  Timer? _refreshTimer;
  int? _roomId;

  ShareRepository get _repo => ref.read(shareRepositoryProvider);

  @override
  ShareSheetState build() {
    ref.onDispose(() => _refreshTimer?.cancel());
    return const ShareSheetState();
  }

  Future<void> loadData(int roomId) async {
    _roomId = roomId;
    _refreshTimer?.cancel();
    state = const ShareSheetState();
    try {
      final results = await Future.wait([
        _repo.getShareLink(roomId),
        _repo.getInviteCode(roomId),
        _repo.getShareStats(roomId),
        _repo.getRecentShares(roomId),
      ]);
      if (!ref.mounted || _roomId != roomId) return;
      state = state.copyWith(
        shareLink: results[0] as String,
        inviteCode: results[1] as String,
        stats: () => results[2] as ShareStats,
        recentShares: results[3] as List<ShareEvent>,
        isLoading: false,
      );
      _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        final id = _roomId;
        if (id != null && ref.mounted) _refreshStats(id);
      });
    } catch (_) {
      if (!ref.mounted || _roomId != roomId) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: () => 'Could not load sharing options. Please retry.',
      );
    }
  }

  Future<void> _refreshStats(int roomId) async {
    try {
      final results = await Future.wait([
        _repo.getShareStats(roomId),
        _repo.getRecentShares(roomId),
      ]);
      if (!ref.mounted || _roomId != roomId) return;
      state = state.copyWith(
        stats: () => results[0] as ShareStats,
        recentShares: results[1] as List<ShareEvent>,
      );
    } catch (_) {}
  }

  Future<void> copyLink() async {
    final link = state.shareLink;
    if (link.isEmpty) throw StateError('Share link is not available.');
    await Clipboard.setData(ClipboardData(text: link));
    state = state.copyWith(copiedLink: true);
    Future.delayed(const Duration(seconds: 2), () {
      if (ref.mounted && state.copiedLink) state = state.copyWith(copiedLink: false);
    });
  }

  Future<String?> shareToPlatform(SharePlatform platform, int roomId, String roomTitle) async {
    // Recording a share before opening its destination inflates analytics
    // when the platform launch fails. Call recordSuccessfulShare afterwards.
    if (platform == SharePlatform.copyLink) {
      await copyLink();
      return null;
    }
    if (platform == SharePlatform.qrCode) {
      state = state.copyWith(showQrCode: true);
      return null;
    }
    return _repo.getPlatformLink(platform, roomId, roomTitle);
  }

  Future<void> recordSuccessfulShare(int roomId, SharePlatform platform) async {
    state = state.copyWith(lastSharedPlatform: () => platform);
    try {
      await _repo.recordShare(roomId, platform);
    } catch (_) {
      // Analytics must not turn a successful user share into an error.
    }
  }

  void toggleQrCode() => state = state.copyWith(showQrCode: !state.showQrCode);
  void toggleStats() => state = state.copyWith(showStats: !state.showStats);

  void reset() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _roomId = null;
    state = const ShareSheetState();
  }
}

final shareProvider = NotifierProvider<ShareNotifier, ShareSheetState>(ShareNotifier.new);
