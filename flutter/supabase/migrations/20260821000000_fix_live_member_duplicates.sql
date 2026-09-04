-- ============================================================================
-- EcoCast · fix_live_member_duplicates
-- ----------------------------------------------------------------------------
-- Bug: `join_live_room` inserted a brand-new `live_room_members` row on every
-- join (the PK `Id` is a fresh uuid, so `ON CONFLICT DO NOTHING` never fired).
-- Any user who joined a room twice without leaving in between ended up with
-- two rows where `"LeftAt" IS NULL` — and the app's `.maybeSingle()` queries
-- (stage status, comment enrichment) throw a PostgrestException 406
-- ("JSON object requested, multiple rows returned") when that happens.
--
-- Fix:
--   1. `join_live_room` now closes any prior active membership for the same
--      (room, user) before inserting — mirroring what `leave_live_room` does.
--   2. A partial unique index on (RoomId, UserId) WHERE "LeftAt" IS NULL is the
--      DB-level backstop so duplicates can never accumulate again.
--   3. Clean-up pass removes existing duplicate active rows (keeps the newest).
-- ============================================================================

-- ── 1. Close prior memberships in join_live_room ─────────────────────────
CREATE OR REPLACE FUNCTION public.join_live_room(p_room_id uuid)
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
  IF EXISTS (SELECT 1 FROM public.live_room_bans WHERE room_id = p_room_id AND user_id = v_uid) THEN
    RAISE EXCEPTION 'You are banned from this room';
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RAISE EXCEPTION 'Room not found'; END IF;
  IF v_room."IsLocked" AND v_room."HostCreatorId" <> v_uid THEN
    RAISE EXCEPTION 'This room is locked';
  END IF;

  -- Close any prior active membership (join is idempotent per room).
  UPDATE public.live_room_members
  SET "LeftAt" = now(), "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id AND "UserId" = v_uid AND "LeftAt" IS NULL;

  INSERT INTO public.live_room_presence ("RoomId", "UserId", "Status", "Role", "JoinedAt", "LastSeen")
  VALUES (p_room_id, v_uid, 'online', 'listener', now(), now())
  ON CONFLICT ("RoomId", "UserId") DO UPDATE SET "Status" = 'online', "LastSeen" = now();

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_uid, 'listener', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_audio_rooms
  SET "ListenerCount" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_analytics ("RoomId", "CurrentListeners", "PeakListeners")
  VALUES (
    p_room_id,
    (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online'),
    (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
  )
  ON CONFLICT ("RoomId") DO UPDATE SET
    "CurrentListeners" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online'),
    "PeakListeners" = GREATEST(
      public.live_room_analytics."PeakListeners",
      (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
    );

  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ── 2. DB-level backstop: one active membership per (room, user) ──────────
DROP INDEX IF EXISTS idx_live_room_members_one_active;
CREATE UNIQUE INDEX idx_live_room_members_one_active
  ON public.live_room_members ("RoomId", "UserId")
  WHERE "LeftAt" IS NULL;

-- ── 3. Clean up existing duplicate active rows (keep the newest join) ─────
-- Use a stable row-number ranking so the deletion is deterministic.
WITH ranked AS (
  SELECT "Id",
         ROW_NUMBER() OVER (
           PARTITION BY "RoomId", "UserId"
           ORDER BY "JoinedAt" DESC, "CreatedAt" DESC
         ) AS rn
  FROM public.live_room_members
  WHERE "LeftAt" IS NULL
)
DELETE FROM public.live_room_members m
USING ranked r
WHERE m."Id" = r."Id" AND r.rn > 1;

-- Keep the room listener counters consistent with the cleaned roster.
UPDATE public.live_audio_rooms r
SET "ListenerCount" = (
  SELECT count(*) FROM public.live_room_presence p
  WHERE p."RoomId" = r."Id" AND p."Status" = 'online'
)
WHERE EXISTS (
  SELECT 1 FROM public.live_room_presence p WHERE p."RoomId" = r."Id"
);
