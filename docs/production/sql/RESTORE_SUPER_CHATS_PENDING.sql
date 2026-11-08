-- PROPOSED, NOT DEPLOYED. Stage and test with authorized users and sandbox coins.
-- The 20260907000000 parity migration was marked applied but this table is absent.
-- Never replay that old migration: fan_club_members has a newer incompatible schema.
CREATE TABLE IF NOT EXISTS public.super_chats (
  id bigserial PRIMARY KEY,
  room_id bigint NOT NULL REFERENCES public.live_audio_rooms("PublicId") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  message text NOT NULL CHECK (length(btrim(message)) BETWEEN 1 AND 1000),
  amount integer NOT NULL CHECK (amount > 0),
  duration_seconds integer NOT NULL DEFAULT 30 CHECK (duration_seconds BETWEEN 1 AND 300),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_super_chats_room ON public.super_chats(room_id);
CREATE INDEX IF NOT EXISTS idx_super_chats_sender_recent ON public.super_chats(user_id, created_at DESC);
ALTER TABLE public.super_chats ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.super_chats FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.super_chats TO authenticated;
DROP POLICY IF EXISTS super_chat_room_participants_read ON public.super_chats;
CREATE POLICY super_chat_room_participants_read ON public.super_chats FOR SELECT TO authenticated
USING (
  user_id = (SELECT auth.uid()) OR EXISTS (
    SELECT 1 FROM public.live_audio_rooms r WHERE r."PublicId" = room_id
      AND (r."HostCreatorId" = (SELECT auth.uid()) OR EXISTS (
        SELECT 1 FROM public.live_room_members m WHERE m."RoomId" = r."Id"
          AND m."UserId" = (SELECT auth.uid()) AND m."LeftAt" IS NULL
      ))
  )
);
-- Only the secured RPC can insert money-backed rows. Never grant direct INSERT.
CREATE OR REPLACE FUNCTION public.send_super_chat(p_room_id bigint, p_message text, p_amount integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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

  IF p_message IS NULL OR btrim(p_message) = '' OR length(btrim(p_message)) > 1000 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_message');
  END IF;

  IF p_amount IS NULL OR p_amount < 1 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_amount');
  END IF;

  -- Serialize super-chat sends by payer so the rate limit is not bypassed
  -- by concurrent requests. This does not replace the guarded coin debit.
  PERFORM pg_advisory_xact_lock(hashtextextended('super_chat_sender:' || v_uid::text, 0));

  -- Spam prevention: cap super chats per user (20/min).
  IF (SELECT count(*) FROM public.super_chats
      WHERE user_id = v_uid AND created_at >= now() - interval '1 minute') >= 20 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'rate_limit');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "PublicId" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_missing');
  END IF;
  -- Do not allow monetary transactions in ended/paused rooms.
  IF v_room."Status" IS DISTINCT FROM 'live' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_live');
  END IF;
  -- The payer must be hosting or actively participating in this room.
  IF v_room."HostCreatorId" IS DISTINCT FROM v_uid AND NOT EXISTS (
    SELECT 1 FROM public.live_room_members m
    WHERE m."RoomId" = v_room."Id" AND m."UserId" = v_uid
      AND m."LeftAt" IS NULL
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_in_room');
  END IF;

  -- Pinned duration scales with the amount (matches the client tiers).
  v_duration := CASE
    WHEN p_amount >= 500 THEN 300
    WHEN p_amount >= 200 THEN 120
    WHEN p_amount >= 100 THEN 60
    ELSE 30
  END;

  -- Creator wallets currently have NO unique constraint on CreatorId.
  -- Serialize wallet creation by creator and reject any pre-existing
  -- duplicate wallets instead of crediting an arbitrary account.
  PERFORM pg_advisory_xact_lock(hashtextextended('creator_wallet:' || v_room."HostCreatorId"::text, 0));
  IF (SELECT count(*) FROM public.creator_wallets
      WHERE "CreatorId" = v_room."HostCreatorId") > 1 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'duplicate_creator_wallets');
  END IF;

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
$function$
;
REVOKE ALL ON FUNCTION public.send_super_chat(bigint,text,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.send_super_chat(bigint,text,integer) TO authenticated;

-- Staging required: inactive room/outsider -> no debit; live participant ->
-- one guarded debit + 70/30 credit; insufficient balance -> no inserts;
-- concurrent requests -> no overdraft; direct client INSERT -> denied.
