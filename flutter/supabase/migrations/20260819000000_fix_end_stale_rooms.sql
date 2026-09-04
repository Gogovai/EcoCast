-- ============================================================================
-- EcoCast · Fix: end_stale_rooms uuid LIKE comparison
-- ----------------------------------------------------------------------------
-- The Live tab was failing with:
--   operator does not exist: uuid !~~ unknown
-- because end_stale_rooms compared the uuid column "HostCreatorId" with a
-- text pattern using NOT LIKE. Cast the column to text first so the seed-room
-- exemption works and get_live_rooms (which calls end_stale_rooms lazily)
-- returns the room catalog instead of erroring out.
-- ============================================================================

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
      -- Seeded demo rooms have no host process to heartbeat them; exempt
      -- them so the demo Live tab stays populated. Real hosts get the full
      -- crash window (their app heartbeats every ~30s).
      -- (uuid column cast to text — uuid !~~ text is not a valid operator.)
      AND "HostCreatorId"::text NOT LIKE '20000000-%'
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
