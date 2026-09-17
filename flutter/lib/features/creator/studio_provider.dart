import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/studio_repository.dart';
import 'studio_data.dart';

/// Returns [fallback] if [future] does not complete within [timeout] or fails.
/// A single optional dashboard section must never prevent Creator Studio from
/// opening when the rest of the backend is healthy.
Future<T> _safeLoad<T>(
  Future<T> future,
  T fallback, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  try {
    return await future.timeout(timeout);
  } catch (_) {
    return fallback;
  }
}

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
  final String? error;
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
  StudioState build() => const StudioState();

  Future<void> loadAll({bool showLoader = true}) async {
    if (showLoader) {
      state = state.copyWith(isLoading: true, error: null);
    }

    final overviewFuture = _safeLoad(
      _repo.getOverview(),
      const StudioOverview(walletBalance: r'--', revenue: r'--', stats: []),
    );
    final episodesFuture = _safeLoad(_repo.getLatestEpisodes(), <StudioEpisode>[]);
    final sessionsFuture =
        _safeLoad(_repo.getLatestLiveSessions(), <StudioLiveSession>[]);
    final pinnedFuture =
        _safeLoad(_repo.getPinnedAnalytics(), <PinnedAnalytics>[]);
    final weeklyFuture =
        _safeLoad(_repo.getWeeklyAnalytics(), <AnalyticsPoint>[]);
    final levelFuture = _safeLoad(
      _repo.getCreatorLevel(),
      const CreatorLevel(
        level: 1,
        title: 'New Creator',
        xp: 0,
        xpToNext: 100,
        color: Color(0xFF9B59B6),
        icon: Icons.star_rounded,
      ),
    );
    final achievementsFuture =
        _safeLoad(_repo.getAchievements(), <StudioAchievement>[]);
    final verificationFuture = _safeLoad(
      _repo.getVerificationStatus(),
      const VerificationStatus(
        isVerified: false,
        level: 'Unverified',
        badge: 'None',
      ),
    );
    final notificationsFuture =
        _safeLoad(_repo.getNotifications(), <StudioNotification>[]);
    final transactionsFuture =
        _safeLoad(_repo.getTransactions(), <StudioTransaction>[]);
    final draftsFuture = _safeLoad(_repo.getDrafts(), <StudioEpisode>[]);
    final scheduledFuture = _safeLoad(_repo.getScheduled(), <StudioEpisode>[]);

    final results = await Future.wait([
      overviewFuture,
      episodesFuture,
      sessionsFuture,
      pinnedFuture,
      weeklyFuture,
      levelFuture,
      achievementsFuture,
      verificationFuture,
      notificationsFuture,
      transactionsFuture,
      draftsFuture,
      scheduledFuture,
    ]);

    if (!ref.mounted) return;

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
  }

  void setTab(int index) => state = state.copyWith(activeTab: index);

  void setSearchQuery(String query) =>
      state = state.copyWith(searchQuery: query.trim().toLowerCase());
}

final studioProvider =
    NotifierProvider<StudioNotifier, StudioState>(StudioNotifier.new);