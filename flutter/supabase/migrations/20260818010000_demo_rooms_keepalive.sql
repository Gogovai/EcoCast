-- ============================================================================
-- EcoCast · Demo-room keep-alive
-- ----------------------------------------------------------------------------
-- The six seeded demo rooms have no real host process to heartbeat them, so
-- the stale-room cleanup kept auto-ending them and the Live tab rendered
-- empty in a fresh demo database. Demo rooms are identified by their fixed
-- seed host UUIDs (`20000000-…`, the seeded demo creators) and are exempt
-- from the auto-end sweep; real rooms (random UUID hosts) still end after
-- the stale window. The demo rooms are restored to `live` here as well.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.end_stale_rooms(p_max_age interval DEFAULT interval '30 minutes')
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
      -- Seeded demo rooms have no host process to heartbeat them; exempt
      -- them so the demo Live tab stays populated. Real hosts get the full
      -- crash window (their app heartbeats every ~30s).
      AND "HostCreatorId" NOT LIKE '20000000-%'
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

-- ── Restore the six seeded demo rooms to `live` ─────────────────────────
UPDATE public.live_audio_rooms
SET "Status" = 'live',
    "StartedAt" = now() - interval '30 minutes',
    "LastHeartbeatAt" = now(),
    "UpdatedAt" = now()
WHERE "Id" IN (
  '50000000-0000-0000-0000-000000000001',
  '50000000-0000-0000-0000-000000000002',
  '50000000-0000-0000-0000-000000000003',
  '50000000-0000-0000-0000-000000000004',
  '50000000-0000-0000-0000-000000000005',
  '50000000-0000-0000-0000-000000000006'
);
