library;

/// State management for Creator Analytics.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/creator_analytics_repository.dart';
import 'analytics_data.dart';

class CreatorAnalyticsState {
  const CreatorAnalyticsState({
    this.dashboard,
    this.isLoading = true,
    this.selectedRange = 'weekly',
    this.error,
  });

  final CreatorAnalyticsDashboard? dashboard;
  final bool isLoading;
  final String selectedRange;

  /// Non-null when the last load failed (drives the error + retry view).
  final String? error;

  CreatorAnalyticsState copyWith({
    CreatorAnalyticsDashboard? dashboard,
    bool? isLoading,
    String? selectedRange,
    String? error,
  }) {
    return CreatorAnalyticsState(
      dashboard: dashboard ?? this.dashboard,
      isLoading: isLoading ?? this.isLoading,
      selectedRange: selectedRange ?? this.selectedRange,
      error: error,
    );
  }
}

class CreatorAnalyticsNotifier extends Notifier<CreatorAnalyticsState> {
  @override
  CreatorAnalyticsState build() {
    return const CreatorAnalyticsState();
  }

  CreatorAnalyticsRepository get _repo =>
      ref.read(creatorAnalyticsRepositoryProvider);

  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final dashboard =
          await _repo.getDashboardForRange(state.selectedRange);
      state = state.copyWith(dashboard: dashboard, isLoading: false);
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        error: 'Could not load analytics. Check your connection and try again.',
      );
    }
  }

  void selectRange(String range) {
    state = state.copyWith(selectedRange: range);
    load();
  }
}

final creatorAnalyticsProvider =
    NotifierProvider<CreatorAnalyticsNotifier, CreatorAnalyticsState>(
  CreatorAnalyticsNotifier.new,
);
