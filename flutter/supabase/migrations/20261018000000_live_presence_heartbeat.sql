CREATE INDEX IF NOT EXISTS idx_live_presence_room_status_last_seen
  ON public.live_room_presence ("RoomId", "Status", "LastSeen");

CREATE OR REPLACE FUNCTION public.heartbeat_live_presence(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_role text;
  v_listener_count integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.live_audio_rooms
    WHERE "Id" = p_room_id AND "Status" = 'live'
  ) THEN
    RAISE EXCEPTION 'Room not found or not live';
  END IF;

  SELECT "Role"
  INTO v_role
  FROM public.live_room_members
  WHERE "RoomId" = p_room_id
    AND "UserId" = v_uid
    AND "LeftAt" IS NULL
  ORDER BY "JoinedAt" DESC
  LIMIT 1;

  IF v_role IS NULL THEN
    RAISE EXCEPTION 'Active room membership required';
  END IF;

  UPDATE public.live_room_presence
  SET "Status" = 'online',
      "Role" = v_role,
      "LastSeen" = now()
  WHERE "RoomId" = p_room_id
    AND "UserId" = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Room presence not found';
  END IF;

  UPDATE public.live_room_presence
  SET "Status" = 'offline'
  WHERE "RoomId" = p_room_id
    AND "Status" = 'online'
    AND "LastSeen" < now() - interval '90 seconds';

  SELECT count(*)
  INTO v_listener_count
  FROM public.live_room_presence
  WHERE "RoomId" = p_room_id
    AND "Status" = 'online'
    AND "Role" = 'listener'
    AND "LastSeen" >= now() - interval '90 seconds';

  UPDATE public.live_audio_rooms
  SET "ListenerCount" = v_listener_count
  WHERE "Id" = p_room_id;

  UPDATE public.live_room_analytics
  SET "CurrentListeners" = v_listener_count,
      "PeakListeners" = greatest("PeakListeners", v_listener_count),
      "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'role', v_role);
END;
$$;

REVOKE ALL ON FUNCTION public.heartbeat_live_presence(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.heartbeat_live_presence(uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.prune_stale_live_room_presence()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_pruned integer;
BEGIN
  UPDATE public.live_room_presence
  SET "Status" = 'offline'
  WHERE "Status" = 'online'
    AND "LastSeen" < now() - interval '90 seconds';

  GET DIAGNOSTICS v_pruned = ROW_COUNT;

  WITH live_counts AS (
    SELECT
      r."Id" AS room_id,
      count(p."UserId") FILTER (
        WHERE p."Status" = 'online'
          AND p."Role" = 'listener'
          AND p."LastSeen" >= now() - interval '90 seconds'
      )::integer AS listener_count
    FROM public.live_audio_rooms r
    LEFT JOIN public.live_room_presence p ON p."RoomId" = r."Id"
    WHERE r."Status" = 'live'
    GROUP BY r."Id"
  )
  UPDATE public.live_audio_rooms r
  SET "ListenerCount" = live_counts.listener_count
  FROM live_counts
  WHERE r."Id" = live_counts.room_id
    AND r."ListenerCount" IS DISTINCT FROM live_counts.listener_count;

  WITH live_counts AS (
    SELECT
      r."Id" AS room_id,
      count(p."UserId") FILTER (
        WHERE p."Status" = 'online'
          AND p."Role" = 'listener'
          AND p."LastSeen" >= now() - interval '90 seconds'
      )::integer AS listener_count
    FROM public.live_audio_rooms r
    LEFT JOIN public.live_room_presence p ON p."RoomId" = r."Id"
    WHERE r."Status" = 'live'
    GROUP BY r."Id"
  )
  UPDATE public.live_room_analytics a
  SET "CurrentListeners" = live_counts.listener_count,
      "PeakListeners" = greatest(a."PeakListeners", live_counts.listener_count),
      "UpdatedAt" = now()
  FROM live_counts
  WHERE a."RoomId" = live_counts.room_id
    AND a."CurrentListeners" IS DISTINCT FROM live_counts.listener_count;

  RETURN v_pruned;
END;
$$;

REVOKE ALL ON FUNCTION public.prune_stale_live_room_presence()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.prune_stale_live_room_presence()
  TO service_role;

DO $$
DECLARE
  v_job bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    SELECT jobid
    INTO v_job
    FROM cron.job
    WHERE jobname = 'ecocast-prune-stale-live-presence';

    IF v_job IS NOT NULL THEN
      PERFORM cron.unschedule(v_job);
    END IF;

    PERFORM cron.schedule(
      'ecocast-prune-stale-live-presence',
      '* * * * *',
      'SELECT public.prune_stale_live_room_presence()'
    );
  END IF;
END;
$$;
