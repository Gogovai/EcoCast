CREATE OR REPLACE FUNCTION public.end_stale_rooms(p_max_age interval DEFAULT '00:30:00'::interval)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      AND (NOT v_demo OR "HostCreatorId"::text NOT LIKE '20000000-%')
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
$function$;;