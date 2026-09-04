import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/studio_repository.dart';
import 'studio_data.dart';

/// Returns [fallback] if [future] does not complete within [timeout].
Future<T> _withTimeout<T>(Future<T> future, T fallback,
    {Duration timeout = const Duration(seconds: 12)}) {
  return future.timeout(timeout, onTimeout: () => fallback);
}

// ═══════════════════════════════════════════════════════════════════
// Creator Studio provider — manages the full studio state.
// ═══════════════════════════════════════════════════════════════════

class StudioState {
  const StudioState({
    this.overview,
    this.latestEpisodes = const [],
    this.latestLiveSessions = const [],
    this.pinnedAnalytics = const [],
    this.weeklyAnalytics = const [],
    this.creatorLevel,
    this.achievements = const [],
    this.verificationStatus,
    this.notifications = const [],
    this.transactions = const [],
    this.drafts = const [],
    this.scheduled = const [],
    this.isLoading = true,
    this.activeTab = 0,
    this.error,
    this.searchQuery = '',
  });

  final StudioOverview? overview;
  final List<StudioEpisode> latestEpisodes;
  final List<StudioLiveSession> latestLiveSessions;
  final List<PinnedAnalytics> pinnedAnalytics;
  final List<AnalyticsPoint> weeklyAnalytics;
  final CreatorLevel? creatorLevel;
  final List<StudioAchievement> achievements;
  final VerificationStatus? verificationStatus;
  final List<StudioNotification> notifications;
  final List<StudioTransaction> transactions;
  final List<StudioEpisode> drafts;
  final List<StudioEpisode> scheduled;
  final bool isLoading;
  final int activeTab;

  /// Non-null when the last load failed (drives the error + retry view).
  final String? error;

  /// Dashboard search box — filters episodes / drafts / scheduled /
  /// notifications / transactions client-side over the loaded content.
  final String searchQuery;

  StudioState copyWith({
    StudioOverview? Function()? overview,
    List<StudioEpisode>? latestEpisodes,
    List<StudioLiveSession>? latestLiveSessions,
    List<PinnedAnalytics>? pinnedAnalytics,
    List<AnalyticsPoint>? weeklyAnalytics,
    CreatorLevel? Function()? creatorLevel,
    List<StudioAchievement>? achievements,
    VerificationStatus? Function()? verificationStatus,
    List<StudioNotification>? notifications,
    List<StudioTransaction>? transactions,
    List<StudioEpisode>? drafts,
    List<StudioEpisode>? scheduled,
    bool? isLoading,
    int? activeTab,
    String? error,
    String? searchQuery,
  }) {
    return StudioState(
      overview: overview != null ? overview() : this.overview,
      latestEpisodes: latestEpisodes ?? this.latestEpisodes,
      latestLiveSessions: latestLiveSessions ?? this.latestLiveSessions,
      pinnedAnalytics: pinnedAnalytics ?? this.pinnedAnalytics,
      weeklyAnalytics: weeklyAnalytics ?? this.weeklyAnalytics,
      creatorLevel: creatorLevel != null ? creatorLevel() : this.creatorLevel,
      achievements: achievements ?? this.achievements,
      verificationStatus:
          verificationStatus != null ? verificationStatus() : this.verificationStatus,
      notifications: notifications ?? this.notifications,
      transactions: transactions ?? this.transactions,
      drafts: drafts ?? this.drafts,
      scheduled: scheduled ?? this.scheduled,
      isLoading: isLoading ?? this.isLoading,
      activeTab: activeTab ?? this.activeTab,
      error: error,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class StudioNotifier extends Notifier<StudioState> {
  StudioRepository get _repo => ref.read(studioRepositoryProvider);

  @override
  StudioState build() {
    return const StudioState();
  }

  /// Load all studio data. Each sub-call has its own timeout so a single
  /// slow RPC can't freeze the entire dashboard. Sections that time out
  /// gracefully fall back to empty/default values.
  Future<void> loadAll({bool showLoader = true}) async {
    if (showLoader) state = state.copyWith(isLoading: true, error: null);
    try {
      // Fire all 12 sub-requests concurrently but wrap each with a timeout.
      final overviewF = _withTimeout(_repo.getOverview(),
          const StudioOverview(walletBalance: r'--', revenue: r'--', stats: []));
      final episodesF = _withTimeout(_repo.getLatestEpisodes(), <StudioEpisode>[]);
      final sessionsF = _withTimeout(_repo.getLatestLiveSessions(), <StudioLiveSession>[]);
      final pinnedF = _withTimeout(_repo.getPinnedAnalytics(), <PinnedAnalytics>[]);
      final weeklyF = _withTimeout(_repo.getWeeklyAnalytics(), <AnalyticsPoint>[]);
      final levelF = _withTimeout(_repo.getCreatorLevel(),
          const CreatorLevel(
            level: 1, title: 'New Creator', xp: 0, xpToNext: 100,
            color: Color(0xFF9B59B6), icon: Icons.star_rounded,
          ));
      final achieveF = _withTimeout(_repo.getAchievements(), <StudioAchievement>[]);
      final verifyF = _withTimeout(_repo.getVerificationStatus(),
          const VerificationStatus(isVerified: false, level: 'Unverified', badge: 'None'));
      final notifF = _withTimeout(_repo.getNotifications(), <StudioNotification>[]);
      final transF = _withTimeout(_repo.getTransactions(), <StudioTransaction>[]);
      final draftsF = _withTimeout(_repo.getDrafts(), <StudioEpisode>[]);
      final schedF = _withTimeout(_repo.getScheduled(), <StudioEpisode>[]);

      // Wait for ALL — individual timeouts already injected above.
      final results = await Future.wait([
        overviewF, episodesF, sessionsF, pinnedF, weeklyF, levelF,
        achieveF, verifyF, notifF, transF, draftsF, schedF,
      ]);

      state = state.copyWith(
        overview: () => results[0] as StudioOverview,
        latestEpisodes: results[1] as List<StudioEpisode>,
        latestLiveSessions: results[2] as List<StudioLiveSession>,
        pinnedAnalytics: results[3] as List<PinnedAnalytics>,
        weeklyAnalytics: results[4] as List<AnalyticsPoint>,
        creatorLevel: () => results[5] as CreatorLevel,
        achievements: results[6] as List<StudioAchievement>,
        verificationStatus: () => results[7] as VerificationStatus,
        notifications: results[8] as List<StudioNotification>,
        transactions: results[9] as List<StudioTransaction>,
        drafts: results[10] as List<StudioEpisode>,
        scheduled: results[11] as List<StudioEpisode>,
        isLoading: false,
        error: null,
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'Could not load your dashboard. Check your connection and try again.',
      );
    }
  }

  /// Switch the active tab.
  void setTab(int index) {
    state = state.copyWith(activeTab: index);
  }

  /// Update the dashboard search query.
  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query.trim().toLowerCase());
  }
}

final studioProvider =
    NotifierProvider<StudioNotifier, StudioState>(StudioNotifier.new);
