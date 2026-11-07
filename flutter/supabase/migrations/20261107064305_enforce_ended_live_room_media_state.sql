-- PROPOSED ONLY: stage/test this before applying as a versioned migration.
-- Production stale data was reconciled once on 2026-11-07. This prevents
-- recurrence in room-end RPCs, scheduled stale-room cleanup, and owner writes.
-- Deliberately do NOT change RecordingMetadata: abandoned Egress job metadata
-- is needed for forensic inspection and possible remote recovery.
CREATE OR REPLACE FUNCTION public.enforce_ended_live_room_media_flags()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF NEW."Status" = 'ended' THEN
    NEW."IsRecording" := false;
    NEW."BackgroundAudioPlaying" := false;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.enforce_ended_live_room_media_flags()
FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_enforce_ended_room_media_flags
ON public.live_audio_rooms;

CREATE TRIGGER trg_enforce_ended_room_media_flags
BEFORE INSERT OR UPDATE OF "Status","IsRecording","BackgroundAudioPlaying"
ON public.live_audio_rooms
FOR EACH ROW
EXECUTE FUNCTION public.enforce_ended_live_room_media_flags();

UPDATE public.live_audio_rooms
SET "IsRecording" = false, "BackgroundAudioPlaying" = false,
    "UpdatedAt" = now()
WHERE "Status" = 'ended'
  AND ("IsRecording" = true OR "BackgroundAudioPlaying" = true);

-- Staging requirements: end a room during background audio and Egress;
-- check flags are false, the room is not joinable, LiveKit is disconnected,
-- and that a finalized audio file/episode still exists or is recoverable.
-- Do not interpret metadata.egress_active as proof the remote job is running.
