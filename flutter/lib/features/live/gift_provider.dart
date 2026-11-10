import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/gift_repository.dart';
import 'gift_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Gift provider — manages the gift sheet state: balance, catalog,
// search, category filter, selected gift, send flow, and streaks.
// ═══════════════════════════════════════════════════════════════════

class GiftSheetState {
  const GiftSheetState({
    this.balance = 0,
    this.catalog = const [],
    this.filteredCatalog = const [],
    this.recentGifts = const [],
    this.pinnedGifts = const [],
    this.topSupporters = const [],
    this.giftStreaks = const [],
    this.bundles = const [],
    this.selectedCategory,
    this.selectedGift,
    this.searchQuery = '',
    this.isSending = false,
    this.sendResult,
    this.isLoading = true,
    this.showConfirmation = false,
    this.showAnimation = false,
    this.lastSentGift,
    this.error,
  });

  final int balance;
  final List<Gift> catalog;
  final List<Gift> filteredCatalog;
  final List<RecentGift> recentGifts;
  final List<PinnedGift> pinnedGifts;
  final List<TopSupporter> topSupporters;
  final List<GiftStreak> giftStreaks;
  final List<GiftBundle> bundles;
  final GiftCategory? selectedCategory;
  final Gift? selectedGift;
  final String searchQuery;
  final bool isSending;
  final GiftSendResult? sendResult;
  final bool isLoading;
  final bool showConfirmation;
  final bool showAnimation;
  final GiftEvent? lastSentGift;

  /// Human-readable load/send error (null when healthy).
  final String? error;

  GiftSheetState copyWith({
    int? balance,
    List<Gift>? catalog,
    List<Gift>? filteredCatalog,
    List<RecentGift>? recentGifts,
    List<PinnedGift>? pinnedGifts,
    List<TopSupporter>? topSupporters,
    List<GiftStreak>? giftStreaks,
    List<GiftBundle>? bundles,
    GiftCategory? Function()? selectedCategory,
    Gift? Function()? selectedGift,
    String? searchQuery,
    bool? isSending,
    GiftSendResult? Function()? sendResult,
    bool? isLoading,
    bool? showConfirmation,
    bool? showAnimation,
    GiftEvent? Function()? lastSentGift,
    String? Function()? error,
  }) {
    return GiftSheetState(
      balance: balance ?? this.balance,
      catalog: catalog ?? this.catalog,
      filteredCatalog: filteredCatalog ?? this.filteredCatalog,
      recentGifts: recentGifts ?? this.recentGifts,
      pinnedGifts: pinnedGifts ?? this.pinnedGifts,
      topSupporters: topSupporters ?? this.topSupporters,
      giftStreaks: giftStreaks ?? this.giftStreaks,
      bundles: bundles ?? this.bundles,
      selectedCategory:
          selectedCategory != null ? selectedCategory() : this.selectedCategory,
      selectedGift:
          selectedGift != null ? selectedGift() : this.selectedGift,
      searchQuery: searchQuery ?? this.searchQuery,
      isSending: isSending ?? this.isSending,
      sendResult: sendResult != null ? sendResult() : this.sendResult,
      isLoading: isLoading ?? this.isLoading,
      showConfirmation: showConfirmation ?? this.showConfirmation,
      showAnimation: showAnimation ?? this.showAnimation,
      lastSentGift: lastSentGift != null ? lastSentGift() : this.lastSentGift,
      error: error != null ? error() : this.error,
    );
  }
}

class GiftNotifier extends Notifier<GiftSheetState> {
  GiftRepository get _repo => ref.read(giftRepositoryProvider);

  @override
  GiftSheetState build() {
    ref.onDispose(() {});
    return const GiftSheetState();
  }

  /// Load all initial data. Any failure lands in [GiftSheetState.error]
  /// instead of leaving the sheet stuck on the loading shimmer.
  Future<void> loadCatalog() async {
    state = state.copyWith(isLoading: true, error: () => null);
    try {
      final results = await Future.wait([
        _repo.getBalance(),
        _repo.getGiftCatalog(),
        _repo.getRecentGifts(),
        _repo.getPinnedGifts(),
        _repo.getGiftBundles(),
      ]);

      final balance = results[0] as int;
      final catalog = results[1] as List<Gift>;
      final recent = results[2] as List<RecentGift>;
      final pinned = results[3] as List<PinnedGift>;
      final bundles = results[4] as List<GiftBundle>;

      state = state.copyWith(
        balance: balance,
        catalog: catalog,
        filteredCatalog: catalog,
        recentGifts: recent,
        pinnedGifts: pinned,
        bundles: bundles,
        isLoading: false,
        error: () => null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: () => 'Could not load gifts. Check your connection and try again.',
      );
    }
  }

  /// Filter by category.
  void selectCategory(GiftCategory? category) {
    if (category == state.selectedCategory) {
      category = null; // toggle off
    }
    final filtered = category == null
        ? state.catalog
        : state.catalog.where((g) => g.category == category).toList();

    state = state.copyWith(
      selectedCategory: () => category,
      filteredCatalog: filtered,
      error: () => null,
    );
  }

  /// Search gifts.
  void search(String query) {
    final q = query.toLowerCase();
    final filtered = q.isEmpty
        ? (state.selectedCategory == null
            ? state.catalog
            : state.catalog
                .where((g) => g.category == state.selectedCategory)
                .toList())
        : state.catalog
            .where((g) =>
                g.name.toLowerCase().contains(q) ||
                g.category.name.contains(q))
            .toList();

    state = state.copyWith(
      searchQuery: query,
      filteredCatalog: filtered,
      error: () => null,
    );
  }

  /// Select a gift for preview / confirmation.
  void selectGift(Gift? gift) {
    state = state.copyWith(
      selectedGift: () => gift,
      showConfirmation: gift != null,
      sendResult: () => null,
      error: () => null,
    );
  }

  /// Show / hide confirmation panel.
  void toggleConfirmation(bool show) {
    state = state.copyWith(showConfirmation: show);
  }

  /// Send the selected gift.
  Future<void> sendGift(
    int roomId, {
    int quantity = 1,
    String? senderAvatar,
    String? recipientName,
    String? recipientId,
  }) async {
    final gift = state.selectedGift;
    if (gift == null || state.isSending) return;

    state = state.copyWith(isSending: true, error: () => null);

    try {
      final result = await _repo.sendGift(
        roomId: roomId,
        giftId: gift.id,
        recipientId: recipientId ?? 'host',
        quantity: quantity,
      );

      state = state.copyWith(
        isSending: false,
        sendResult: () => result,
        balance: result.remainingBalance,
        showConfirmation: false,
        showAnimation: result.success,
        lastSentGift: () => result.success
            ? GiftEvent(
                id: 'local-${DateTime.now().millisecondsSinceEpoch}',
                gift: gift,
                senderName: 'You',
                senderAvatar: senderAvatar ?? '1534528741775-53994a69daeb',
                recipientName: recipientName ?? 'Host',
                quantity: quantity,
                timestamp: DateTime.now(),
                comboMultiplier: result.comboMultiplier,
              )
            : null,
        error: () => result.success ? null : 'Gift failed to send. Try again.',
      );
    } catch (e) {
      state = state.copyWith(
        isSending: false,
        error: () => 'Gift failed to send. Check your connection and try again.',
      );
    }
  }

  /// Dismiss the animation overlay.
  void dismissAnimation() {
    state = state.copyWith(
      showAnimation: false,
      lastSentGift: () => null,
    );
  }

  /// Reset the sheet state.
  void reset() {
    state = const GiftSheetState();
  }
}

final giftProvider =
    NotifierProvider<GiftNotifier, GiftSheetState>(GiftNotifier.new);
