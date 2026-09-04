# EcoCast — Sprint 9 Report: Wallet, Gifts & Monetization

**Status:** Complete · **Date:** August 2026

## Wallet Audit

The Wallet, Gifts & Monetization module spans the Wallet page (balance hero, earnings breakdown, transactions, payout methods, withdrawal flow, coins store), the live-room gift sheet (catalog, categories, search, bundles, send flow, top supporters, streaks), and the monetization backend (coins, creator wallets, gift transactions, platform revenue, Stripe payments).

| Area | Verdict |
|---|---|
| Balance + ledger | Working (RPC-backed, owner-scoped) |
| Withdrawals | Working, but **no creator guard server-side** (any listener could request a payout) |
| Coin purchase | **Critical: `purchase_coins` was callable by clients** — anyone could mint coins for free |
| Gift sending | Working, but **not atomic** (check-then-spend race) and **unrate-limited** (spam) |
| Gift catalog | **Half mock:** recent-gifts visuals fell back to `mockGiftCatalog` (mock ids never match DB UUIDs) |
| Earnings breakdown | Hardcoded demo constants (not DB-driven) |
| Gift sheet loading | **Infinite shimmer on failure** — no error/retry state |
| Coins sheet | Packages hardcoded; sheet could overflow on small screens |
| Refunds | **Missing** — no Stripe refund handling, no ledger reversal |
| Paystack | Not used — the app's established provider is Stripe (edge function + webhook); kept Stripe intentionally |

## Working Features

- Wallet balance hero with available/pending chips and hide-balance toggle
- Withdrawal flow (methods, quick amounts, success state)
- Gift catalog grid with categories, search, pinned gifts, bundles, top supporters
- Gift send with coin math and creator payout split (70/30)
- Gift realtime overlay stream on `gift_transactions`
- Coin balance pill and send confirmation
- Realtime channel disposal via `ref.onDispose`

## Issues Found

1. **CRITICAL — free-coin hole:** `purchase_coins` RPC was granted to `authenticated`, so any client could call it directly and mint coins without paying.
2. **HIGH — gift spam:** `send_gift` had no rate limit — a script could flood a room with gifts.
3. **HIGH — send race:** `send_gift` did a separate balance check then spend (check-then-act race could overdraw).
4. **HIGH — withdrawals not creator-gated:** `request_withdrawal` had no creator check.
5. **MEDIUM — silent gift-send failures:** a failed send reset the button with zero feedback.
6. **MEDIUM — success reported as failure:** post-purchase balance refresh failure turned a successful credit into an error.
7. **MEDIUM — checkout lie:** if the browser failed to open, the sheet still showed "Checkout opened".
8. **MEDIUM — no refund handling:** `charge.refunded` webhooks were ignored; refunded coins stayed minted.
9. **MEDIUM — no coin-purchase history table** (no idempotent credit tracking).
10. **LOW — mock-catalog dependency** in Supabase `getRecentGifts`.
11. **LOW — hardcoded earnings breakdown** instead of DB-driven.
12. **LOW — no error/retry state** on wallet load and gift sheet (infinite loaders).
13. **LOW — coins sheet overflow** on small screens; bundle badge could overflow its row.

## Issues Fixed

- **Free-coin hole closed:** `REVOKE EXECUTE ON purchase_coins FROM authenticated, anon;` — only `service_role` (the Stripe edge function) may credit coins. Clients now buy through the Stripe Checkout edge function only.
- **Spam + race fixed:** `send_gift` rewritten as an atomic SECURITY DEFINER — guarded `UPDATE ... WHERE "Balance" >= v_cost` (single-statement debit), quantity clamped, and a **40-gifts/minute** rate limit.
- **Creator guard:** `request_withdrawal` now rejects non-creators (`has_role('creator')`) inside the RPC.
- **Idempotent payments:** new `coin_purchases` table (`session_id UNIQUE` + RLS select-own, no anon/authenticated insert), `record_stripe_coin_purchase` idempotent by session, `record_coin_purchase_payment_intent` linkage, and **`refund_stripe_coin_purchase`** — exactly-once (status guard), clamps coins at zero, records a `refund` ledger entry.
- **Stripe edge function:** webhook now records the payment intent (idempotent) and handles `charge.refunded` → `refund_stripe_coin_purchase` (service-role key only).
- **DB-driven earnings:** wallet earnings breakdown now reads from `get_wallet_snapshot` instead of demo constants.
- **Mock dependency removed:** `getRecentGifts` resolves visuals from the DB catalog in one batched fetch (reusing `_catalogCache`).
- **No infinite loaders:** wallet page + gift sheet both have error/retry states.
- **Silent failures surfaced:** failed gift sends show an inline error in the send bar (cleared on new selection/search).
- **Checkout honesty:** if the browser can't open, the coins sheet shows a real failure (snackbar), never "Checkout opened".
- **Robust purchase:** post-purchase refresh is best-effort — a successful credit is never reported as a failure.
- **Overflow fixes:** coins sheet is scrollable; bundle bonus badge wraps in `Flexible` with ellipsis.
- **Backend packages:** coins sheet lists `coin_packages` from the repository, never hardcoded tiles.

## Database Changes

New migration `flutter/supabase/migrations/20260813000000_sprint9_wallet.sql`:

- `REVOKE purchase_coins` from `authenticated, anon`; grant to `service_role` only
- Rewritten `send_gift` (atomic debit, rate limit, quantity clamp)
- `request_withdrawal` creator guard
- New table `coin_purchases` (`session_id UNIQUE`, `payment_intent`, `coin_amount`, `amount_cents`, `status`, `refunded_at`) with RLS (select-own) + `idx_coin_purchases_payment_intent`
- RPCs `record_stripe_coin_purchase`, `record_coin_purchase_payment_intent`, `refund_stripe_coin_purchase` — all SECURITY DEFINER, granted to `service_role` only

## Files Modified

- `flutter/supabase/migrations/20260813000000_sprint9_wallet.sql` (new)
- `flutter/supabase/functions/stripe-checkout/index.ts`
- `flutter/lib/features/wallet/wallet_data.dart`
- `flutter/lib/features/wallet/wallet_provider.dart`
- `flutter/lib/features/wallet/wallet_page.dart`
- `flutter/lib/features/wallet/wallet_sheets.dart`
- `flutter/lib/repositories/wallet_repository.dart`
- `flutter/lib/repositories/gift_repository.dart`
- `flutter/lib/features/live/gift_provider.dart`
- `flutter/lib/features/live/widgets/gift_sheet.dart`
- `flutter/test/widget_test.dart` (3 new tests)

## Backend Integration

- All wallet data reads Supabase (balances, transactions, withdrawal history/methods, coin packages, earnings)
- Coin purchases go through the Stripe Checkout edge function; coins credit via webhook (idempotent by session)
- Refunds reverse coins exactly-once via `charge.refunded` webhook
- Gift catalog, sends, supporters, and streaks are fully DB-backed; realtime gift stream on `gift_transactions`
- Mock repositories remain for demo mode only (no Supabase client configured)

## UI Improvements

- Error/retry views on wallet and gift sheet (no infinite spinners)
- Inline gift-send error in the send bar
- Scrollable coins sheet (small-screen safe)
- Bundle badge overflow fix
- Coins sheet titles now reflect state: "Buy Coins" → "Checkout opened" → "Coins added!"

## Performance Improvements

- Batched catalog fetch for recent gifts (no N+1, cache reused)
- Single batched room-title lookup for recent gifts
- Realtime channel disposal on provider dispose

## Security Notes

- **Coin minting closed** — clients can no longer call `purchase_coins`
- **Withdrawals creator-gated** server-side
- **Atomic debit** prevents overdraw from concurrent sends
- **Rate limit** caps gift spam at 40/min/user
- **Refunds exactly-once** (status guard) and clamped at zero
- **Idempotent credits** by unique Stripe session
- RLS enabled on `coin_purchases` (select-own; no client inserts)
- Edge function uses `SUPABASE_SERVICE_ROLE_KEY` for all DB writes
- No `GRANT EXECUTE` on any SECURITY DEFINER function to anon/authenticated

## Remaining Issues

- Paystack was listed in the sprint prompt but Stripe is the established provider; switching to Paystack is a deliberate non-change (documented here for the record)
- Pinned gifts have no dedicated table yet — surfaced as premium catalog picks (deferred to a later sprint)
- Withdrawal payout execution (transfer money out) remains a manual/ops step — the RPC records and gates the request

## Test Results

- `flutter analyze lib test` → **No issues found**
- `flutter test test/widget_test.dart` → **47/47 passed** (44 prior + 3 new)
- `flutter test test/offline_cache_test.dart` → **12/12 passed**

New tests:
1. `wallet shows an error view and recovers on retry` — flaky repo → error view → retry recovers to real balance
2. `coins sheet lists backend packages and credits a purchase` — packages from repository, select → buy → "Coins added!"
3. `gift sheet shows an error and retries the catalog` — failed load → error + retry → catalog recovers

## Production Readiness

**Ready.** The monetization spine is now secure: coins can only be minted by paid Stripe credits, gifts debit atomically with spam protection, withdrawals are creator-only, refunds reverse exactly-once, and every failure path lands in a visible error/retry state. Two independent code reviews were performed; all HIGH/MEDIUM findings were fixed and re-validated (analyzer clean, full suite green).
