-- ============================================================================
-- EcoCast · Sprint 4 — Live resilience & discovery
-- ----------------------------------------------------------------------------
-- * Host heartbeat (`heartbeat_live_room`) so rooms are never stuck 'live'
--   when the host's app dies without calling `end_live_room`.
-- * `end_stale_rooms()` — crash-safe room cleanup (also runs on a pg_cron
--   schedule and lazily from `get_live_rooms`).
-- * `get_live_rooms()` — self-healing catalog query with category filter,
--   backend search (title/description ILIKE), follower-first ordering,
--   and offset pagination.
-- * `get_live_categories()` — categories derived from the live room rows.
-- ============================================================================

-- ── 1. Heartbeat column ───────────────────────────────────────────────────
-- NOT NULL DEFAULT now(): a freshly created room is never "stale" before
-- its first heartbeat (the host app heartbeats every ~30s, so there is a
-- window after creation where no heartbeat exists yet).
ALTER TABLE public.live_audio_rooms
  ADD COLUMN IF NOT EXISTS "LastHeartbeatAt" timestamptz NOT NULL DEFAULT now();

-- ── 2. Host heartbeat RPC ─────────────────────────────────────────────────
-- Called by the hosting app every ~30s while the room is live. Only the
-- room's host may heartbeat.
CREATE OR REPLACE FUNCTION public.heartbeat_live_room(p_room_id uuid)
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
  IF v_room."Id" IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Room not found');
  END IF;
  IF v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Only the host can heartbeat');
  END IF;

  UPDATE public.live_audio_rooms
  SET "LastHeartbeatAt" = now(), "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'room_id', p_room_id);
END;
$$;

GRANT EXECUTE ON FUNCTION public.heartbeat_live_room(uuid) TO authenticated;

-- ── 3. Stale-room cleanup ─────────────────────────────────────────────────
-- Ends any room whose heartbeat is older than `p_max_age`. Idempotent and
-- safe to run on every catalog read and from cron.
CREATE OR REPLACE FUNCTION public.end_stale_rooms(p_max_age interval DEFAULT interval '3 minutes')
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer := 0;
  v_room record;
BEGIN
  FOR v_room IN
    SELECT "Id" FROM public.live_audio_rooms
    WHERE "Status" = 'live'
      AND "LastHeartbeatAt" < now() - p_max_age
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

GRANT EXECUTE ON FUNCTION public.end_stale_rooms(interval) TO authenticated;

-- ── 4. Live room catalog (self-healing, searchable, paginated, follows-first) ──
CREATE OR REPLACE FUNCTION public.get_live_rooms(
  p_category text DEFAULT NULL,
  p_search text DEFAULT NULL,
  p_viewer_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS SETOF public.live_audio_rooms
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Lazy self-heal: never return a stale room.
  PERFORM public.end_stale_rooms();

  RETURN QUERY
  SELECT r.*
  FROM public.live_audio_rooms r
  LEFT JOIN public.user_follows f
         ON f.follower_id = p_viewer_id AND f.following_id = r."HostCreatorId"
  WHERE r."Status" = 'live'
    AND (p_category IS NULL OR r."Category" = p_category)
    AND (p_search IS NULL OR r."Title" ILIKE '%' || p_search || '%'
         OR r."Description" ILIKE '%' || p_search || '%')
  ORDER BY (f.following_id IS NOT NULL) DESC,
           r."ListenerCount" DESC,
           r."StartedAt" DESC
  LIMIT p_limit OFFSET p_offset;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_live_rooms(text, text, uuid, integer, integer)
  TO anon, authenticated;

-- ── 5. Live categories (from real live rooms, never hardcoded) ────────────
CREATE OR REPLACE FUNCTION public.get_live_categories()
RETURNS TABLE (name text)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT DISTINCT r."Category"
  FROM public.live_audio_rooms r
  WHERE r."Status" = 'live'
    AND r."Category" IS NOT NULL AND r."Category" <> ''
  ORDER BY 1;
$$;

GRANT EXECUTE ON FUNCTION public.get_live_categories() TO anon, authenticated;

-- ── 6. Missing index for the cleanup scan ─────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_live_rooms_cleanup
  ON public.live_audio_rooms ("Status", "LastHeartbeatAt");

-- ── 7. Scheduled cleanup (guarded: some local setups lack pg_cron) ─────────
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule(
      'ecocast-end-stale-live-rooms',
      '* * * * *',
      $cron$SELECT public.end_stale_rooms(interval '5 minutes')$cron$
    );
  END IF;
END;
$$;
