-- Close active non-host memberships whenever a live room ends.
-- Keep the host membership row for the existing host-membership invariant.
-- The same cleanup is applied to heartbeat-expired rooms.
CREATE OR REPLACE FUNCTION rpc_internal.end_live_room(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
  v_ended_at timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authenticated');
  END IF;

  SELECT * INTO v_room
  FROM public.live_audio_rooms
  WHERE "Id" = p_room_id
  FOR UPDATE;

  IF v_room."Id" IS NULL OR v_room."HostCreatorId" <> v_uid THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'not_authorized');
  END IF;

  v_ended_at := COALESCE(v_room."EndedAt", now());

  UPDATE public.live_audio_rooms
  SET "Status" = 'ended',
      "EndedAt" = v_ended_at,
      "ListenerCount" = 0,
      "SpeakerCount" = 0,
      "BackgroundAudioPlaying" = false,
      "UpdatedAt" = now()
  WHERE "Id" = p_room_id;

  -- Preserve the host row, but close every non-host membership atomically.
  UPDATE public.live_room_members
  SET "LeftAt" = v_ended_at, "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id
    AND "UserId" <> v_room."HostCreatorId"
    AND "LeftAt" IS NULL;

  DELETE FROM public.live_room_presence
  WHERE "RoomId" = p_room_id;

  UPDATE public.live_callin_slots
  SET status = 'free', member_user_id = NULL, updated_at = now()
  WHERE room_id = p_room_id;

  UPDATE public.live_speaker_requests
  SET status = 'cancelled', decided_at = now()
  WHERE room_id = p_room_id AND status = 'pending';

  UPDATE public.live_room_analytics
  SET "CurrentListeners" = 0,
      "RoomDuration" = CASE
        WHEN v_room."StartedAt" IS NULL THEN "RoomDuration"
        ELSE GREATEST(0, extract(epoch FROM (v_ended_at - v_room."StartedAt"))::double precision)
      END,
      "UpdatedAt" = now()
  WHERE "RoomId" = p_room_id;

  RETURN jsonb_build_object('ok', true, 'room_id', p_room_id);
END;
$function$;

-- Heartbeat cleanup must enforce the same membership invariant as an
-- explicit host end. Preserve the existing demo-room exception and
-- 30-minute default from the production function.
CREATE OR REPLACE FUNCTION public.end_stale_rooms(p_max_age interval DEFAULT interval '30 minutes')
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_count integer := 0;
  v_demo boolean := false;
  v_room record;
  v_ended_at timestamptz;
BEGIN
  IF to_regclass('public.app_secrets') IS NOT NULL THEN
    SELECT EXISTS (
      SELECT 1 FROM public.app_secrets
      WHERE name = 'demo_mode' AND value = 'true'
    ) INTO v_demo;
  END IF;

  FOR v_room IN
    SELECT "Id", "HostCreatorId", "StartedAt", "EndedAt"
    FROM public.live_audio_rooms
    WHERE "Status" = 'live'
      AND "LastHeartbeatAt" < now() - p_max_age
      AND (NOT v_demo OR "HostCreatorId"::text NOT LIKE '20000000-%')
    FOR UPDATE
  LOOP
    v_ended_at := COALESCE(v_room."EndedAt", now());

    UPDATE public.live_audio_rooms
    SET "Status" = 'ended',
        "EndedAt" = v_ended_at,
        "ListenerCount" = 0,
        "SpeakerCount" = 0,
        "BackgroundAudioPlaying" = false,
        "UpdatedAt" = now()
    WHERE "Id" = v_room."Id";

    UPDATE public.live_room_members
    SET "LeftAt" = v_ended_at, "UpdatedAt" = now()
    WHERE "RoomId" = v_room."Id"
      AND "UserId" <> v_room."HostCreatorId"
      AND "LeftAt" IS NULL;

    DELETE FROM public.live_room_presence
    WHERE "RoomId" = v_room."Id";

    UPDATE public.live_callin_slots
    SET status = 'free', member_user_id = NULL, updated_at = now()
    WHERE room_id = v_room."Id";

    UPDATE public.live_speaker_requests
    SET status = 'cancelled', decided_at = now()
    WHERE room_id = v_room."Id" AND status = 'pending';

    UPDATE public.live_room_analytics
    SET "CurrentListeners" = 0,
        "RoomDuration" = CASE
          WHEN v_room."StartedAt" IS NULL THEN "RoomDuration"
          ELSE GREATEST(0, extract(epoch FROM (v_ended_at - v_room."StartedAt"))::double precision)
        END,
        "UpdatedAt" = now()
    WHERE "RoomId" = v_room."Id";

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$function$;

-- Repair historical ended rooms without deleting membership history.
UPDATE public.live_room_members m
SET "LeftAt" = COALESCE(r."EndedAt", m."JoinedAt", m."CreatedAt", now()),
    "UpdatedAt" = COALESCE(r."EndedAt", now())
FROM public.live_audio_rooms r
WHERE m."RoomId" = r."Id"
  AND r."Status" = 'ended'
  AND m."UserId" <> r."HostCreatorId"
  AND m."LeftAt" IS NULL;

UPDATE public.live_audio_rooms
SET "ListenerCount" = 0, "SpeakerCount" = 0, "BackgroundAudioPlaying" = false
WHERE "Status" = 'ended'
  AND ("ListenerCount" <> 0 OR "SpeakerCount" <> 0 OR "BackgroundAudioPlaying" IS DISTINCT FROM false);

UPDATE public.live_room_analytics a
SET "CurrentListeners" = 0, "UpdatedAt" = now()
FROM public.live_audio_rooms r
WHERE a."RoomId" = r."Id" AND r."Status" = 'ended'
  AND a."CurrentListeners" <> 0;
