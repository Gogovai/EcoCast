-- ============================================================================
-- EcoCast · Connect Creator Economy
-- ----------------------------------------------------------------------------
-- Wires the existing EF-style economy tables (coins, coin_packages,
-- creator_wallets, gift_catalog, gift_transactions, wallet_transactions,
-- withdrawals, platform_revenue) into the app: a Diamonds currency, payout
-- methods, SECURITY DEFINER RPCs (wallet snapshot, coin purchase, gift send,
-- withdrawal lifecycle with admin approval, creator dashboard), RLS policies,
-- grants, realtime publication for live balances, and demo seeds.
-- Repository-layer only — no UI changes.
-- ============================================================================

-- ── 0. Roles: allow admin/moderator (withdrawal approval gates) ────────
ALTER TABLE public.users DROP CONSTRAINT IF EXISTS users_role_check;
ALTER TABLE public.users ADD CONSTRAINT users_role_check
  CHECK (role IN ('listener', 'creator', 'admin', 'moderator'));

-- ── 1. Diamonds currency + payout methods ───────────────────────────────
ALTER TABLE public.coins
  ADD COLUMN IF NOT EXISTS "Diamonds" integer NOT NULL DEFAULT 0;

CREATE TABLE IF NOT EXISTS public.payout_methods (
  "Id" uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  "UserId" uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  "Type" text NOT NULL,
  "Name" text NOT NULL,
  "Detail" text NOT NULL,
  "IsDefault" boolean NOT NULL DEFAULT false,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_payout_methods_user ON public.payout_methods ("UserId");

-- ── 2. Helper: is the current user an admin? ────────────────────────────
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users WHERE id = auth.uid() AND role = 'admin'
  );
$$;

-- ── 3. Wallet RPCs ──────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.ensure_wallet()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_coins_id uuid;
  v_wallet_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased",
                            "TotalSpent", "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_uid, 0, 0, 0, 0, 'USD', now(), now(), now())
  ON CONFLICT ("UserId") DO NOTHING
  RETURNING "Id" INTO v_coins_id;

  INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                      "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                      "MonthlyEarnings", "TotalGifts", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_uid, 0, 0, 0, 0, 0, 0, 0, now(), now())
  ON CONFLICT ("CreatorId") DO NOTHING
  RETURNING "Id" INTO v_wallet_id;

  IF v_coins_id IS NULL THEN
    SELECT "Id" INTO v_coins_id FROM public.coins WHERE "UserId" = v_uid;
  END IF;
  IF v_wallet_id IS NULL THEN
    SELECT "Id" INTO v_wallet_id FROM public.creator_wallets WHERE "CreatorId" = v_uid;
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'coins_id', v_coins_id,
    'wallet_id', v_wallet_id
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_wallet_snapshot()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_coins public.coins%ROWTYPE;
  v_wallet public.creator_wallets%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  PERFORM public.ensure_wallet();

  SELECT * INTO v_coins FROM public.coins WHERE "UserId" = v_uid;
  SELECT * INTO v_wallet FROM public.creator_wallets WHERE "CreatorId" = v_uid;

  RETURN jsonb_build_object(
    'coins', COALESCE(v_coins."Balance", 0),
    'diamonds', COALESCE(v_coins."Diamonds", 0),
    'available', COALESCE(v_wallet."AvailableBalance", 0),
    'pending', COALESCE(v_wallet."PendingBalance", 0),
    'lifetime', COALESCE(v_wallet."LifetimeEarnings", 0),
    'today', COALESCE(v_wallet."TodayEarnings", 0),
    'weekly', COALESCE(v_wallet."WeeklyEarnings", 0),
    'monthly', COALESCE(v_wallet."MonthlyEarnings", 0),
    'total_gifts', COALESCE(v_wallet."TotalGifts", 0),
    'top_gift', v_wallet."TopGift",
    'currency', COALESCE(v_coins."Currency", 'USD')
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.purchase_coins(p_coin_amount integer)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_coins_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF p_coin_amount IS NULL OR p_coin_amount <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;

  PERFORM public.ensure_wallet();
  SELECT "Id" INTO v_coins_id FROM public.coins WHERE "UserId" = v_uid;
  IF v_coins_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'wallet_missing');
  END IF;

  UPDATE public.coins
  SET "Balance" = "Balance" + p_coin_amount,
      "TotalPurchased" = "TotalPurchased" + p_coin_amount,
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = v_uid;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_coins_id, v_uid, 'topUp', p_coin_amount,
          'Coins purchase', 'completed', now(), now());

  RETURN (SELECT public.get_wallet_snapshot());
END;
$$;

-- ── 4. Gift RPCs ────────────────────────────────────────────────────────
-- Creators earn 70% of each gift's coin value, platform 30% — the full
-- value is always distributed (no vanishing share).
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

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'room_missing'); END IF;
  SELECT * INTO v_gift FROM public.gift_catalog WHERE "Id" = p_gift_id AND "Status" = 'active';
  IF v_gift."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'gift_missing'); END IF;

  v_cost := v_gift."CoinCost" * p_quantity;
  IF NOT EXISTS (SELECT 1 FROM public.coins WHERE "UserId" = v_uid AND "Balance" >= v_cost) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'insufficient_coins');
  END IF;

  PERFORM public.ensure_wallet();
  UPDATE public.coins
  SET "Balance" = "Balance" - v_cost,
      "TotalSpent" = "TotalSpent" + v_cost,
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = v_uid;

  -- Split the full coin value 70/30 (creator/platform). The buyer's coins
  -- are deducted in full above, so the entire value must be distributed;
  -- the previous `* 0.05` factor silently destroyed 95% of every gift.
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

-- ── 5. Withdrawal RPCs ──────────────────────────────────────────────────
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

CREATE OR REPLACE FUNCTION public.approve_withdrawal(p_withdrawal_id uuid, p_review_note text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_withdrawal public.withdrawals%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'Admin only'; END IF;

  SELECT * INTO v_withdrawal FROM public.withdrawals WHERE "Id" = p_withdrawal_id;
  IF v_withdrawal."Id" IS NULL THEN RAISE EXCEPTION 'Withdrawal not found'; END IF;
  IF v_withdrawal."Status" <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_pending');
  END IF;

  UPDATE public.withdrawals
  SET "Status" = 'completed', "ReviewedAt" = now(),
      "ReviewNote" = COALESCE(p_review_note, "ReviewNote"), "UpdatedAt" = now()
  WHERE "Id" = p_withdrawal_id;

  UPDATE public.creator_wallets
  SET "PendingBalance" = "PendingBalance" - v_withdrawal."Amount", "UpdatedAt" = now()
  WHERE "Id" = v_withdrawal."WalletId";

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_withdrawal."WalletId", v_withdrawal."CreatorId", 'withdrawal',
          v_withdrawal."Amount", 'Withdrawal completed', 'completed', now(), now());

  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_withdrawal(p_withdrawal_id uuid, p_review_note text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_withdrawal public.withdrawals%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'Admin only'; END IF;

  SELECT * INTO v_withdrawal FROM public.withdrawals WHERE "Id" = p_withdrawal_id;
  IF v_withdrawal."Id" IS NULL THEN RAISE EXCEPTION 'Withdrawal not found'; END IF;
  IF v_withdrawal."Status" <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_pending');
  END IF;

  UPDATE public.withdrawals
  SET "Status" = 'rejected', "ReviewedAt" = now(),
      "ReviewNote" = COALESCE(p_review_note, 'Rejected'), "UpdatedAt" = now()
  WHERE "Id" = p_withdrawal_id;

  UPDATE public.creator_wallets
  SET "PendingBalance" = "PendingBalance" - v_withdrawal."Amount",
      "AvailableBalance" = "AvailableBalance" + v_withdrawal."Amount",
      "UpdatedAt" = now()
  WHERE "Id" = v_withdrawal."WalletId";

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_withdrawal."WalletId", v_withdrawal."CreatorId", 'withdrawal',
          v_withdrawal."Amount", 'Withdrawal returned', 'rejected', now(), now());

  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.get_withdrawal_requests()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'Admin only'; END IF;

  RETURN COALESCE((
    SELECT jsonb_agg(jsonb_build_object(
      'id', w."Id",
      'amount', w."Amount",
      'status', w."Status",
      'note', w."Note",
      'created_at', w."CreatedAt",
      'creator_id', w."CreatorId",
      'creator_name', u.full_name
    ) ORDER BY w."CreatedAt")
    FROM public.withdrawals w
    JOIN public.users u ON u.id = w."CreatorId"
    WHERE w."Status" = 'pending'
  ), '[]'::jsonb);
END;
$$;

-- ── 6. Creator dashboard RPC ────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_creator_dashboard(p_range text DEFAULT 'month')
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_wallet_id uuid;
  v_total_plays bigint;
  v_followers integer;
  v_revenue_total numeric;
  v_sessions integer;
  v_peak integer;
  v_reactions bigint;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  PERFORM public.ensure_wallet();
  SELECT "Id" INTO v_wallet_id FROM public.creator_wallets WHERE "CreatorId" = v_uid;

  SELECT COALESCE(sum(e."PlayCount"), 0) INTO v_total_plays
  FROM public.episodes e JOIN public.podcasts p ON p."Id" = e."PodcastId"
  WHERE p."CreatorId" = v_uid;

  SELECT count(*) INTO v_followers FROM public.user_follows WHERE following_id = v_uid;

  SELECT COALESCE("LifetimeEarnings", 0) INTO v_revenue_total
  FROM public.creator_wallets WHERE "CreatorId" = v_uid;

  SELECT count(*) INTO v_sessions FROM public.live_audio_rooms WHERE "HostCreatorId" = v_uid;

  SELECT COALESCE(max(a."PeakListeners"), 0) INTO v_peak
  FROM public.live_room_analytics a
  JOIN public.live_audio_rooms r ON r."Id" = a."RoomId"
  WHERE r."HostCreatorId" = v_uid;

  SELECT COALESCE(sum(a."TotalReactions"), 0) INTO v_reactions
  FROM public.live_room_analytics a
  JOIN public.live_audio_rooms r ON r."Id" = a."RoomId"
  WHERE r."HostCreatorId" = v_uid;

  RETURN jsonb_build_object(
    'total_plays', v_total_plays,
    'followers', v_followers,
    'revenue_total', v_revenue_total,
    'sessions', v_sessions,
    'peak_listeners', v_peak,
    'total_reactions', v_reactions,
    'revenue_series', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', to_char(m, 'Mon'), 'value', total) ORDER BY m)
      FROM (
        SELECT date_trunc('month', w."CreatedAt") AS m, sum(w."Amount") AS total
        FROM public.wallet_transactions w
        WHERE w."WalletId" = v_wallet_id AND w."Amount" > 0
          AND w."CreatedAt" >= now() - interval '6 months'
        GROUP BY 1
      ) s
    ), '[]'::jsonb),
    'followers_series', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', 'W' || rn, 'value', cnt) ORDER BY rn)
      FROM (
        SELECT date_trunc('week', f.created_at) AS wk, count(*) AS cnt,
               row_number() OVER (ORDER BY date_trunc('week', f.created_at)) AS rn
        FROM public.user_follows f
        WHERE f.following_id = v_uid AND f.created_at >= now() - interval '8 weeks'
        GROUP BY 1
      ) s
    ), '[]'::jsonb),
    'top_episodes', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('rank', rn, 'title', title, 'podcast', podcast, 'plays', plays) ORDER BY plays DESC)
      FROM (
        SELECT row_number() OVER (ORDER BY e."PlayCount" DESC) AS rn,
               e."Title" AS title, p."Title" AS podcast, e."PlayCount" AS plays
        FROM public.episodes e JOIN public.podcasts p ON p."Id" = e."PodcastId"
        WHERE p."CreatorId" = v_uid AND e."PlayCount" > 0
        ORDER BY e."PlayCount" DESC LIMIT 5
      ) s
    ), '[]'::jsonb),
    'podcast_performance', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', "Title", 'value', "TotalPlays"))
      FROM (
        SELECT "Title", "TotalPlays" FROM public.podcasts
        WHERE "CreatorId" = v_uid ORDER BY "TotalPlays" DESC LIMIT 5
      ) sp
    ), '[]'::jsonb),
    'top_supporters', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('rank', rn, 'name', name, 'value', total) ORDER BY total DESC)
      FROM (
        SELECT row_number() OVER (ORDER BY sum(g."CreatorShare") DESC) AS rn,
               u.full_name AS name, sum(g."CreatorShare") AS total
        FROM public.gift_transactions g JOIN public.users u ON u.id = g."FromUserId"
        WHERE g."CreatorId" = v_uid
        GROUP BY u.id, u.full_name
        ORDER BY total DESC LIMIT 5
      ) s
    ), '[]'::jsonb)
  );
END;
$$;

-- ── 7. Grants ───────────────────────────────────────────────────────────
GRANT SELECT ON public.coin_packages TO anon, authenticated;
GRANT SELECT ON public.gift_catalog TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.coins TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.payout_methods TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.creator_wallets TO authenticated;
GRANT SELECT ON public.gift_transactions TO authenticated;
GRANT SELECT ON public.wallet_transactions TO authenticated;
GRANT SELECT ON public.withdrawals TO authenticated;
GRANT SELECT ON public.platform_revenue TO authenticated;

GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.ensure_wallet() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_wallet_snapshot() TO authenticated;
GRANT EXECUTE ON FUNCTION public.purchase_coins(integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_gift(uuid, uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_withdrawal(numeric, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_withdrawal(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_withdrawal(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_withdrawal_requests() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_creator_dashboard(text) TO authenticated;

-- ── 8. RLS policies ─────────────────────────────────────────────────────
ALTER TABLE public.coins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coin_packages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.creator_wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gift_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gift_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallet_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.withdrawals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_revenue ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payout_methods ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "coins_select_own" ON public.coins;
CREATE POLICY "coins_select_own" ON public.coins
  FOR SELECT TO authenticated USING ("UserId" = auth.uid());
DROP POLICY IF EXISTS "coins_insert_own" ON public.coins;
CREATE POLICY "coins_insert_own" ON public.coins
  FOR INSERT TO authenticated WITH CHECK ("UserId" = auth.uid());
DROP POLICY IF EXISTS "coins_update_own" ON public.coins;
CREATE POLICY "coins_update_own" ON public.coins
  FOR UPDATE TO authenticated USING ("UserId" = auth.uid());

DROP POLICY IF EXISTS "coin_packages_select_public" ON public.coin_packages;
CREATE POLICY "coin_packages_select_public" ON public.coin_packages
  FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "creator_wallets_select_own" ON public.creator_wallets;
CREATE POLICY "creator_wallets_select_own" ON public.creator_wallets
  FOR SELECT TO authenticated USING ("CreatorId" = auth.uid());
DROP POLICY IF EXISTS "creator_wallets_insert_own" ON public.creator_wallets;
CREATE POLICY "creator_wallets_insert_own" ON public.creator_wallets
  FOR INSERT TO authenticated WITH CHECK ("CreatorId" = auth.uid());
DROP POLICY IF EXISTS "creator_wallets_update_own" ON public.creator_wallets;
CREATE POLICY "creator_wallets_update_own" ON public.creator_wallets
  FOR UPDATE TO authenticated USING ("CreatorId" = auth.uid());

DROP POLICY IF EXISTS "gift_catalog_select_public" ON public.gift_catalog;
CREATE POLICY "gift_catalog_select_public" ON public.gift_catalog
  FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "gift_transactions_select_involved" ON public.gift_transactions;
CREATE POLICY "gift_transactions_select_involved" ON public.gift_transactions
  FOR SELECT TO authenticated USING ("FromUserId" = auth.uid() OR "CreatorId" = auth.uid());

DROP POLICY IF EXISTS "wallet_transactions_select_own" ON public.wallet_transactions;
CREATE POLICY "wallet_transactions_select_own" ON public.wallet_transactions
  FOR SELECT TO authenticated USING (
    "ActorId" = auth.uid()
    OR EXISTS (SELECT 1 FROM public.creator_wallets w WHERE w."Id" = wallet_transactions."WalletId" AND w."CreatorId" = auth.uid())
    OR EXISTS (SELECT 1 FROM public.coins c WHERE c."Id" = wallet_transactions."WalletId" AND c."UserId" = auth.uid())
  );

DROP POLICY IF EXISTS "withdrawals_select_own_or_admin" ON public.withdrawals;
CREATE POLICY "withdrawals_select_own_or_admin" ON public.withdrawals
  FOR SELECT TO authenticated USING (
    "CreatorId" = auth.uid()
    OR EXISTS (SELECT 1 FROM public.users WHERE id = auth.uid() AND role = 'admin')
  );

DROP POLICY IF EXISTS "platform_revenue_select_admin" ON public.platform_revenue;
CREATE POLICY "platform_revenue_select_admin" ON public.platform_revenue
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.users WHERE id = auth.uid() AND role = 'admin')
  );

DROP POLICY IF EXISTS "payout_methods_select_own" ON public.payout_methods;
CREATE POLICY "payout_methods_select_own" ON public.payout_methods
  FOR SELECT TO authenticated USING ("UserId" = auth.uid());
DROP POLICY IF EXISTS "payout_methods_insert_own" ON public.payout_methods;
CREATE POLICY "payout_methods_insert_own" ON public.payout_methods
  FOR INSERT TO authenticated WITH CHECK ("UserId" = auth.uid());
DROP POLICY IF EXISTS "payout_methods_update_own" ON public.payout_methods;
CREATE POLICY "payout_methods_update_own" ON public.payout_methods
  FOR UPDATE TO authenticated USING ("UserId" = auth.uid());
DROP POLICY IF EXISTS "payout_methods_delete_own" ON public.payout_methods;
CREATE POLICY "payout_methods_delete_own" ON public.payout_methods
  FOR DELETE TO authenticated USING ("UserId" = auth.uid());

-- ── 9. Realtime: live balances + wallet updates ─────────────────────────
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['coins', 'creator_wallets', 'wallet_transactions'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
                     AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;

-- ── 10. Seeds ───────────────────────────────────────────────────────────
-- Admin user (for withdrawal approval). Must exist in auth.users first
-- (public.users has an FK back to auth.users).
INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at,
                        raw_user_meta_data, aud, role, created_at, updated_at)
VALUES ('70000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
        'admin@ecocast.app', 'x', now(), '{"full_name":"EcoCast Admin"}',
        'authenticated', 'authenticated', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
VALUES ('70000000-0000-0000-0000-000000000001', 'admin@ecocast.app', 'admin',
        'EcoCast Admin', 'admin', now(), now())
ON CONFLICT (id) DO UPDATE SET
  role = EXCLUDED.role,
  full_name = EXCLUDED.full_name,
  updated_at = now();

-- Gift catalog — mirrors the app's mock catalog (icons = material symbol names).
INSERT INTO public.gift_catalog ("Id", "Name", "Description", "Icon", "Animation",
                                 "CoinCost", "Rarity", "Category", "Status", "CreatedAt", "UpdatedAt")
VALUES
  ('60000000-0000-0000-0000-000000000001', 'Heart', 'A classic heart', 'favorite_rounded', 'none', 1, 'common', 'hearts', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000002', 'Fire Heart', 'A fiery heart', 'local_fire_department_rounded', 'sparkle', 5, 'uncommon', 'hearts', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000003', 'Sparkling Heart', 'Sparkles everywhere', 'auto_awesome_rounded', 'heart_burst', 10, 'rare', 'hearts', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000004', 'Rainbow Heart', 'All the colors', 'palette_rounded', 'rainbow', 25, 'rare', 'hearts', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000005', 'Clap', 'A round of applause', 'front_hand_rounded', 'none', 2, 'common', 'celebration', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000006', 'Party', 'Let''s celebrate', 'celebration_rounded', 'firework', 15, 'uncommon', 'celebration', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000007', 'Confetti', 'Rain of confetti', 'celebration_rounded', 'firework', 20, 'uncommon', 'celebration', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000008', 'Trophy', 'You win!', 'emoji_events_rounded', 'none', 50, 'epic', 'celebration', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000009', 'Paw', 'A friendly paw', 'pets_rounded', 'none', 3, 'common', 'animals', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000010', 'Butterfly', 'Flutter by', 'flutter_dash_rounded', 'none', 8, 'uncommon', 'animals', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000011', 'Dolphin', 'Ocean friend', 'water_rounded', 'none', 12, 'uncommon', 'animals', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000012', 'Cake', 'Sweet treat', 'cake_rounded', 'none', 5, 'common', 'food', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000013', 'Coffee', 'Fresh brew', 'local_cafe_rounded', 'none', 4, 'common', 'food', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000014', 'Lollipop', 'Sugar rush', 'icecream_rounded', 'none', 6, 'common', 'food', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000015', 'Star', 'Shine bright', 'star_rounded', 'none', 3, 'common', 'popular', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000016', 'Thumbs Up', 'Nice!', 'thumb_up_alt_rounded', 'none', 1, 'common', 'popular', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000017', 'Fire', 'On fire', 'whatshot_rounded', 'none', 7, 'uncommon', 'popular', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000018', 'Diamond', 'Pure luxury', 'diamond_rounded', 'sparkle', 100, 'legendary', 'premium', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000019', 'Rocket', 'To the moon', 'rocket_launch_rounded', 'explode', 75, 'epic', 'premium', 'active', now(), now()),
  ('60000000-0000-0000-0000-000000000020', 'Crown', 'Royalty', 'workspace_premium_rounded', 'firework', 200, 'legendary', 'premium', 'active', now(), now())
ON CONFLICT ("Id") DO NOTHING;

-- Coin store packages.
INSERT INTO public.coin_packages ("Id", "Name", "Description", "CoinAmount", "PriceAmount",
                                  "Currency", "Status", "SortOrder", "CreatedAt", "UpdatedAt")
VALUES
  ('60000000-0000-0000-0000-000000000101', 'Starter Pack', '500 coins', 500, 4.99, 'USD', 'active', 1, now(), now()),
  ('60000000-0000-0000-0000-000000000102', 'Creator Pack', '1,000 coins', 1000, 9.99, 'USD', 'active', 2, now(), now()),
  ('60000000-0000-0000-0000-000000000103', 'Super Pack', '2,000 coins', 2000, 18.99, 'USD', 'active', 3, now(), now()),
  ('60000000-0000-0000-0000-000000000104', 'Legend Pack', '5,000 coins', 5000, 44.99, 'USD', 'active', 4, now(), now())
ON CONFLICT ("Id") DO NOTHING;

-- Coins + wallets for the demo creators.
INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased", "TotalSpent",
                          "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
SELECT '60000000-0000-0000-0000-000000000201', id, 2350, 128, 3000, 650, 'USD', now(), now(), now()
FROM public.users WHERE id = '20000000-0000-0000-0000-000000000001'
ON CONFLICT ("Id") DO NOTHING;

INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                    "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                    "MonthlyEarnings", "TotalGifts", "TopGift", "CreatedAt", "UpdatedAt")
SELECT '60000000-0000-0000-0000-000000000301', id, 842.50, 441.90, 1284.40, 42.00, 210.00, 620.00,
       14, 'Diamond', now(), now()
FROM public.users WHERE id = '20000000-0000-0000-0000-000000000001'
ON CONFLICT ("Id") DO NOTHING;

INSERT INTO public.coins ("Id", "UserId", "Balance", "Diamonds", "TotalPurchased", "TotalSpent",
                          "Currency", "LastUpdatedAt", "CreatedAt", "UpdatedAt")
SELECT '60000000-0000-0000-0000-000000000202', id, 1200, 45, 1500, 300, 'USD', now(), now(), now()
FROM public.users WHERE id = '20000000-0000-0000-0000-000000000002'
ON CONFLICT ("Id") DO NOTHING;

INSERT INTO public.creator_wallets ("Id", "CreatorId", "AvailableBalance", "PendingBalance",
                                    "LifetimeEarnings", "TodayEarnings", "WeeklyEarnings",
                                    "MonthlyEarnings", "TotalGifts", "TopGift", "CreatedAt", "UpdatedAt")
SELECT '60000000-0000-0000-0000-000000000302', id, 310.00, 0, 610.00, 12.00, 55.00, 180.00,
       6, 'Fire', now(), now()
FROM public.users WHERE id = '20000000-0000-0000-0000-000000000002'
ON CONFLICT ("Id") DO NOTHING;

-- Payout methods for the first demo creator.
INSERT INTO public.payout_methods ("Id", "UserId", "Type", "Name", "Detail", "IsDefault", "CreatedAt", "UpdatedAt")
SELECT '60000000-0000-0000-0000-000000000401', id, 'bank', 'Chase Bank', '•••• 4821 · Alex Rivera', true, now(), now()
FROM public.users WHERE id = '20000000-0000-0000-0000-000000000001'
ON CONFLICT ("Id") DO NOTHING;

INSERT INTO public.payout_methods ("Id", "UserId", "Type", "Name", "Detail", "IsDefault", "CreatedAt", "UpdatedAt")
SELECT '60000000-0000-0000-0000-000000000402', id, 'mobileMoney', 'MTN Mobile Money', '+233 24 555 1234', false, now(), now()
FROM public.users WHERE id = '20000000-0000-0000-0000-000000000001'
ON CONFLICT ("Id") DO NOTHING;

-- Seed gift transactions (room 1 host = creator 3) + wallet credits.
INSERT INTO public.gift_transactions ("Id", "FromUserId", "CreatorId", "GiftId", "RoomId",
                                      "CoinCost", "CreatorShare", "PlatformShare", "Status",
                                      "CreatedAt", "UpdatedAt")
VALUES
  ('60000000-0000-0000-0000-000000000501', '20000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000003', '60000000-0000-0000-0000-000000000018',
   '50000000-0000-0000-0000-000000000001', 100, 70.00, 30.00, 'completed', now() - interval '2 hours', now()),
  ('60000000-0000-0000-0000-000000000502', '20000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000003', '60000000-0000-0000-0000-000000000001',
   '50000000-0000-0000-0000-000000000001', 10, 7.00, 3.00, 'completed', now() - interval '1 hour', now()),
  ('60000000-0000-0000-0000-000000000503', '20000000-0000-0000-0000-000000000004',
   '20000000-0000-0000-0000-000000000003', '60000000-0000-0000-0000-000000000017',
   '50000000-0000-0000-0000-000000000001', 21, 14.70, 6.30, 'completed', now() - interval '30 minutes', now())
ON CONFLICT ("Id") DO NOTHING;

INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                        "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
VALUES
  ('60000000-0000-0000-0000-000000000601', '60000000-0000-0000-0000-000000000301',
   '20000000-0000-0000-0000-000000000002', 'gift', 70.00, 'Gift: Diamond x1', 'completed', now() - interval '2 hours', now()),
  ('60000000-0000-0000-0000-000000000602', '60000000-0000-0000-0000-000000000301',
   '20000000-0000-0000-0000-000000000001', 'gift', 7.00, 'Gift: Heart x10', 'completed', now() - interval '1 hour', now()),
  ('60000000-0000-0000-0000-000000000603', '60000000-0000-0000-0000-000000000301',
   '20000000-0000-0000-0000-000000000001', 'topUp', 2000, 'Coins purchase', 'completed', now() - interval '1 day', now()),
  ('60000000-0000-0000-0000-000000000604', '60000000-0000-0000-0000-000000000301',
   '20000000-0000-0000-0000-000000000001', 'withdrawal', 250.00, 'Withdrawal to Chase Bank', 'completed', now() - interval '4 days', now())
ON CONFLICT ("Id") DO NOTHING;

-- Withdrawals (one pending for admin review, one completed).
INSERT INTO public.withdrawals ("Id", "CreatorId", "WalletId", "Amount", "Status", "Note",
                                "ReviewedAt", "ReviewNote", "CreatedAt", "UpdatedAt")
VALUES
  ('60000000-0000-0000-0000-000000000701', '20000000-0000-0000-0000-000000000001',
   '60000000-0000-0000-0000-000000000301', 120.00, 'pending', 'MTN Mobile Money · +233 24 555 1234',
   NULL, NULL, now() - interval '3 hours', now()),
  ('60000000-0000-0000-0000-000000000702', '20000000-0000-0000-0000-000000000001',
   '60000000-0000-0000-0000-000000000301', 250.00, 'completed', 'Chase Bank · •••• 4821',
   now() - interval '2 days', NULL, now() - interval '3 days', now())
ON CONFLICT ("Id") DO NOTHING;
