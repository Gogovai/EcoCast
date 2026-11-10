-- Scripture overlays are room-scoped, authenticated private broadcasts.
-- A public channel previously let a listener impersonate the host or clear
-- everybody's scripture card. Compare canonical topics as text: arbitrary
-- topics never reach a numeric cast or match another room by prefix.
-- Realtime caches these permissions until join/token refresh; this protects
-- channel admission, and does not revoke an already-connected socket itself.
DROP POLICY IF EXISTS scripture_receive_room_members ON realtime.messages;
CREATE POLICY scripture_receive_room_members
ON realtime.messages FOR SELECT TO authenticated
USING (
  extension = 'broadcast'
  AND EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE (SELECT realtime.topic()) = 'scripture:' || r."PublicId"::text
      AND r."Status" = 'live'
      AND (
        r."HostCreatorId" = (SELECT auth.uid())
        OR EXISTS (
          SELECT 1 FROM public.live_room_members m
          WHERE m."RoomId" = r."Id"
            AND m."UserId" = (SELECT auth.uid())
            AND m."LeftAt" IS NULL
        )
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.live_room_bans b
        WHERE b.room_id = r."Id" AND b.user_id = (SELECT auth.uid())
      )
  )
);

-- A socket's authorization is cached, so it never gets publishing rights.
-- Rechecking the current role inside an RPC also rejects a demoted co-host
-- whose websocket still holds its original admission permissions.
DROP POLICY IF EXISTS scripture_send_room_hosts ON realtime.messages;
DROP POLICY IF EXISTS scripture_clients_receive_only ON realtime.messages;
CREATE POLICY scripture_clients_receive_only
ON realtime.messages AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK (coalesce((SELECT realtime.topic()), '') NOT LIKE 'scripture:%');

CREATE OR REPLACE FUNCTION public.broadcast_live_scripture(
  p_room_id bigint,
  p_event text,
  p_payload jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_broadcast_id uuid := gen_random_uuid();
  v_payload jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE='42501';
  END IF;
  IF p_room_id IS NULL OR p_room_id <= 0
     OR p_event IS NULL OR p_event NOT IN ('scripture_shared','scripture_clear')
     OR p_payload IS NULL OR jsonb_typeof(p_payload) <> 'object'
     OR octet_length(p_payload::text) > 65536 THEN
    RAISE EXCEPTION 'Invalid scripture broadcast' USING ERRCODE='22023';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.live_audio_rooms r
    WHERE r."PublicId"=p_room_id AND r."Status"='live'
      AND (r."HostCreatorId"=v_uid OR EXISTS (
        SELECT 1 FROM public.live_room_members m
        WHERE m."RoomId"=r."Id" AND m."UserId"=v_uid
          AND m."Role"='co_host' AND m."LeftAt" IS NULL
      ))
      AND NOT EXISTS (
        SELECT 1 FROM public.live_room_bans b
        WHERE b.room_id=r."Id" AND b.user_id=v_uid
      )
  ) THEN
    RAISE EXCEPTION 'Only current room hosts may broadcast scripture' USING ERRCODE='42501';
  END IF;
  -- No caller-provided topic or private flag reaches the platform API.
  v_payload := (CASE WHEN p_event='scripture_clear' THEN '{}'::jsonb ELSE p_payload END)
    || jsonb_build_object('id',v_broadcast_id::text);
  PERFORM realtime.send(
    v_payload,
    p_event,
    'scripture:' || p_room_id::text,
    true
  );
  -- realtime.send catches INSERT errors and raises only a warning. Confirm
  -- persistence of this unique submission so a partition/storage failure
  -- propagates to the caller. This confirms queuing, not websocket delivery.
  IF NOT EXISTS (
    SELECT 1 FROM realtime.messages m
    WHERE m.inserted_at >= timezone('utc',transaction_timestamp())
      AND m.payload->>'id'=v_broadcast_id::text
      AND m.topic='scripture:' || p_room_id::text
      AND m.event=p_event AND m.private=true AND m.extension='broadcast'
  ) THEN
    RAISE EXCEPTION 'Scripture broadcast could not be queued' USING ERRCODE='55000';
  END IF;
END;
$function$;
REVOKE ALL ON FUNCTION public.broadcast_live_scripture(bigint,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.broadcast_live_scripture(bigint,text,jsonb) TO authenticated;
