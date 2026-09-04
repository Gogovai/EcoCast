-- ============================================================================
-- EcoCast · Production Hardening (Phase 0)
-- ----------------------------------------------------------------------------
-- Addresses the top findings of the 2026-09-04 production forensic audit.
-- Safe to run on an existing database (idempotent where possible) AND on a
-- fresh migration chain.
--
--   1. P0  Coins + creator wallets: revoke client-side INSERT/UPDATE.
--          Balances are only ever mutated by SECURITY DEFINER RPCs
--          (ensure_wallet, send_gift, request_withdrawal, Stripe webhooks).
--   2. P1  end_stale_rooms: revoke EXECUTE from authenticated. Only
--          service_role may sweep rooms; the demo-room host exemption is
--          gated on app_secrets.demo_mode='true' (defaults OFF).
--   3. P1  Seeded demo rooms: ended unless demo_mode is on (no more
--          perpetually-live fake rooms in production).
--   4. P1  start_live_room: server-side creator/admin role guard (was
--          UI-hidden only).
--   5. P1  request_withdrawal: atomic guarded debit — concurrent requests
--          can no longer drive AvailableBalance negative.
--   6. P2  send_live_message: restore SET search_path = public that the
--          length-limit migration dropped (SECURITY DEFINER invariant).
-- ============================================================================

-- ── 1. Lock down wallet/coin tables ──────────────────────────────────────
-- The app only SELECTs these tables directly; every write goes through
-- SECURITY DEFINER RPCs. Client-side UPDATE allowed anyone to mint coins or
-- inflate their own wallet (own-row RLS policies), then withdraw real value.
REVOKE INSERT, UPDATE, DELETE ON public.coins FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.creator_wallets FROM authenticated, anon;

DROP POLICY IF EXISTS "coins_insert_own" ON public.coins;
DROP POLICY IF EXISTS "coins_update_own" ON public.coins;
DROP POLICY IF EXISTS "creator_wallets_insert_own" ON public.creator_wallets;
DROP POLICY IF EXISTS "creator_wallets_update_own" ON public.creator_wallets;

COMMENT ON TABLE public.coins IS
  'Coins wallet. READ-ONLY for clients (SELECT only). Balances change only '
  'via SECURITY DEFINER RPCs (gift sends, Stripe top-ups, refunds).';
COMMENT ON TABLE public.creator_wallets IS
  'Creator earnings wallet. READ-ONLY for clients (SELECT only). Balances '
  'change only via SECURITY DEFINER RPCs (gift credits, withdrawals).';

-- ── 2. end_stale_rooms: service_role only + demo gate ───────────────────
REVOKE EXECUTE ON FUNCTION public.end_stale_rooms(interval) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.end_stale_rooms(interval) TO service_role;

-- Demo hosts (20000000-…) are exempt from the stale sweep ONLY while
-- app_secrets.demo_mode = 'true'. In production the sweep is unconditional,
-- so a crashed host's room always ends after the crash window.
CREATE OR REPLACE FUNCTION public.end_stale_rooms(p_max_age interval DEFAULT interval '30 minutes')
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer := 0;
  v_demo boolean := false;
  v_room record;
BEGIN
  IF to_regclass('public.app_secrets') IS NOT NULL THEN
    SELECT EXISTS (
      SELECT 1 FROM public.app_secrets WHERE name = 'demo_mode' AND value = 'true'
    ) INTO v_demo;
  END IF;

  FOR v_room IN
    SELECT "Id" FROM public.live_audio_rooms
    WHERE "Status" = 'live'
      AND "LastHeartbeatAt" < now() - p_max_age
      AND (NOT v_demo OR "HostCreatorId" NOT LIKE '20000000-%')
  LOOP
    UPDATE public.live_audio_rooms
    SET "Status" = 'ended', "EndedAt" = now(), "UpdatedAt" = now()
    WHERE "Id" = v_room."Id";

    DELETE FROM public.live_room_presence WHERE "RoomId" = v_room."Id";

    UPDATE public.live_room_analytics
    SET "CurrentListeners" = 0, "UpdatedAt" = now()
    WHERE "RoomId" = v_room."Id";

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

-- ── 3. End the seeded demo rooms unless demo mode is on ─────────────────
-- The demo-room keep-alive migration force-restored these six rooms to
-- 'live' in EVERY environment. In production they are fake content with
-- synthetic hosts; end them (cleanup mirrors end_live_room).
DO $$
DECLARE
  v_demo boolean := false;
BEGIN
  IF to_regclass('public.app_secrets') IS NOT NULL THEN
    SELECT EXISTS (
      SELECT 1 FROM public.app_secrets WHERE name = 'demo_mode' AND value = 'true'
    ) INTO v_demo;
  END IF;

  IF NOT v_demo THEN
    UPDATE public.live_audio_rooms
    SET "Status" = 'ended',
        "EndedAt" = COALESCE("EndedAt", now()),
        "UpdatedAt" = now()
    WHERE "Id" IN (
      '50000000-0000-0000-0000-000000000001',
      '50000000-0000-0000-0000-000000000002',
      '50000000-0000-0000-0000-000000000003',
      '50000000-0000-0000-0000-000000000004',
      '50000000-0000-0000-0000-000000000005',
      '50000000-0000-0000-0000-000000000006'
    ) AND "Status" = 'live';

    DELETE FROM public.live_room_presence
    WHERE "RoomId" IN (
      '50000000-0000-0000-0000-000000000001',
      '50000000-0000-0000-0000-000000000002',
      '50000000-0000-0000-0000-000000000003',
      '50000000-0000-0000-0000-000000000004',
      '50000000-0000-0000-0000-000000000005',
      '50000000-0000-0000-0000-000000000006'
    );

    UPDATE public.live_room_analytics
    SET "CurrentListeners" = 0, "UpdatedAt" = now()
    WHERE "RoomId" IN (
      '50000000-0000-0000-0000-000000000001',
      '50000000-0000-0000-0000-000000000002',
      '50000000-0000-0000-0000-000000000003',
      '50000000-0000-0000-0000-000000000004',
      '50000000-0000-0000-0000-000000000005',
      '50000000-0000-0000-0000-000000000006'
    );
  END IF;
END
$$;

-- ── 4. start_live_room: server-side creator guard ───────────────────────
-- Listeners could previously host rooms because the check was UI-only.
CREATE OR REPLACE FUNCTION public.start_live_room(
  p_title text,
  p_category text DEFAULT 'Other',
  p_description text DEFAULT NULL,
  p_language text DEFAULT 'English',
  p_cover_image_url text DEFAULT NULL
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

  -- Creator routes are server-authorized, not only UI-hidden.
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = v_uid AND role IN ('creator', 'admin')) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_creator');
  END IF;

  INSERT INTO public.live_audio_rooms (
    "HostCreatorId", "Title", "Description", "Category", "Language",
    "CoverImageUrl", "Status", "IsRecording", "SaveAsPodcast", "StartedAt"
  )
  VALUES (
    v_uid, p_title, p_description, p_category, p_language,
    p_cover_image_url, 'live', false, false, now()
  )
  RETURNING * INTO v_room;

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_room."Id", v_uid, 'host', now(), false, now(), now());

  INSERT INTO public.live_room_analytics ("RoomId", "CurrentListeners", "PeakListeners")
  VALUES (v_room."Id", 1, 1);

  RETURN jsonb_build_object(
    'ok', true,
    'room_id', v_room."Id",
    'public_id', v_room."PublicId",
    'title', v_room."Title"
  );
END;
$$;

-- ── 5. request_withdrawal: atomic guarded debit ─────────────────────────
-- The old flow read AvailableBalance, then UPDATE'd — two concurrent
-- requests could both pass the check and overdraw the wallet. The guarded
-- UPDATE (WHERE AvailableBalance >= p_amount) makes the debit atomic.
CREATE OR REPLACE FUNCTION public.request_withdrawal(p_amount numeric, p_method text, p_method_detail text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_wallet_id uuid;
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
  SELECT "Id" INTO v_wallet_id
  FROM public.creator_wallets WHERE "CreatorId" = v_uid;
  IF v_wallet_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'wallet_missing');
  END IF;

  -- Atomic debit: the row is locked by the UPDATE; a concurrent request
  -- either sees the reduced balance or matches zero rows here.
  UPDATE public.creator_wallets
  SET "AvailableBalance" = "AvailableBalance" - p_amount,
      "PendingBalance" = "PendingBalance" + p_amount,
      "UpdatedAt" = now()
  WHERE "CreatorId" = v_uid AND "AvailableBalance" >= p_amount;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'insufficient_funds');
  END IF;

  INSERT INTO public.withdrawals ("Id", "CreatorId", "WalletId", "Amount", "Status",
                                  "Note", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_uid, v_wallet_id, p_amount, 'pending', p_method_detail, now(), now())
  RETURNING "Id" INTO v_withdrawal_id;

  INSERT INTO public.wallet_transactions ("Id", "WalletId", "ActorId", "TransactionType",
                                          "Amount", "Description", "Status", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), v_wallet_id, v_uid, 'withdrawal', p_amount,
          'Withdrawal to ' || COALESCE(p_method, 'account'), 'pending', now(), now());

  RETURN jsonb_build_object('ok', true, 'id', v_withdrawal_id, 'status', 'pending');
END;
$$;

-- ── 6. send_live_message: restore search_path invariant ─────────────────
-- The 20260903 length-limit migration recreated this SECURITY DEFINER
-- function WITHOUT `SET search_path = public`, a regression against the
-- project invariant. Recreated with the current (length-limited, membership-
-- checked) body plus the explicit search_path.
CREATE OR REPLACE FUNCTION public.send_live_message(
  p_room_id uuid,
  p_message text,
  p_message_type text DEFAULT 'chat',
  p_reply_to_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid;
  v_room record;
  v_member record;
  v_msg_type text := p_message_type;
  v_reply_user_id uuid;
  v_last_sent timestamptz;
  v_trimmed text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  -- Message length limit: 2000 characters maximum.
  IF p_message IS NULL OR length(trim(p_message)) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_message');
  END IF;

  v_trimmed := trim(p_message);
  IF length(v_trimmed) > 2000 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'message_too_long', 'max_length', 2000);
  END IF;

  -- Room must exist and be live.
  SELECT * INTO v_room
  FROM public.live_audio_rooms
  WHERE "Id" = p_room_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;

  IF v_room."Status" != 'live' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_live');
  END IF;

  -- User must be a member.
  SELECT * INTO v_member
  FROM public.live_room_members
  WHERE "RoomId" = p_room_id
    AND "UserId" = v_uid
    AND "LeftAt" IS NULL;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_member');
  END IF;

  -- Banned check.
  IF EXISTS (
    SELECT 1 FROM public.live_room_bans
    WHERE room_id = p_room_id AND user_id = v_uid
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'banned');
  END IF;

  -- Slow mode: rate limit non-host users.
  IF v_member."Role" != 'host' AND v_room."SlowModeEnabled" THEN
    SELECT "CreatedAt" INTO v_last_sent
    FROM public.live_room_messages
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "DeletedAt" IS NULL
    ORDER BY "CreatedAt" DESC
    LIMIT 1;
    IF v_last_sent IS NOT NULL AND
       now() - v_last_sent < make_interval(secs => v_room."SlowModeSeconds") THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'slow_mode');
    END IF;
  END IF;

  -- Followers-only: non-host users must follow the host creator.
  IF v_member."Role" != 'host' AND v_room."FollowersOnly" THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.user_follows
      WHERE follower_id = v_uid AND following_id = v_room."HostCreatorId"
    ) THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'followers_only');
    END IF;
  END IF;

  -- Reply validation: parent message must exist in the same room.
  IF p_reply_to_id IS NOT NULL THEN
    SELECT "UserId" INTO v_reply_user_id
    FROM public.live_room_messages
    WHERE "Id" = p_reply_to_id AND "RoomId" = p_room_id;

    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'reply_cross_room');
    END IF;
  END IF;

  -- Insert the message.
  INSERT INTO public.live_room_messages (
    "Id", "RoomId", "UserId", "Message", "MessageType", "ReplyToId", "CreatedAt", "UpdatedAt"
  ) VALUES (
    gen_random_uuid(), p_room_id, v_uid, v_trimmed, v_msg_type,
    p_reply_to_id, now(), now()
  );

  -- Bump analytics.
  UPDATE public.live_room_analytics
  SET "TotalMessages" = "TotalMessages" + 1,
      "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;