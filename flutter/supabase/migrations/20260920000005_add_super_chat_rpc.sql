-- ═══════════════════════════════════════════════════════════════════════
-- Super Chat charge — atomic coin debit + 70/30 creator/platform split.
--
-- `super_chats` (podbean_feature_parity migration) stores the message, but
-- nothing charges the sender. This RPC mirrors `send_gift`: it debits the
-- buyer's coins in a single guarded UPDATE (so concurrent sends can never
-- overdraw) and credits the room host's wallet.
-- ═══════════════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.send_super_chat(
  p_room_id bigint,
  p_message text,
  p_amount integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
  v_creator_share numeric;
  v_platform_share numeric;
  v_creator_wallet_id uuid;
  v_txn_id uuid;
  v_duration integer;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  IF p_message IS NULL OR btrim(p_message) = '' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_message');
  END IF;

  IF p_amount IS NULL OR p_amount < 1 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;

  -- Spam prevention: cap super chats per user (20/min).
  IF (SELECT count(*) FROM public.super_chats
      WHERE user_id = v_uid AND created_at >= now() - interval '1 minute') >= 20 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'rate_limit');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "PublicId" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_missing');
  END IF;

  -- Pinned duration scales with the amount (matches the client tiers).
  v_duration := CASE
    WHEN p_amount >= 500 THEN 300
    WHEN p_amount >= 200 THEN 120
    WHEN p_amount >= 100 THEN 60
    ELSE 30
  END;

  -- Atomic debit — the guarded UPDATE refuses when the balance is short.
  PERFORM public.ensure_wallet();
  UPDATE public.coins
  SET "Balance" = "Balance" - p_amount,
      "TotalSpent" = "TotalSpent" + p_amount,
      "LastUpdatedAt" = now(),
      "UpdatedAt" = now()
  WHERE "UserId" = v_uid AND "Balance" >= p_amount;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'insufficient_coins');
  END IF;

  -- `super_chats.id` is bigserial, so the row id cannot double as the
  -- platform-revenue transaction id (a uuid). Mint one instead.
  v_txn_id := gen_random_uuid();
  INSERT INTO public.super_chats (room_id, user_id, message, amount, duration_seconds)
  VALUES (p_room_id, v_uid, btrim(p_message), p_amount, v_duration);

  v_creator_share := round(p_amount * 0.70, 2);
  v_platform_share := round(p_amount * 0.30, 2);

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
      "UpdatedAt" = now()
  WHERE "Id" = v_creator_wallet_id;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_creator_wallet_id, v_uid, 'super_chat', v_creator_share,
          'Super chat', 'completed', now(), now());

  INSERT INTO public.platform_revenue ("Id", "TransactionId", "Amount", "SourceType", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_txn_id, v_platform_share, 'super_chat', now(), now());

  RETURN jsonb_build_object(
    'ok', true,
    'remaining_balance', (SELECT "Balance" FROM public.coins WHERE "UserId" = v_uid),
    'duration_seconds', v_duration,
    'creator_share', v_creator_share
  );
END;
$$;

REVOKE ALL ON FUNCTION public.send_super_chat(bigint, text, integer) FROM anon;
GRANT EXECUTE ON FUNCTION public.send_super_chat(bigint, text, integer) TO authenticated;
