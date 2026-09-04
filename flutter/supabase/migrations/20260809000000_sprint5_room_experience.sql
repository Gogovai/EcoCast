-- ============================================================================
-- EcoCast · Sprint 5 — Live Room Experience
-- ----------------------------------------------------------------------------
-- * Room gates: GiftsEnabled / StageRequestsEnabled / MaxSpeakers on
--   live_audio_rooms, enforced inside the existing SECURITY DEFINER RPCs so
--   the UI toggles are backed by real server-side checks.
-- * Stage lifecycle for listeners: cancel a pending request, leave the
--   stage, and host promote/demote of speakers / co-hosts.
-- * send_gift now honours GiftsEnabled; request_to_speak honours
--   StageRequestsEnabled and de-dupes pending requests; speaker-adding
--   RPCs honour MaxSpeakers.
-- ============================================================================

-- ── 1. Room experience columns ────────────────────────────────────────────
ALTER TABLE public.live_audio_rooms
  ADD COLUMN IF NOT EXISTS "GiftsEnabled" boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS "StageRequestsEnabled" boolean NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS "MaxSpeakers" integer NOT NULL DEFAULT 8
    CHECK ("MaxSpeakers" >= 1);

-- ── 2. Cancel my own pending stage request ───────────────────────────────
-- A listener may withdraw their pending request at any time. The request
-- row is deleted (no 'cancelled' status exists; pending is the only state
-- the queue shows). SECURITY DEFINER so RLS never blocks the owner.
CREATE OR REPLACE FUNCTION public.cancel_speaker_request(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  DELETE FROM public.live_speaker_requests
  WHERE room_id = p_room_id AND user_id = v_uid AND status = 'pending';

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 3. Leave the stage (speaker / co-host → listener) ────────────────────
CREATE OR REPLACE FUNCTION public.leave_stage(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  -- Hosts stay hosts (a host can't leave their own stage).
  UPDATE public.live_room_members
  SET "Role" = 'listener', "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = v_uid
    AND "Role" IN ('speaker', 'co_host') AND "LeftAt" IS NULL;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = (
    SELECT count(*) FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker')
      AND "LeftAt" IS NULL
  ), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 4. Host promote / demote (speaker ⇄ co-host ⇄ listener) ─────────────
CREATE OR REPLACE FUNCTION public.set_member_role(
  p_room_id uuid,
  p_user_id uuid,
  p_role text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF p_role NOT IN ('listener', 'speaker', 'co_host') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_role');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'room_missing'); END IF;
  IF v_room."HostCreatorId" <> v_uid THEN
    RAISE EXCEPTION 'Only the host can manage the stage';
  END IF;
  -- The host can never demote themselves.
  IF p_user_id = v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'cannot_change_host');
  END IF;

  -- Speaker cap: promoting a *new* stage member must respect MaxSpeakers
  -- (role swaps like speaker → co-host don't add a seat). Matches the
  -- approve/invite RPCs' counting, host included.
  IF p_role <> 'listener' AND NOT EXISTS (
    SELECT 1 FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "UserId" = p_user_id
      AND "Role" IN ('speaker', 'co_host') AND "LeftAt" IS NULL
  ) AND (
    SELECT count(*) FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker')
      AND "LeftAt" IS NULL
  ) >= v_room."MaxSpeakers" THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
  END IF;

  IF p_role = 'listener' THEN
    UPDATE public.live_room_members
    SET "Role" = 'listener', "IsMuted" = false, "UpdatedAt" = now()
    WHERE "RoomId" = p_room_id AND "UserId" = p_user_id AND "LeftAt" IS NULL;
  ELSE
    -- Promote: revive an existing membership (leaving the stage previously
    -- sets LeftAt) or create one when the user is only in presence.
    INSERT INTO public.live_room_members
      ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), p_room_id, p_user_id, p_role, now(), false, now(), now())
    ON CONFLICT DO NOTHING;

    UPDATE public.live_room_members
    SET "Role" = p_role, "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
    WHERE "RoomId" = p_room_id AND "UserId" = p_user_id;
  END IF;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = (
    SELECT count(*) FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker')
      AND "LeftAt" IS NULL
  ), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 5. Enforce the new gates inside existing RPCs ─────────────────────────
-- request_to_speak: honours StageRequestsEnabled + de-dupes pending requests.
CREATE OR REPLACE FUNCTION public.request_to_speak(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'room_missing'); END IF;
  IF v_room."Status" <> 'live' THEN RETURN jsonb_build_object('ok', false, 'reason', 'not_live'); END IF;

  -- Hosts are always on stage; the gate applies to listeners.
  IF v_room."HostCreatorId" <> v_uid AND NOT v_room."StageRequestsEnabled" THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'requests_disabled');
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.live_speaker_requests
    WHERE room_id = p_room_id AND user_id = v_uid AND status = 'pending'
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'already_pending');
  END IF;

  INSERT INTO public.live_speaker_requests (room_id, user_id)
  VALUES (p_room_id, v_uid);

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- approve_speaker_request: honour MaxSpeakers.
CREATE OR REPLACE FUNCTION public.approve_speaker_request(p_room_id uuid, p_request_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_req public.live_speaker_requests%ROWTYPE;
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.live_audio_rooms WHERE "Id" = p_room_id AND "HostCreatorId" = v_uid
  ) THEN RAISE EXCEPTION 'Only the host can approve speakers'; END IF;

  SELECT * INTO v_req FROM public.live_speaker_requests WHERE id = p_request_id;
  IF v_req.id IS NULL THEN RAISE EXCEPTION 'Request not found'; END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF (SELECT count(*) FROM public.live_room_members
      WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker')
        AND "LeftAt" IS NULL) >= v_room."MaxSpeakers" THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
  END IF;

  UPDATE public.live_speaker_requests
  SET status = 'approved', decided_at = now()
  WHERE id = p_request_id;

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_req.user_id, 'speaker', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_room_members
  SET "Role" = 'speaker', "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = v_req.user_id;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = (
    SELECT count(*) FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker') AND "LeftAt" IS NULL
  ), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'user_id', v_req.user_id);
END;
$$;

-- invite_speaker: honour MaxSpeakers.
CREATE OR REPLACE FUNCTION public.invite_speaker(p_room_id uuid, p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL OR v_room."HostCreatorId" <> v_uid THEN
    RAISE EXCEPTION 'Only the host can invite speakers';
  END IF;

  IF (SELECT count(*) FROM public.live_room_members
      WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker')
        AND "LeftAt" IS NULL) >= v_room."MaxSpeakers" THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
  END IF;

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, p_user_id, 'speaker', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_room_members
  SET "Role" = 'speaker', "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = p_user_id;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = (
    SELECT count(*) FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "Role" IN ('host', 'co_host', 'speaker') AND "LeftAt" IS NULL
  ), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'user_id', p_user_id);
END;
$$;

-- ── 6. send_gift honours GiftsEnabled ─────────────────────────────────────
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
  IF NOT v_room."GiftsEnabled" THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'gifts_disabled');
  END IF;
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

-- ── 7. Grants for the new RPCs ────────────────────────────────────────────
GRANT EXECUTE ON FUNCTION public.cancel_speaker_request(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_stage(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_member_role(uuid, uuid, text) TO authenticated;
