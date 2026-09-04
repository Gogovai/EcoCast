-- ═════════════════════════════════════════════════════════════════════
-- Fix send_gift revenue split (P0 from forensic audit)
--
-- The original `send_gift` (20260804060000_connect_creator_economy.sql)
-- computed `v_cost * 0.05` before the 70/30 split, so only 5% of every
-- gift's coin value was distributed — 95% vanished from the economy.
-- This migration redefines the function to split the FULL coin value
-- 70/30 (creator/platform), matching the client expectation that the
-- buyer's entire spend reaches the creator economy.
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

GRANT EXECUTE ON FUNCTION public.send_gift(uuid, uuid, integer) TO authenticated;
