-- ═════════════════════════════════════════════════════════════════════
-- Final authoritative `send_gift` (P0 fix + sprint5/sprint9 hardening)
--
-- History:
--   20260804060000  original — split math bug: `(v_cost * 0.05) * 0.70/0.30`
--                   (95% of every gift's value vanished from the economy)
--   20260809000000  sprint5 — added `GiftsEnabled` gate (gifts_disabled)
--   20260813000000  sprint9 — added 40/min rate limit + atomic guarded
--                   debit (no check-then-act double-spend race)
--   20260826000000  P0 split fix — corrected 70/30 of the FULL coin cost
--                   but was rebuilt from the ORIGINAL body, accidentally
--                   dropping sprint5/sprint9 hardening
--   20260826020000  THIS migration — authoritative final definition:
--                   70/30 split of the full cost (no vanishing value)
--                   + `GiftsEnabled` gate + 40/min rate limit
--                   + atomic guarded debit + full ledger writes.
--
-- Idempotent: CREATE OR REPLACE — safe to run repeatedly.
-- ═════════════════════════════════════════════════════════════════════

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

  -- Spam prevention: cap gift bursts per user (40/min) — Sprint 9.
  IF (SELECT count(*) FROM public.gift_transactions
      WHERE "FromUserId" = v_uid AND "CreatedAt" >= now() - interval '1 minute') >= 40 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'gift_rate_limit');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'room_missing'); END IF;

  -- Gifts must be enabled for the room — Sprint 5.
  IF NOT v_room."GiftsEnabled" THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'gifts_disabled');
  END IF;

  SELECT * INTO v_gift FROM public.gift_catalog WHERE "Id" = p_gift_id AND "Status" = 'active';
  IF v_gift."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'gift_missing'); END IF;

  v_cost := v_gift."CoinCost" * p_quantity;

  -- Atomic debit: the guarded UPDATE prevents concurrent sends from both
  -- passing a balance check and overdrawing the wallet — Sprint 9.
  -- The debit only happens when "Balance" >= v_cost (single statement,
  -- no separate check-then-act that can double-spend).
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

  -- Split the full coin value 70/30 (creator/platform). The buyer's coins
  -- are deducted in full above, so the entire value must be distributed;
  -- round(0.70c, 2) + round(0.30c, 2) == c for integer coin costs, so no
  -- value vanishes and no rounding loss occurs.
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

GRANT EXECUTE ON FUNCTION public.send_gift(uuid, uuid, integer) TO authenticated;
