import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_blur.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass.dart';
import '../../../core/theme/app_gradients.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../features/wallet/wallet_provider.dart';
import '../../../features/wallet/wallet_sheets.dart';
import '../../../repositories/authentication_repository.dart';
import '../../../repositories/podcast_repository.dart' show photoIdFromUrl;
import '../gift_data.dart';
import '../gift_provider.dart';
import '../live_data.dart';
import '../live_room_telemetry_provider.dart';

// ═══════════════════════════════════════════════════════════════════
// Premium gift sheet — the heart of the gifting experience.
//
// Opens via [showGiftSheet] from the live room HUD. Features:
//   • Coin balance pill
//   • Search bar
//   • Horizontal category filter
//   • Popular / Recently Used / Pinned sections
//   • Gift grid with price badges
//   • Gift animation preview on tap
//   • Send confirmation with streak/combo info
// ═══════════════════════════════════════════════════════════════════

/// Opens the premium gift sheet for the given [roomId]. [recipientName] is
/// the room host's display name (never a placeholder).
void showGiftSheet(
  BuildContext context, {
  required int roomId,
  String recipientName = 'Host',
  String? recipientId,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _GiftSheetHost(
      roomId: roomId,
      recipientName: recipientName,
      recipientId: recipientId,
    ),
  );
}

// ── Glass spec for the gift sheet (matches React `gift-sheet` class) ──

final GlassSpec _sheetGlass = GlassSpec(
  background: AppColors.glassSheetBackground,
  blurSigma: AppBlur.sheet,
  saturation: AppBlur.saturationGlass,
  borderColor: Color(0x1FFFFFFF),
);

// ═══════════════════════════════════════════════════════════════════
// Host widget — loads the catalog on mount, wraps in glass.
// ═══════════════════════════════════════════════════════════════════

class _GiftSheetHost extends ConsumerStatefulWidget {
  const _GiftSheetHost({
    required this.roomId,
    this.recipientName = 'Host',
    this.recipientId,
  });

  final int roomId;
  final String recipientName;
  final String? recipientId;

  @override
  ConsumerState<_GiftSheetHost> createState() => _GiftSheetHostState();
}

class _GiftSheetHostState extends ConsumerState<_GiftSheetHost> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  /// Recipient chosen in the sheet — the host by default, but every speaker on
  /// stage can be gifted individually. Null means "use the room host".
  String? _recipientId;
  String? _recipientName;

  String get _activeRecipientName => _recipientName ?? widget.recipientName;
  String? get _activeRecipientId => _recipientId ?? widget.recipientId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(giftProvider.notifier).loadCatalog();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(giftProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          return GlassContainer(
            spec: _sheetGlass,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.xxl),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.xxl),
              ),
              child: Column(
                children: [
                  // ── Drag handle ──────────────────────────────
                  _buildDragHandle(),
                  // ── Balance + search ─────────────────────────
                  _buildHeader(state),
                  // ── Scrollable content ───────────────────────
                  Expanded(
                    child: state.isLoading
                        ? const _LoadingShimmer()
                        : state.error != null && state.catalog.isEmpty
                            ? _ErrorRetry(
                                message: state.error!,
                                onRetry: () => ref
                                    .read(giftProvider.notifier)
                                    .loadCatalog(),
                              )
                            : _buildContent(state, scrollController),
                  ),
                  // ── Send bar (sticky) ────────────────────────
                  if (state.selectedGift != null)
                    _buildSendBar(state, bottom),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDragHandle() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(AppRadius.micro),
        ),
      ),
    );
  }

  /// Recipient picker: host by default, plus everyone currently on stage.
  /// Hidden when the host is the only possible recipient.
  Widget _buildRecipientRow() {
    final speakers = ref.watch(liveRoomTelemetryProvider).stats?.speakers ??
        const <LiveSpeaker>[];
    final others = [
      for (final s in speakers)
        if (s.id != widget.recipientId) s,
    ];
    if (others.isEmpty) return const SizedBox.shrink();

    final entries = <({String? id, String name})>[
      (id: widget.recipientId, name: widget.recipientName),
      for (final s in others) (id: s.id, name: s.name),
    ];

    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final entry = entries[index];
          final selected = index == 0 ? _recipientId == null : _recipientId == entry.id;
          return GestureDetector(
            onTap: () => setState(() {
              if (index == 0) {
                _recipientId = null;
                _recipientName = null;
              } else {
                _recipientId = entry.id;
                _recipientName = entry.name;
              }
            }),
            behavior: HitTestBehavior.opaque,
            child: Semantics(
              button: true,
              selected: selected,
              label: 'Send gift to ${entry.name}',
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.mPlus,
                  vertical: AppSpacing.xsPlus,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.eco.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(AppRadius.circle),
                  border: Border.all(
                    color: selected
                        ? AppColors.eco.withValues(alpha: 0.5)
                        : Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (index == 0)
                      const Padding(
                        padding: EdgeInsets.only(right: AppSpacing.xs),
                        child: Icon(
                          Icons.star_rounded,
                          size: 11,
                          color: AppColors.amber,
                        ),
                      ),
                    Text(
                      entry.name,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? AppColors.onImage
                            : AppColors.onImageSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(GiftSheetState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.s,
      ),
      child: Column(
        children: [
          // ── Title + balance pill ────────────────────────────
          Row(
            children: [
              const Text(
                'Send a Gift',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.section,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onImage,
                ),
              ),
              const Spacer(),
              _BalancePill(balance: state.balance),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          // ── Recipient picker ────────────────────────────────
          _buildRecipientRow(),
          const SizedBox(height: AppSpacing.m),
          // ── Search bar ──────────────────────────────────────
          _SearchBar(
            controller: _searchController,
            onChanged: ref.read(giftProvider.notifier).search,
          ),
        ],
      ),
    );
  }

  Widget _buildContent(GiftSheetState state, ScrollController scrollController) {
    return CustomScrollView(
      controller: scrollController,
      slivers: [
        // ── Category filter ───────────────────────────────────
        SliverToBoxAdapter(
          child: _CategoryFilter(
            selected: state.selectedCategory,
            onSelect: ref.read(giftProvider.notifier).selectCategory,
          ),
        ),

        // ── Pinned gifts ──────────────────────────────────────
        if (state.pinnedGifts.isNotEmpty && state.searchQuery.isEmpty) ...[
          const SliverToBoxAdapter(child: _SectionLabel(label: 'PINNED')),
          SliverToBoxAdapter(
            child: _PinnedRow(
              pinned: state.pinnedGifts,
              selectedId: state.selectedGift?.id,
              onSelect: ref.read(giftProvider.notifier).selectGift,
            ),
          ),
        ],

        // ── Combo bundles ─────────────────────────────────────
        if (state.bundles.isNotEmpty && state.searchQuery.isEmpty) ...[
          const SliverToBoxAdapter(child: _SectionLabel(label: 'COMBO DEALS')),
          SliverToBoxAdapter(
            child: _BundleRow(
              bundles: state.bundles,
              onSelect: (bundle) {
                final gifts =
                    state.catalog.where((g) => g.id == bundle.giftId).toList();
                if (gifts.isEmpty) return;
                final notifier = ref.read(giftProvider.notifier);
                notifier.selectGift(gifts.first);
                // Send immediately with the bundle quantity — the RPC handles
                // the coin math; the combo multiplier reflects the quantity.
                notifier.sendGift(
                  widget.roomId,
                  quantity: bundle.quantity,
                  senderAvatar: _myAvatar(ref),
                  recipientName: _activeRecipientName,
                  recipientId: _activeRecipientId,
                );
              },
            ),
          ),
        ],

        // ── Gift grid ─────────────────────────────────────────
        SliverToBoxAdapter(
          child: _SectionLabel(
            label: state.searchQuery.isNotEmpty
                ? 'SEARCH RESULTS'
                : 'ALL GIFTS',
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: AppSpacing.s,
              crossAxisSpacing: AppSpacing.s,
              childAspectRatio: 0.78,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final gift = state.filteredCatalog[index];
                return _GiftTile(
                  gift: gift,
                  selected: state.selectedGift?.id == gift.id,
                  onTap: () =>
                      ref.read(giftProvider.notifier).selectGift(gift),
                );
              },
              childCount: state.filteredCatalog.length,
            ),
          ),
        ),

        // ── Recently used ─────────────────────────────────────
        if (state.recentGifts.isNotEmpty && state.searchQuery.isEmpty) ...[
          const SliverToBoxAdapter(child: _SectionLabel(label: 'RECENTLY USED')),
          SliverToBoxAdapter(
            child: _RecentRow(
              recent: state.recentGifts,
              onSelect: (recent) {
                final gift = state.catalog
                    .where((g) => g.id == recent.giftId)
                    .firstOrNull;
                if (gift != null) {
                  ref.read(giftProvider.notifier).selectGift(gift);
                }
              },
            ),
          ),
        ],

        // ── Top supporters ────────────────────────────────────
        if (state.topSupporters.isNotEmpty && state.searchQuery.isEmpty) ...[
          const SliverToBoxAdapter(
            child: _SectionLabel(label: 'TOP SUPPORTERS'),
          ),
          SliverToBoxAdapter(
            child: _SupportersRow(supporters: state.topSupporters),
          ),
        ],

        // ── Bottom padding ────────────────────────────────────
        const SliverToBoxAdapter(
          child: SizedBox(height: AppSpacing.xxxl),
        ),
      ],
    );
  }

  Widget _buildSendBar(GiftSheetState state, double bottomPadding) {
    final gift = state.selectedGift!;
    final canAfford = state.balance >= gift.price;

    // A failed send surfaces inline (never silent) and clears when the user
    // picks another gift or sends again.
    final sendError = state.error;

    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.m,
        AppSpacing.xl,
        bottomPadding + AppSpacing.m,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (sendError != null) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 14,
                    color: AppColors.coral,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      sendError,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w600,
                        color: AppColors.coral,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Row(
        children: [
          // ── Selected gift preview ───────────────────────────
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: gift.color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(
                color: gift.color.withValues(alpha: 0.4),
              ),
            ),
            child: Icon(gift.icon, color: gift.color, size: 22),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  gift.name,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImage,
                  ),
                ),
                Text(
                  '${gift.price} coins',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: canAfford
                        ? AppColors.ecoLight
                        : AppColors.coral,
                  ),
                ),
              ],
            ),
          ),
          // ── Send button (or top-up when coins run out) ──────
          _SendButton(
            gift: gift,
            canAfford: canAfford,
            isSending: state.isSending,
            onTap: canAfford && !state.isSending
                ? () => ref.read(giftProvider.notifier).sendGift(
                      widget.roomId,
                      quantity: 1,
                      senderAvatar: _myAvatar(ref),
                      recipientName: _activeRecipientName,
                      recipientId: _activeRecipientId,
                    )
                : null,
            onTopUp: () {
              // Insufficient credits → open the purchase-only coins sheet
              // (deposit only — no withdrawal, ever, in the gift flow). The
              // gift sheet closes so the user can buy coins, then they
              // return and the refreshed balance shows in the pill.
              Navigator.of(context).pop();
              _openTopUp(context, ref);
            },
          ),
        ],
      ),
      ],
    ),
  );
  }
}

/// Opens the purchase-only coins sheet (deposit only) so the user can top
/// up their balance to afford the gift. Mirrors the wallet's own top-up flow
/// but never exposes withdrawal — coins bought here cannot be cashed out.
Future<void> _openTopUp(BuildContext context, WidgetRef ref) async {
  final notifier = ref.read(walletProvider.notifier);
  if (ref.read(walletProvider).balance == null) {
    await notifier.load();
  }
  if (!context.mounted) return;
  final balance = ref.read(walletProvider).balance;
  if (balance == null) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => WalletCoinsSheet(
      balance: balance,
      // Shared checkout launch — demo credits immediately, production opens
      // the Stripe Checkout session in the browser (same helper as the
      // wallet's "Add Coins").
      onPurchase: (coins, amountCents) =>
          openCoinCheckout(ref, coins: coins, amountCents: amountCents),
      onPurchaseMobileMoney: (coins, provider, phone) =>
          notifier.purchaseCoinsMobileMoney(
        coins: coins,
        provider: provider,
        phone: phone,
      ),
    ),
  );
}

/// The signed-in user's avatar photo-id (used on the local gift event).
String _myAvatar(WidgetRef ref) {
  final user = ref.read(currentUserProvider);
  return photoIdFromUrl(user?.avatarUrl ?? '');
}

// ═══════════════════════════════════════════════════════════════════
// Sub-widgets
// ═══════════════════════════════════════════════════════════════════

/// Coin balance pill — gold gradient with diamond icon.
class _BalancePill extends StatelessWidget {
  const _BalancePill({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.mPlus,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0x12),
        borderRadius: BorderRadius.circular(AppRadius.circle),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.diamond_rounded,
            size: 14,
            color: AppColors.gold,
          ),
          const SizedBox(width: 4),
          Text(
            '$balance',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              fontWeight: FontWeight.w700,
              color: AppColors.gold,
            ),
          ),
        ],
      ),
    );
  }
}

/// Search bar with glass background.
class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 18,
            color: Colors.white.withValues(alpha: 0.4),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: AppColors.onImage,
              ),
              decoration: InputDecoration(
                hintText: 'Search gifts...',
                hintStyle: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                isDense: true,
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: Colors.white.withValues(alpha: 0.4),
              ),
            ),
        ],
      ),
    );
  }
}

/// Horizontal category filter chips.
class _CategoryFilter extends StatelessWidget {
  const _CategoryFilter({required this.selected, required this.onSelect});

  final GiftCategory? selected;
  final ValueChanged<GiftCategory?> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        itemCount: GiftCategory.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final cat = GiftCategory.values[index];
          final isSelected = cat == selected;
          return GestureDetector(
            onTap: () => onSelect(cat),
            child: AnimatedContainer(
              duration: AppAnimations.toggle,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.mPlus,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.eco.withValues(alpha: 0x1F / 255)
                    : Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(AppRadius.circle),
                border: Border.all(
                  color: isSelected
                      ? AppColors.eco.withValues(alpha: 0.5)
                      : Colors.white.withValues(alpha: 0.1),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    cat.icon,
                    size: 14,
                    color: isSelected
                        ? AppColors.ecoLight
                        : AppColors.onImageTertiary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    cat.label,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? AppColors.ecoLight
                          : AppColors.onImageSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Section label — uppercase micro text with faded color.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.l,
        AppSpacing.xl,
        AppSpacing.s,
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w700,
          letterSpacing: AppTypography.trackingWidest,
          color: AppColors.onImageTertiary,
        ),
      ),
    );
  }
}

/// Single gift tile — icon + name + price badge.
class _GiftTile extends StatelessWidget {
  const _GiftTile({
    required this.gift,
    required this.selected,
    required this.onTap,
  });

  final Gift gift;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        decoration: BoxDecoration(
          color: selected
              ? gift.color.withValues(alpha: 0x1A / 255)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: selected
                ? gift.color.withValues(alpha: 0.5)
                : Colors.white.withValues(alpha: 0.08),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // ── Gift icon ─────────────────────────────────────
            AnimatedScale(
              scale: selected ? 1.15 : 1.0,
              duration: AppAnimations.press,
              child: Icon(
                gift.icon,
                size: 26,
                color: selected ? gift.color : AppColors.onImageSecondary,
              ),
            ),
            const SizedBox(height: 4),
            // ── Name ──────────────────────────────────────────
            Text(
              gift.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.onImage : AppColors.onImageTertiary,
              ),
            ),
            const SizedBox(height: 2),
            // ── Price badge ───────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 5,
                vertical: 1,
              ),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.xs),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.diamond_rounded,
                    size: 8,
                    color: AppColors.gold,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '${gift.price}',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onImageTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pinned gifts horizontal row.
class _PinnedRow extends StatelessWidget {
  const _PinnedRow({
    required this.pinned,
    required this.selectedId,
    required this.onSelect,
  });

  final List<PinnedGift> pinned;
  final String? selectedId;
  final ValueChanged<Gift> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 90,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        itemCount: pinned.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final p = pinned[index];
          return GestureDetector(
            onTap: () => onSelect(p.gift),
            child: Container(
              width: 80,
              padding: const EdgeInsets.all(AppSpacing.s),
              decoration: BoxDecoration(
                color: p.gift.color.withValues(alpha: 0x10 / 255),
                borderRadius: BorderRadius.circular(AppRadius.m),
                border: Border.all(
                  color: p.gift.color.withValues(alpha: 0x25),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(p.gift.icon, size: 24, color: p.gift.color),
                  const SizedBox(height: 4),
                  Text(
                    p.gift.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w600,
                      color: p.gift.color,
                    ),
                  ),
                  if (p.note != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      p.note!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 9,
                        color: AppColors.onImageTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Combo bundle horizontal row.
class _BundleRow extends StatelessWidget {
  const _BundleRow({required this.bundles, required this.onSelect});

  final List<GiftBundle> bundles;
  final ValueChanged<GiftBundle> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        itemCount: bundles.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final b = bundles[index];
          return GestureDetector(
            onTap: () => onSelect(b),
            child: Container(
              width: 120,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.m,
                vertical: AppSpacing.s,
              ),
              decoration: BoxDecoration(
                gradient: AppGradients.giftButton,
                borderRadius: BorderRadius.circular(AppRadius.m),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.name,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onImage,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(
                        Icons.diamond_rounded,
                        size: 10,
                        color: AppColors.gold,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${b.totalPrice}',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.micro,
                          fontWeight: FontWeight.w700,
                          color: AppColors.gold,
                        ),
                      ),
                      const Spacer(),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.eco.withValues(alpha: 0x30 / 255),
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                          ),
                          child: Text(
                            b.bonusText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ecoLight,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Recently used gifts horizontal row.
class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.recent, required this.onSelect});

  final List<RecentGift> recent;
  final ValueChanged<RecentGift> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        itemCount: recent.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final r = recent[index];
          return GestureDetector(
            onTap: () => onSelect(r),
            child: Container(
              width: 70,
              padding: const EdgeInsets.all(AppSpacing.s),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(AppRadius.m),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(r.icon, size: 22, color: r.color),
                  const SizedBox(height: 4),
                  Text(
                    r.giftName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w600,
                      color: AppColors.onImageSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Top supporters horizontal row.
class _SupportersRow extends StatelessWidget {
  const _SupportersRow({required this.supporters});

  final List<TopSupporter> supporters;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        itemCount: supporters.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.m),
        itemBuilder: (context, index) {
          final s = supporters[index];
          final isTop3 = s.rank <= 3;
          final rankColor = switch (s.rank) {
            1 => AppColors.gold,
            2 => AppColors.onImageSecondary,
            3 => const Color(0xFFCD7F32),
            _ => AppColors.onImageTertiary,
          };

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: isTop3 ? 44 : 38,
                    height: isTop3 ? 44 : 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: rankColor, width: 2),
                      boxShadow: isTop3
                          ? [
                              BoxShadow(
                                color: rankColor.withValues(alpha: 0.3),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                    child: CircleAvatar(
                      radius: isTop3 ? 19 : 16,
                      backgroundColor: Colors.white.withValues(alpha: 0.1),
                      child: Text(
                        s.userName[0],
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: isTop3 ? 16 : 13,
                          fontWeight: FontWeight.w700,
                          color: rankColor,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: rankColor,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '${s.rank}',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                s.userName.split(' ').first,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w600,
                  color: isTop3
                      ? AppColors.onImage
                      : AppColors.onImageTertiary,
                ),
              ),
              Text(
                '${s.totalCoins} coins',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onImageTertiary,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Send button with gradient and loading state.
class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.gift,
    required this.canAfford,
    required this.isSending,
    required this.onTap,
    this.onTopUp,
  });

  final Gift gift;
  final bool canAfford;
  final bool isSending;
  final VoidCallback? onTap;

  /// Opens the wallet top-up flow when the balance can't cover the gift.
  final VoidCallback? onTopUp;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap ?? (canAfford ? null : onTopUp),
      child: AnimatedContainer(
        duration: AppAnimations.toggle,
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        decoration: BoxDecoration(
          gradient: canAfford ? AppGradients.giftButton : null,
          color: canAfford ? null : Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.circle),
          border: Border.all(
            color: canAfford
                ? AppColors.gold.withValues(alpha: 0.4)
                : Colors.white.withValues(alpha: 0.15),
          ),
        ),
        child: Center(
          child: isSending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.gold,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.send_rounded,
                      size: 16,
                      color: AppColors.gold,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      canAfford ? 'Send' : 'Add coins',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w700,
                        color: canAfford
                            ? AppColors.gold
                            : AppColors.onImageTertiary,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Loading shimmer placeholder.
class _LoadingShimmer extends StatelessWidget {
  const _LoadingShimmer();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.eco.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            'Loading gifts...',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: AppColors.onImageTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Error state with retry — shown when the catalog fails to load so the
/// sheet never sits on an infinite spinner.
class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 36,
              color: AppColors.onImageTertiary,
            ),
            const SizedBox(height: AppSpacing.m),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                color: AppColors.onImageSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            GestureDetector(
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                  vertical: AppSpacing.s,
                ),
                decoration: BoxDecoration(
                  gradient: AppGradients.giftButton,
                  borderRadius: BorderRadius.circular(AppRadius.circle),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onImage,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
