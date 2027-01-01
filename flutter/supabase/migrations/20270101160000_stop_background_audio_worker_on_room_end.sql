-- Queue cleanup whenever a room with selected/playing background audio ends,
-- even when the selected public audio object is not in the temporary bg-music
-- folder. The cleanup worker now also terminates the LiveKit publisher.
CREATE OR REPLACE FUNCTION public.room_music_cleanup_room(p_ticket uuid)
RETURNS uuid
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT j.room_id
  FROM private.room_music_cleanup j
  JOIN public.live_audio_rooms r ON r."Id" = j.room_id
  WHERE j.ticket = p_ticket
    AND r."Status" = 'ended'
  LIMIT 1;
$function$;

REVOKE ALL ON FUNCTION public.room_music_cleanup_room(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.room_music_cleanup_room(uuid) TO service_role;

CREATE OR REPLACE FUNCTION private.queue_room_music_cleanup()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  job uuid;
BEGIN
  IF NEW."Status" <> 'ended'
    OR OLD."Status" IS NOT DISTINCT FROM NEW."Status"
  THEN
    RETURN NEW;
  END IF;

  -- A selected URL covers normal podcast-library tracks and paused tracks;
  -- the object-path check covers an in-flight play request whose Flutter
  -- metadata write has not completed yet.
  IF NEW."BackgroundAudioUrl" IS NULL
    AND NEW."BackgroundAudioPlaying" IS NOT TRUE
    AND NOT EXISTS (
      SELECT 1
      FROM storage.objects
      WHERE bucket_id = 'audio'
        AND name LIKE NEW."HostCreatorId"::text
          || '/bg-music/' || NEW."PublicId"::text || '/%'
    )
  THEN
    RETURN NEW;
  END IF;

  INSERT INTO private.room_music_cleanup(room_id)
  VALUES (NEW."Id")
  ON CONFLICT (room_id)
  DO UPDATE SET queued_at = now()
  RETURNING ticket INTO job;

  PERFORM net.http_post(
    url := 'https://rxhtbajuimtfnjbqhfji.supabase.co/functions/v1/cleanup-room-music',
    body := jsonb_build_object('ticket', job),
    timeout_milliseconds := 55000
  );

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Unable to schedule temporary music cleanup';
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.queue_room_music_cleanup() FROM PUBLIC, anon, authenticated;
