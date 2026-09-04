-- ═════════════════════════════════════════════════════════════════════
-- Sprint 9 — Wallet, Gifts & Monetization
--
--   • REVOKE `purchase_coins` from authenticated clients — it let anyone
--     credit unlimited free coins by calling the RPC directly, bypassing
--     Stripe. Real purchases flow through the `stripe-checkout` Edge
--     Function webhook (`record_stripe_coin_purchase`, service-role only).
--   • `send_gift` — atomic coin debit (guarded UPDATE, no double-spend
--     race) + a per-user rate limit (fraud/spam prevention).
--   • `request_withdrawal` — creator-role guard.
--   • `coin_purchases` ledger — records Stripe sessions + payment intents
--     so `charge.refunded` webhooks can reverse coins exactly once.
--   • Refund RPCs — `record_coin_purchase_payment_intent` and
--     `refund_stripe_coin_purchase` (service-role only).
-- ═════════════════════════════════════════════════════════════════════

-- ── 1. Close the free-coin hole ────────────────────────────────────────
-- `purchase_coins` unconditionally credited the caller's balance; the app
-- never calls it anymore (Supabase mode goes through Stripe checkout).
-- Clients lose EXECUTE; the function stays for service-role use only.
REVOKE EXECUTE ON FUNCTION public.purchase_coins(integer) FROM authenticated, anon;
GRANT EXECUTE ON FUNCTION public.purchase_coins(integer) TO service_role;

-- ── 2. Atomic + rate-limited send_gift ─────────────────────────────────
CREATE OR REPLACE FUNCTION public.send_gift(p_room_id uuid, p_gift_id uuid, p_quantity integer DEFAULT 1)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
  v_gift public.gift_catalog%ROWTYPE;
  v_cost integer;
  v_creator_share numeric;
  v_platform_share numeric;
  v_creator_wallet_id uuid;
  v_txn_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF p_quantity IS NULL OR p_quantity < 1 THEN p_quantity := 1; END IF;

  -- Spam prevention: cap gift bursts per user (40/min).
  IF (SELECT count(*) FROM public.gift_transactions
      WHERE "FromUserId" = v_uid AND "CreatedAt" >= now() - interval '1 minute') >= 40 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'gift_rate_limit');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'room_missing'); END IF;
  SELECT * INTO v_gift FROM public.gift_catalog WHERE "Id" = p_gift_id AND "Status" = 'active';
  IF v_gift."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'gift_missing'); END IF;

  v_cost := v_gift."CoinCost" * p_quantity;

  -- Atomic debit: the guarded UPDATE prevents concurrent sends from both
  -- passing a balance check and overdrawing the wallet.
  PERFORM public.ensure_wallet();
  UPDATE public.coins
  SET "Balance" = "Balance" - v_cost,
      "TotalSpent" = "TotalSpent" + v_cost,
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = v_uid AND "Balance" >= v_cost;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'insufficient_coins');
  END IF;

  -- Split the full coin value 70/30 (creator/platform) so no gift value
  -- vanishes (the old `* 0.05` factor destroyed 95% of every gift).
  v_creator_share := round(v_cost * 0.70, 2);
  v_platform_share := round(v_cost * 0.30, 2);

  INSERT INTO public.gift_transactions ("Id", "FromUserId", "CreatorId", "GiftId", "RoomId",
                                        "CoinCost", "CreatorShare", "PlatformShare", "Status",
                                        "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_uid, v_room."HostCreatorId", v_gift."Id", p_room_id,
          v_cost, v_creator_share, v_platform_share, 'completed', now(), now())
  RETURNING "Id" INTO v_txn_id;

  UPDATE public.live_audio_rooms
  SET "GiftCount" = "GiftCount" + p_quantity, "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  -- Credit the creator's wallet.
  SELECT "Id" INTO v_creator_wallet_id FROM public.creator_wallets WHERE "CreatorId" = v_room."HostCreatorId";
  IF v_creator_wallet_id IS NULL THEN
    INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                        "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                        "MonthlyEarnings", "TotalGifts", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), v_room."HostCreatorId", 0, 0, 0, 0, 0, 0, 0, now(), now())
    RETURNING "Id" INTO v_creator_wallet_id;
  END IF;

  UPDATE public.creator_wallets
  SET "AvailableBalance" = "AvailableBalance" + v_creator_share,
      "LifetimeEarnings" = "LifetimeEarnings" + v_creator_share,
      "TodayEarnings" = "TodayEarnings" + v_creator_share,
      "WeeklyEarnings" = "WeeklyEarnings" + v_creator_share,
      "MonthlyEarnings" = "MonthlyEarnings" + v_creator_share,
      "TotalGifts" = "TotalGifts" + p_quantity,
      "TopGift" = CASE
        WHEN "TopGift" IS NULL OR v_gift."CoinCost" > (SELECT max(g."CoinCost") FROM public.gift_catalog g WHERE g."Name" = "TopGift")
        THEN v_gift."Name" ELSE "TopGift" END,
      "UpdatedAt" = now()
  WHERE "CreatorId" = v_room."HostCreatorId";

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_creator_wallet_id, v_uid, 'gift', v_creator_share,
          'Gift: ' || v_gift."Name" || ' x' || p_quantity, 'completed', now(), now());

  INSERT INTO public.platform_revenue ("Id", "TransactionId", "Amount", "SourceType", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_txn_id, v_platform_share, 'gift', now(), now());

  RETURN jsonb_build_object(
    'ok', true,
    'remaining_balance', (SELECT "Balance" FROM public.coins WHERE "UserId" = v_uid),
    'gift_id', v_gift."Id",
    'gift_name', v_gift."Name",
    'quantity', p_quantity,
    'creator_share', v_creator_share
  );
END;
$$;

-- ── 3. Creator guard on withdrawals ────────────────────────────────────
CREATE OR REPLACE FUNCTION public.request_withdrawal(p_amount numeric, p_method text, p_method_detail text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_wallet_id uuid;
  v_available numeric;
  v_withdrawal_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF p_amount IS NULL OR p_amount < 10 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'min_amount');
  END IF;

  -- Only creators (and admins) may cash out.
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = v_uid AND role IN ('creator', 'admin')) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_creator');
  END IF;

  PERFORM public.ensure_wallet();
  SELECT "Id", "AvailableBalance" INTO v_wallet_id, v_available
  FROM public.creator_wallets WHERE "CreatorId" = v_uid;
  IF v_available < p_amount THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'insufficient_funds');
  END IF;

  INSERT INTO public.withdrawals ("Id", "CreatorId", "WalletId", "Amount", "Status",
                                  "Note", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_uid, v_wallet_id, p_amount, 'pending', p_method_detail, now(), now())
  RETURNING "Id" INTO v_withdrawal_id;

  UPDATE public.creator_wallets
  SET "AvailableBalance" = "AvailableBalance" - p_amount,
      "PendingBalance" = "PendingBalance" + p_amount,
      "UpdatedAt" = now()
  WHERE "CreatorId" = v_uid;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_wallet_id, v_uid, 'withdrawal', p_amount,
          'Withdrawal to ' || COALESCE(p_method, 'account'), 'pending', now(), now());

  RETURN jsonb_build_object('ok', true, 'id', v_withdrawal_id, 'status', 'pending');
END;
$$;

-- ── 4. Purchase ledger + refunds ───────────────────────────────────────
-- One row per Stripe coin purchase so `charge.refunded` webhooks can find
-- the exact credit to reverse (exactly-once refunds).
CREATE TABLE IF NOT EXISTS public.coin_purchases (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  session_id text NOT NULL UNIQUE,
  payment_intent text,
  coin_amount integer NOT NULL,
  amount_cents integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'completed',
  refunded_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_coin_purchases_payment_intent
  ON public.coin_purchases (payment_intent);

ALTER TABLE public.coin_purchases ENABLE ROW LEVEL SECURITY;

-- Owners see their own purchase history; service-role does everything.
DROP POLICY IF EXISTS "coin_purchases_select_own" ON public.coin_purchases;
CREATE POLICY "coin_purchases_select_own" ON public.coin_purchases
  FOR SELECT TO authenticated USING (user_id = auth.uid());

GRANT SELECT ON public.coin_purchases TO authenticated;
GRANT ALL ON public.coin_purchases TO service_role;

-- Record the Stripe credit AND its ledger row (idempotent by session).
CREATE OR REPLACE FUNCTION public.record_stripe_coin_purchase(
  p_user_id uuid,
  p_coin_amount integer,
  p_stripe_session text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_coins_id uuid;
BEGIN
  IF p_user_id IS NULL THEN RAISE EXCEPTION 'Missing user'; END IF;
  IF p_coin_amount IS NULL OR p_coin_amount <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;
  IF p_stripe_session IS NULL OR p_stripe_session = '' THEN
    RAISE EXCEPTION 'Missing stripe session';
  END IF;

  -- Idempotency guard: the session id is recorded on the coin top-up.
  IF EXISTS (
    SELECT 1 FROM public.wallet_transactions
    WHERE "Description" = 'stripe:' || p_stripe_session
  ) THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  -- Ensure the coins + wallet rows exist for this user.
  INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased",
                            "TotalSpent", "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_user_id, 0, 0, 0, 0, 'USD', now(), now(), now())
  ON CONFLICT ("UserId") DO NOTHING;
  INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                      "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                      "MonthlyEarnings", "TotalGifts", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_user_id, 0, 0, 0, 0, 0, 0, 0, now(), now())
  ON CONFLICT ("CreatorId") DO NOTHING;

  SELECT "Id" INTO v_coins_id FROM public.coins WHERE "UserId" = p_user_id;

  UPDATE public.coins
  SET "Balance" = "Balance" + p_coin_amount,
      "TotalPurchased" = "TotalPurchased" + p_coin_amount,
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = p_user_id;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_coins_id, p_user_id, 'topUp', p_coin_amount,
          'stripe:' || p_stripe_session, 'completed', now(), now());

  -- Ledger row for refund matching.
  INSERT INTO public.coin_purchases (user_id, session_id, coin_amount, status, created_at)
  VALUES (p_user_id, p_stripe_session, p_coin_amount, 'completed', now())
  ON CONFLICT (session_id) DO NOTHING;

  RETURN jsonb_build_object('ok', true, 'coins', p_coin_amount);
END;
$$;

-- Attach the Stripe payment intent to a recorded purchase (webhook side).
CREATE OR REPLACE FUNCTION public.record_coin_purchase_payment_intent(
  p_session_id text,
  p_payment_intent text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.coin_purchases
  SET payment_intent = p_payment_intent
  WHERE session_id = p_session_id;
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- Reverse a Stripe credit after a full refund (exactly-once by payment
-- intent). Coins are clamped at zero; the purchase row flips to 'refunded'
-- and a 'refund' ledger entry is recorded.
CREATE OR REPLACE FUNCTION public.refund_stripe_coin_purchase(p_payment_intent text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_purchase public.coin_purchases%ROWTYPE;
  v_coins_id uuid;
BEGIN
  IF p_payment_intent IS NULL OR p_payment_intent = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'missing_payment_intent');
  END IF;

  SELECT * INTO v_purchase
  FROM public.coin_purchases
  WHERE payment_intent = p_payment_intent
  LIMIT 1;

  IF v_purchase.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'purchase_not_found');
  END IF;
  IF v_purchase.status <> 'completed' THEN
    RETURN jsonb_build_object('ok', true, 'already', true);
  END IF;

  SELECT "Id" INTO v_coins_id FROM public.coins WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coins
  SET "Balance" = greatest("Balance" - v_purchase.coin_amount, 0),
      "TotalPurchased" = greatest("TotalPurchased" - v_purchase.coin_amount, 0),
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = v_purchase.user_id;

  UPDATE public.coin_purchases
  SET status = 'refunded', refunded_at = now()
  WHERE id = v_purchase.id;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_coins_id, v_purchase.user_id, 'refund', v_purchase.coin_amount,
          'refund:' || v_purchase.session_id, 'refunded', now(), now());

  RETURN jsonb_build_object('ok', true, 'coins_reversed', v_purchase.coin_amount);
END;
$$;

GRANT EXECUTE ON FUNCTION public.record_stripe_coin_purchase(uuid, integer, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.record_coin_purchase_payment_intent(text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.refund_stripe_coin_purchase(text) TO service_role;
