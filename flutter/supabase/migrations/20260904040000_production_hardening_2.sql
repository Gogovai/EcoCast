-- ============================================================================
-- EcoCast · Production Hardening (Phase 4)
-- ----------------------------------------------------------------------------
-- Closes the remaining findings of the 2026-09-04 forensic audit that were
-- not already addressed by Phase 0-3:
--
--   1. Defense-in-depth: non-negative CHECK constraints on coins / creator
--      wallets. Direct UPDATE was revoked in Phase 0 (P0-1), but a future
--      bug in any SECURITY DEFINER RPC must not be able to mint balances.
--   2. approve_speaker_request: verify the request belongs to the room the
--      host is approving it for (was: host of room A could promote a request
--      made in room B — cross-room confusion).
--   3. Purge demo seed content from the production path. The seed migrations
--      (demo creators, podcasts, episodes, comments, wallets, the seeded
--      admin, six demo live rooms) still run in EVERY environment; they were
--      only ended (not removed) by Phase 0. When `app_secrets.demo_mode` is
--      not 'true', remove the demo rows so production shows only real data.
--      The gift catalog and coin packages are product data and stay.
--
-- Safe to run on existing databases and on a fresh migration chain.
-- ============================================================================

-- ── 1. Non-negative balance constraints (defense-in-depth) ───────────────
-- Balances are only mutated by SECURITY DEFINER RPCs (Phase 0 revoked direct
-- client UPDATE); these constraints make a negative balance impossible even
-- if a future RPC has a bug. Existing rows are validated on ADD — a violation
-- signals data corruption worth surfacing, not silently accepting.
ALTER TABLE public.coins
  DROP CONSTRAINT IF EXISTS coins_balance_non_negative;
ALTER TABLE public.coins
  ADD CONSTRAINT coins_balance_non_negative CHECK ("Balance" >= 0);

ALTER TABLE public.creator_wallets
  DROP CONSTRAINT IF EXISTS creator_wallets_available_non_negative;
ALTER TABLE public.creator_wallets
  ADD CONSTRAINT creator_wallets_available_non_negative CHECK ("AvailableBalance" >= 0);

ALTER TABLE public.creator_wallets
  DROP CONSTRAINT IF EXISTS creator_wallets_pending_non_negative;
ALTER TABLE public.creator_wallets
  ADD CONSTRAINT creator_wallets_pending_non_negative CHECK ("PendingBalance" >= 0);

-- ── 2. approve_speaker_request: cross-room guard ─────────────────────────
-- The request row is looked up by id only; the host of room A could approve
-- a request that belongs to room B and promote that user in room A. The
-- request must belong to the room being approved.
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

  -- The request must have been made against THIS room (host of room A must
  -- not approve a request raised in room B).
  IF v_req.room_id IS DISTINCT FROM p_room_id THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'request_room_mismatch');
  END IF;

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

-- ── 3. Purge demo seed content when demo mode is off ─────────────────────
-- Seed migrations (2026080402/05/06/26) insert demo creators, podcasts,
-- episodes, comments, wallet fixtures, the seeded admin, and six demo live
-- rooms with fixed UUIDs. Phase 0 ended the demo rooms but left every other
-- row. With demo_mode off (production default), remove the demo data so
-- discovery/live/wallets show only real content. All dependent rows cascade
-- (profiles, settings, coins, wallets, follows, notifications, playlists,
-- bookmarks, history, room members/messages/presence/reactions/analytics).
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
    -- Demo live rooms (seeded 20260804050000; Phase 0 ended them — remove).
    DELETE FROM public.live_audio_rooms
    WHERE "Id" IN (
      '50000000-0000-0000-0000-000000000001',
      '50000000-0000-0000-0000-000000000002',
      '50000000-0000-0000-0000-000000000003',
      '50000000-0000-0000-0000-000000000004',
      '50000000-0000-0000-0000-000000000005',
      '50000000-0000-0000-0000-000000000006'
    );

    -- Demo podcasts (seeded 20260804020000; cascades episodes → comments,
    -- playlist_items, bookmarks, listening_history, downloads).
    DELETE FROM public.podcasts
    WHERE "Id" IN (
      '30000000-0000-0000-0000-000000000001',
      '30000000-0000-0000-0000-000000000002',
      '30000000-0000-0000-0000-000000000003',
      '30000000-0000-0000-0000-000000000004',
      '30000000-0000-0000-0000-000000000005',
      '30000000-0000-0000-0000-000000000006'
    );

    -- Demo creators (20000000-*) + the seeded admin (70000000-*) — the admin
    -- cannot authenticate (password 'x'); real admins are provisioned via
    -- bootstrap_admin. Cascades users → profiles/settings/creator_profiles/
    -- coins/creator_wallets/payout_methods/follows/notifications/roles.
    DELETE FROM auth.users
    WHERE id IN (
      '20000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002',
      '20000000-0000-0000-0000-000000000003',
      '20000000-0000-0000-0000-000000000004',
      '20000000-0000-0000-0000-000000000005',
      '70000000-0000-0000-0000-000000000001'
    );

    -- Rebuild hashtag aggregates from the remaining (real) catalog.
    PERFORM public.refresh_hashtags();
  END IF;
END
$$;