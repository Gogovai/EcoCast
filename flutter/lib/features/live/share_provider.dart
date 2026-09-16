import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/share_repository.dart';
import 'share_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Share provider — manages the share sheet state: link, stats,
// recent shares, invite code, and share actions.
// ═══════════════════════════════════════════════════════════════════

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
      lastSharedPlatform:
          lastSharedPlatform != null ? lastSharedPlatform() : this.lastSharedPlatform,
    );
  }
}

class ShareNotifier extends Notifier<ShareSheetState> {
  ShareRepository get _repo => ref.read(shareRepositoryProvider);

  @override
  ShareSheetState build() {
    return const ShareSheetState();
  }

  /// Load all initial data for the room.
  Future<void> loadData(int roomId) async {
    final results = await Future.wait([
      _repo.getShareLink(roomId),
      _repo.getInviteCode(roomId),
      _repo.getShareStats(roomId),
      _repo.getRecentShares(roomId),
    ]);

    state = state.copyWith(
      shareLink: results[0] as String,
      inviteCode: results[1] as String,
      stats: () => results[2] as ShareStats,
      recentShares: results[3] as List<ShareEvent>,
      isLoading: false,
    );
  }

  /// Copy the share link to clipboard.
  Future<void> copyLink() async {
    final link = state.shareLink;
    if (link.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: link));
    }
    state = state.copyWith(copiedLink: true);
    Future.delayed(const Duration(seconds: 2), () {
      if (state.copiedLink) {
        state = state.copyWith(copiedLink: false);
      }
    });
  }

  /// Share to a platform. Returns the URL to open.
  Future<String?> shareToPlatform(
    SharePlatform platform,
    int roomId,
    String roomTitle,
  ) async {
    await _repo.recordShare(roomId, platform);

    state = state.copyWith(
      lastSharedPlatform: () => platform,
    );

    if (platform == SharePlatform.copyLink) {
      await copyLink();
      return null;
    }

    if (platform == SharePlatform.qrCode) {
      state = state.copyWith(showQrCode: true);
      return null;
    }

    if (platform == SharePlatform.nativeShare) {
      // In a real app, use Share.share from share_plus.
      return null;
    }

    // Return the URL for url_launcher.
    return _repo.getPlatformLink(platform, roomId, roomTitle);
  }

  /// Toggle QR code view.
  void toggleQrCode() {
    state = state.copyWith(showQrCode: !state.showQrCode);
  }

  /// Toggle stats view.
  void toggleStats() {
    state = state.copyWith(showStats: !state.showStats);
  }

  /// Reset the sheet state.
  void reset() {
    state = const ShareSheetState();
  }
}

final shareProvider =
    NotifierProvider<ShareNotifier, ShareSheetState>(ShareNotifier.new);
