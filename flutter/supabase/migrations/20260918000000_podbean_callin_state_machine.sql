-- ═════════════════════════════════════════════════════════════════════
-- Podbean Live call-in state machine (2023–2024 documented behavior)
--
-- Reference (Podbean docs / blog, 2021–2024 product behavior):
--   • "Up to 8 speakers can call in at any one time" → 8 call-in slots.
--   • "Added a call-in waiting list" → pending requests are a queue.
--   • Hosts "invite listeners as speakers directly" → invite claims a slot.
--   • Host "can click their profile photo → Disconnect, or Mute them".
--
-- What this migration does (audit findings fixed at the root):
--   1. live_speaker_requests gains a 'cancelled' state (client withdraw).
--   2. live_callin_slots: 8 explicit slots per room — the seat ledger.
--   3. request_to_speak: guards (bans / stage-requests toggle / live room /
--      membership / no duplicate active request / speaker limit) + slot
--      claim. No auto-request anywhere: the client calls this explicitly.
--   4. cancel_speaker_request: withdraw releases the held slot.
--   5. approve_speaker_request: host/co-host only, pending-only, slot
--      claimed from the requester's held slot, member promoted.
--   6. reject_speaker_request: pending-only guard, releases the slot.
--   7. invite_speaker: host/co-host only, bans respected, slot claimed.
--   8. mute_speaker / disconnect_speaker: host stage controls as RPCs
--      (no more client-side table writes).
--   9. leave_stage releases the speaker's slot.
--  10. end_live_room + end_stale_rooms free every slot.
--  11. send_live_message restored to the full gate chain: bans (muted vs
--      banned distinguished), membership REQUIRED, ChatMode='muted'
--      enforced, slow mode exempts host/co-host/speaker/moderator.
--  12. Realtime: speaker requests + members join the publication (with
--      replica identity full) so all clients see state transitions.
-- ═════════════════════════════════════════════════════════════════════

-- ── 1. Speaker request states ────────────────────────────────────────
ALTER TABLE public.live_speaker_requests
  DROP CONSTRAINT IF EXISTS live_speaker_requests_status_check;
ALTER TABLE public.live_speaker_requests
  ADD CONSTRAINT live_speaker_requests_status_check
  CHECK (status IN ('pending', 'approved', 'rejected', 'cancelled'));

-- ── 2. Call-in slots (the 8-seat ledger) ─────────────────────────────
CREATE TABLE IF NOT EXISTS public.live_callin_slots (
  room_id     uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  slot_index  integer NOT NULL CHECK (slot_index BETWEEN 0 AND 7),
  member_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  status      text NOT NULL DEFAULT 'free'
              CHECK (status IN ('free', 'held', 'occupied')),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (room_id, slot_index)
);
CREATE INDEX IF NOT EXISTS idx_callin_slots_room
  ON public.live_callin_slots (room_id, status);

ALTER TABLE public.live_callin_slots ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "slots readable in room context" ON public.live_callin_slots;
CREATE POLICY "slots readable in room context"
  ON public.live_callin_slots FOR SELECT
  USING (true);

-- Slots are only ever mutated by the SECURITY DEFINER RPCs below.
REVOKE INSERT, UPDATE, DELETE ON public.live_callin_slots FROM authenticated, anon;

COMMENT ON TABLE public.live_callin_slots IS
  'Podbean-style 8 call-in seats. held = seat reserved for a pending '
  'speaker request; occupied = seat held by an active speaker. Mutated '
  'only by SECURITY DEFINER RPCs.';

-- Seed slots for rooms that are already live.
INSERT INTO public.live_callin_slots (room_id, slot_index)
SELECT r."Id", s
FROM public.live_audio_rooms r
CROSS JOIN generate_series(0, 7) AS s
WHERE r."Status" = 'live'
  AND NOT EXISTS (
    SELECT 1 FROM public.live_callin_slots x WHERE x.room_id = r."Id"
  )
ON CONFLICT DO NOTHING;

-- ── 3. Shared helpers ────────────────────────────────────────────────
-- Stage-event display name: users.full_name is the canonical field,
-- profiles.display_name and username are fallbacks (the live_room_messages
-- system events must not hardcode a column that may not be populated).
CREATE OR REPLACE FUNCTION public.p_display_name(p_user_id uuid)
RETURNS text
LANGUAGE sql STABLE
SET search_path = public
AS $$
  SELECT COALESCE(
    NULLIF(u.full_name, ''),
    NULLIF(p.display_name, ''),
    NULLIF(u.username, ''),
    'Someone'
  )
  FROM public.users u
  LEFT JOIN public.profiles p ON p.id = u.id
  WHERE u.id = p_user_id;
$$;
CREATE OR REPLACE FUNCTION public.p_count_speakers(p_room_id uuid)
RETURNS integer
LANGUAGE sql STABLE
SET search_path = public
AS $$
  SELECT count(*)::integer FROM public.live_room_members
  WHERE "RoomId" = p_room_id
    AND "Role" IN ('host', 'co_host', 'speaker')
    AND "LeftAt" IS NULL;
$$;

CREATE OR REPLACE FUNCTION public.p_claim_slot(p_room_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_taken boolean := false;
  v_on_stage integer;
  i integer;
BEGIN
  -- Already holding/occupying a seat? Reuse it (idempotent claim).
  UPDATE public.live_callin_slots
  SET status = 'held', member_user_id = p_user_id, updated_at = now()
  WHERE room_id = p_room_id
    AND member_user_id = p_user_id
    AND status IN ('held', 'occupied');
  IF FOUND THEN RETURN true; END IF;

  -- Occupancy of the room right now (host + co-hosts + speakers on seats).
  SELECT count(*) INTO v_on_stage FROM public.live_room_members
  WHERE "RoomId" = p_room_id
    AND "Role" IN ('host', 'co_host', 'speaker')
    AND "LeftAt" IS NULL;
  IF v_on_stage >= 8 THEN RETURN false; END IF;

  -- Claim the first free seat. Row-by-row so two concurrent claimers
  -- serialize on the row lock: the loser re-evaluates `status = 'free'`,
  -- matches zero rows, and moves on to the next seat.
  FOR i IN 0..7 LOOP
    UPDATE public.live_callin_slots
    SET status = 'held', member_user_id = p_user_id, updated_at = now()
    WHERE room_id = p_room_id AND slot_index = i AND status = 'free'
    RETURNING true INTO v_taken;
    EXIT WHEN v_taken;
  END LOOP;
  RETURN COALESCE(v_taken, false);
END;
$$;

CREATE OR REPLACE FUNCTION public.p_release_slot(p_room_id uuid, p_user_id uuid)
RETURNS void
LANGUAGE sql
SET search_path = public
AS $$
  UPDATE public.live_callin_slots
  SET status = 'free', member_user_id = NULL, updated_at = now()
  WHERE room_id = p_room_id AND member_user_id = p_user_id;
$$;

-- ── 4. Request to speak (the explicit call-in flow) ──────────────────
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
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;
  IF v_room."Status" <> 'live' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_live');
  END IF;
  IF v_room."IsLocked" AND v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_locked');
  END IF;
  IF v_room."StageRequestsEnabled" = false THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'stage_requests_disabled');
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.live_room_bans
    WHERE room_id = p_room_id AND user_id = v_uid
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'banned');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_member');
  END IF;

  -- Host / co-host are already on stage.
  IF EXISTS (
    SELECT 1 FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL
      AND "Role" IN ('host', 'co_host', 'speaker')
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'already_speaker');
  END IF;

  -- Waiting list discipline: one live request per user.
  IF EXISTS (
    SELECT 1 FROM public.live_speaker_requests
    WHERE room_id = p_room_id AND user_id = v_uid AND status = 'pending'
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'already_pending');
  END IF;

  -- No free seats and nothing held → room is full.
  IF NOT public.p_claim_slot(p_room_id, v_uid) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
  END IF;

  INSERT INTO public.live_speaker_requests (room_id, user_id)
  VALUES (p_room_id, v_uid);

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 5. Withdraw (releases the held seat) ─────────────────────────────
CREATE OR REPLACE FUNCTION public.cancel_speaker_request(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  UPDATE public.live_speaker_requests
  SET status = 'cancelled', decided_at = now()
  WHERE room_id = p_room_id AND user_id = v_uid AND status = 'pending';

  PERFORM public.p_release_slot(p_room_id, v_uid);

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 6. Host approves a queued request ────────────────────────────────
CREATE OR REPLACE FUNCTION public.approve_speaker_request(p_room_id uuid, p_request_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_req public.live_speaker_requests%ROWTYPE;
  v_is_cohost boolean;
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;

  v_is_cohost := v_room."HostCreatorId" = v_uid OR EXISTS (
    SELECT 1 FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL
      AND "Role" = 'co_host'
  );
  IF NOT v_is_cohost THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;

  SELECT * INTO v_req FROM public.live_speaker_requests WHERE id = p_request_id;
  IF v_req.id IS NULL OR v_req.room_id <> p_room_id THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'request_not_found');
  END IF;
  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_pending');
  END IF;

  -- The requester must still be in the room.
  IF NOT EXISTS (
    SELECT 1 FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "UserId" = v_req.user_id AND "LeftAt" IS NULL
  ) THEN
    PERFORM public.p_release_slot(p_room_id, v_req.user_id);
    UPDATE public.live_speaker_requests
    SET status = 'cancelled', decided_at = now()
    WHERE id = p_request_id;
    RETURN jsonb_build_object('ok', false, 'reason', 'not_member');
  END IF;

  -- Claim the seat (idempotent via the requester's held slot).
  IF NOT public.p_claim_slot(p_room_id, v_req.user_id) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
  END IF;

  UPDATE public.live_speaker_requests
  SET status = 'approved', decided_at = now()
  WHERE id = p_request_id;

  UPDATE public.live_room_members
  SET "Role" = 'speaker', "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = v_req.user_id;

  UPDATE public.live_callin_slots
  SET status = 'occupied', updated_at = now()
  WHERE room_id = p_room_id AND member_user_id = v_req.user_id;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = public.p_count_speakers(p_room_id), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  -- Room event visible to every client through the message stream.
  INSERT INTO public.live_room_messages
    ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
  VALUES
    (gen_random_uuid(), p_room_id, v_req.user_id,
     public.p_display_name(v_req.user_id) || ' joined the stage', 'system', now(), now());

  RETURN jsonb_build_object('ok', true, 'user_id', v_req.user_id);
END;
$$;

-- ── 7. Host rejects a queued request (releases the seat) ─────────────
CREATE OR REPLACE FUNCTION public.reject_speaker_request(p_room_id uuid, p_request_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_req public.live_speaker_requests%ROWTYPE;
  v_is_cohost boolean;
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;

  v_is_cohost := v_room."HostCreatorId" = v_uid OR EXISTS (
    SELECT 1 FROM public.live_room_members
    WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL
      AND "Role" = 'co_host'
  );
  IF NOT v_is_cohost THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;

  SELECT * INTO v_req FROM public.live_speaker_requests WHERE id = p_request_id;
  IF v_req.id IS NULL OR v_req.room_id <> p_room_id THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'request_not_found');
  END IF;
  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_pending');
  END IF;

  UPDATE public.live_speaker_requests
  SET status = 'rejected', decided_at = now()
  WHERE id = p_request_id;

  PERFORM public.p_release_slot(p_room_id, v_req.user_id);

  RETURN jsonb_build_object('ok', true, 'user_id', v_req.user_id);
END;
$$;

-- ── 8. Host invites a listener straight onto the stage ───────────────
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
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL OR v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.live_room_bans
    WHERE room_id = p_room_id AND user_id = p_user_id
  ) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'banned');
  END IF;

  IF NOT public.p_claim_slot(p_room_id, p_user_id) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
  END IF;

  INSERT INTO public.live_room_members
    ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, p_user_id, 'speaker', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_room_members
  SET "Role" = 'speaker', "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = p_user_id;

  UPDATE public.live_callin_slots
  SET status = 'occupied', updated_at = now()
  WHERE room_id = p_room_id AND member_user_id = p_user_id;

  UPDATE public.live_speaker_requests
  SET status = 'approved', decided_at = now()
  WHERE room_id = p_room_id AND user_id = p_user_id AND status = 'pending';

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = public.p_count_speakers(p_room_id), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_messages
    ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
  VALUES
    (gen_random_uuid(), p_room_id, p_user_id,
     public.p_display_name(p_user_id) || ' joined the stage', 'system', now(), now());

  RETURN jsonb_build_object('ok', true, 'user_id', p_user_id);
END;
$$;

-- ── 9. Host stage controls: mute / disconnect ────────────────────────
CREATE OR REPLACE FUNCTION public.mute_speaker(p_room_id uuid, p_user_id uuid, p_muted boolean)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL OR v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;
  IF p_user_id = v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'cannot_mute_self');
  END IF;

  UPDATE public.live_room_members
  SET "IsMuted" = COALESCE(p_muted, true), "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = p_user_id
    AND "Role" IN ('speaker', 'co_host') AND "LeftAt" IS NULL;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_speaker');
  END IF;

  RETURN jsonb_build_object('ok', true, 'user_id', p_user_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.disconnect_speaker(p_room_id uuid, p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL OR v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;
  IF p_user_id = v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'cannot_disconnect_self');
  END IF;

  UPDATE public.live_room_members
  SET "Role" = 'listener', "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = p_user_id
    AND "Role" IN ('speaker', 'co_host') AND "LeftAt" IS NULL;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_speaker');
  END IF;

  PERFORM public.p_release_slot(p_room_id, p_user_id);

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = public.p_count_speakers(p_room_id), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_messages
    ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
  VALUES
    (gen_random_uuid(), p_room_id, p_user_id,
     public.p_display_name(p_user_id) || ' left the stage', 'system', now(), now());

  RETURN jsonb_build_object('ok', true, 'user_id', p_user_id);
END;
$$;

-- ── 10. leave_stage releases the seat ────────────────────────────────
CREATE OR REPLACE FUNCTION public.leave_stage(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  UPDATE public.live_room_members
  SET "Role" = 'listener', "IsMuted" = false, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = v_uid
    AND "Role" IN ('speaker', 'co_host') AND "LeftAt" IS NULL;

  IF FOUND THEN
    PERFORM public.p_release_slot(p_room_id, v_uid);
    UPDATE public.live_audio_rooms
    SET "SpeakerCount" = public.p_count_speakers(p_room_id), "UpdatedAt" = now()
    WHERE "Id" = p_room_id;
  END IF;

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 10a. set_member_role joins the slot ledger ──────────────────────
-- Carries the sprint5 body (host-only, self-demotion guard, cap on new
-- stage seats) and adds: demotion to listener releases the seat, promotion
-- to speaker/co_host claims one. removeSpeaker (set_member_role →
-- 'listener') therefore doubles as the Podbean Disconnect control.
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
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;
  IF p_role NOT IN ('listener', 'speaker', 'co_host') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'invalid_role');
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_missing');
  END IF;
  IF v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;
  IF p_user_id = v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'cannot_change_host');
  END IF;

  IF p_role = 'listener' THEN
    UPDATE public.live_room_members
    SET "Role" = 'listener', "IsMuted" = false, "UpdatedAt" = now()
    WHERE "RoomId" = p_room_id AND "UserId" = p_user_id AND "LeftAt" IS NULL;

    PERFORM public.p_release_slot(p_room_id, p_user_id);
  ELSE
    -- Promotion claims a seat unless the member already holds one.
    IF NOT EXISTS (
      SELECT 1 FROM public.live_room_members
      WHERE "RoomId" = p_room_id AND "UserId" = p_user_id
        AND "Role" IN ('speaker', 'co_host') AND "LeftAt" IS NULL
    ) THEN
      IF NOT public.p_claim_slot(p_room_id, p_user_id) THEN
        RETURN jsonb_build_object('ok', false, 'reason', 'speaker_limit');
      END IF;
    END IF;

    INSERT INTO public.live_room_members
      ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
    VALUES (gen_random_uuid(), p_room_id, p_user_id, p_role, now(), false, now(), now())
    ON CONFLICT DO NOTHING;

    UPDATE public.live_room_members
    SET "Role" = p_role, "LeftAt" = NULL, "IsMuted" = false, "UpdatedAt" = now()
    WHERE "RoomId" = p_room_id AND "UserId" = p_user_id;

    UPDATE public.live_callin_slots
    SET status = 'occupied', updated_at = now()
    WHERE room_id = p_room_id AND member_user_id = p_user_id;
  END IF;

  UPDATE public.live_audio_rooms
  SET "SpeakerCount" = public.p_count_speakers(p_room_id), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 10b. start_live_room seeds the 8 seats for new rooms ─────────────
-- Carries the current body (server-side creator guard from the 20260904
-- hardening) and seeds the call-in slots, so every new room starts with
-- 8 free seats. Without this, post-migration rooms could never seat
-- anyone (the migration backfill only covers rooms that already exist).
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
  IF NOT EXISTS (
    SELECT 1 FROM public.users WHERE id = v_uid AND role IN ('creator', 'admin')
  ) THEN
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

  -- Podbean parity: every room opens with exactly 8 call-in seats.
  INSERT INTO public.live_callin_slots (room_id, slot_index)
  SELECT v_room."Id", s FROM generate_series(0, 7) AS s
  ON CONFLICT DO NOTHING;

  RETURN jsonb_build_object(
    'ok', true,
    'room_id', v_room."Id",
    'public_id', v_room."PublicId",
    'title', v_room."Title"
  );
END;
$$;

-- ── 11. Room end frees every seat ────────────────────────────────────
CREATE OR REPLACE FUNCTION public.end_live_room(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;
  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL OR v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;

  UPDATE public.live_audio_rooms
  SET "Status" = 'ended', "EndedAt" = now(), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  DELETE FROM public.live_room_presence WHERE "RoomId" = p_room_id;
  UPDATE public.live_callin_slots
  SET status = 'free', member_user_id = NULL, updated_at = now()
  WHERE room_id = p_room_id;
  UPDATE public.live_speaker_requests
  SET status = 'cancelled', decided_at = now()
  WHERE room_id = p_room_id AND status = 'pending';

  UPDATE public.live_room_analytics
  SET "CurrentListeners" = 0, "RoomDuration" =
        extract(epoch from (now() - v_room."StartedAt"))::double precision,
      "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'room_id', p_room_id);
END;
$$;

-- Stale-room sweep frees seats too (service_role only, as hardened).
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

    UPDATE public.live_callin_slots
    SET status = 'free', member_user_id = NULL, updated_at = now()
    WHERE room_id = v_room."Id";

    UPDATE public.live_speaker_requests
    SET status = 'cancelled', decided_at = now()
    WHERE room_id = v_room."Id" AND status = 'pending';

    UPDATE public.live_room_analytics
    SET "CurrentListeners" = 0, "UpdatedAt" = now()
    WHERE "RoomId" = v_room."Id";

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

-- ── 12. send_live_message: the full chat gate chain (root fix) ───────
-- Restores: membership requirement, ChatMode='muted' enforcement, muted
-- vs banned distinction, slow-mode exemptions for privileged roles.
-- A legacy 3-arg overload from earlier migrations stays registered
-- alongside this one and makes PostgREST fail with PGRST203 (it cannot
-- choose between candidates). Drop it - both clients call the RPC with
-- named parameters, so the 4-arg version serves every call.
DROP FUNCTION IF EXISTS public.send_live_message(uuid, text, text);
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
  v_reply_user_id uuid;
  v_ban_reason text;
  v_last_sent timestamptz;
  v_trimmed text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  IF p_message IS NULL OR length(trim(p_message)) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'empty_message');
  END IF;

  v_trimmed := trim(p_message);
  IF length(v_trimmed) > 2000 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'message_too_long', 'max_length', 2000);
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'room_not_found');
  END IF;
  IF v_room."Status" != 'live' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_live');
  END IF;

  -- Sender must be an active member of the room.
  SELECT * INTO v_member
  FROM public.live_room_members
  WHERE "RoomId" = p_room_id
    AND "UserId" = v_uid
    AND "LeftAt" IS NULL;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_member');
  END IF;

  -- Bans: a mute (reason 'muted') is NOT a ban — distinct reason returned.
  SELECT reason INTO v_ban_reason
  FROM public.live_room_bans
  WHERE room_id = p_room_id AND user_id = v_uid
  LIMIT 1;
  IF v_ban_reason IS NOT NULL THEN
    RETURN jsonb_build_object(
      'ok', false,
      'reason',
      CASE WHEN v_ban_reason = 'muted' THEN 'muted' ELSE 'banned' END
    );
  END IF;

  -- Slow mode never applies to host / co-host / speaker / moderator.
  IF v_member."Role" = 'listener' AND v_room."SlowModeEnabled" THEN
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

  -- Chat muted by the host: listeners and speakers are silenced, staff
  -- (host / co-host / moderator) can still post.
  IF v_room."ChatMode" = 'muted'
     AND v_member."Role" IN ('listener', 'speaker') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'chat_muted');
  END IF;

  -- Followers-only: listeners must follow the host creator.
  IF v_member."Role" = 'listener' AND v_room."FollowersOnly" THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.user_follows
      WHERE follower_id = v_uid AND following_id = v_room."HostCreatorId"
    ) THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'followers_only');
    END IF;
  END IF;

  -- Reply target must exist in the same room.
  IF p_reply_to_id IS NOT NULL THEN
    SELECT "UserId" INTO v_reply_user_id
    FROM public.live_room_messages
    WHERE "Id" = p_reply_to_id AND "RoomId" = p_room_id;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'reason', 'reply_cross_room');
    END IF;
  END IF;

  INSERT INTO public.live_room_messages (
    "Id", "RoomId", "UserId", "Message", "MessageType", "ReplyToId", "CreatedAt", "UpdatedAt"
  ) VALUES (
    gen_random_uuid(), p_room_id, v_uid, v_trimmed, p_message_type,
    p_reply_to_id, now(), now()
  );

  UPDATE public.live_room_analytics
  SET "TotalMessages" = "TotalMessages" + 1, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 13. Realtime: stage transitions must broadcast ───────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND tablename = 'live_speaker_requests' AND schemaname = 'public'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.live_speaker_requests;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND tablename = 'live_room_members' AND schemaname = 'public'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.live_room_members;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND tablename = 'live_callin_slots' AND schemaname = 'public'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.live_callin_slots;
  END IF;
END
$$;

ALTER TABLE public.live_speaker_requests REPLICA IDENTITY FULL;
ALTER TABLE public.live_room_members REPLICA IDENTITY FULL;
ALTER TABLE public.live_callin_slots REPLICA IDENTITY FULL;

-- ── 14. Grants ───────────────────────────────────────────────────────
GRANT SELECT ON public.live_callin_slots TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_to_speak(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_speaker_request(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_speaker_request(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_speaker_request(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.invite_speaker(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mute_speaker(uuid, uuid, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.disconnect_speaker(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_stage(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_member_role(uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.end_live_room(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_live_room(text, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_live_message(uuid, text, text, uuid) TO authenticated;
-- end_stale_rooms stays service_role-only (production hardening invariant).
REVOKE EXECUTE ON FUNCTION public.end_stale_rooms(interval) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.end_stale_rooms(interval) TO service_role;
