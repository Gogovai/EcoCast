BEGIN;

INSERT INTO auth.users
  (id, instance_id, email, encrypted_password, email_confirmed_at,
   raw_user_meta_data, aud, role, created_at, updated_at)
VALUES
  ('f5000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
   'music-cleanup-host@test.local', 'x', now(), '{"full_name":"Music Cleanup Host"}',
   'authenticated', 'authenticated', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
VALUES
  ('f5000000-0000-0000-0000-000000000001', 'music-cleanup-host@test.local',
   'music_cleanup_host', 'Music Cleanup Host', 'creator', now(), now())
ON CONFLICT (id) DO UPDATE SET
  email = EXCLUDED.email, username = EXCLUDED.username,
  full_name = EXCLUDED.full_name, role = EXCLUDED.role, updated_at = now();

INSERT INTO public.live_audio_rooms
  ("Id", "HostCreatorId", "Title", "Category", "Language", "Status",
   "IsRecording", "SaveAsPodcast", "ListenerCount", "ReactionCount", "GiftCount",
   "SpeakerCount", "CreatedAt", "StartedAt", "EndedAt", "IsLocked",
   "HostMicMuted", "SlowModeEnabled", "SlowModeSeconds", "FollowersOnly",
   "ChatMode", "LastHeartbeatAt", "GiftsEnabled", "StageRequestsEnabled", "MaxSpeakers",
   "BackgroundAudioUrl", "BackgroundAudioPlaying")
VALUES
  ('f6000000-0000-0000-0000-000000000001',
   'f5000000-0000-0000-0000-000000000001',
   'Music cleanup ended room', 'talk', 'en', 'ended',
   false, false, 0, 0, 0, 0, now(), now()-interval '1 hour', now(), false,
   false, false, 0, false, 'normal', now()-interval '1 hour', true, true, 8,
   'https://rxhtbajuimtfnjbqhfji.supabase.co/storage/v1/object/public/audio/test-track.mp3', false);

SELECT plan(4);

DO $$
DECLARE
  v_ticket uuid;
BEGIN
  INSERT INTO private.room_music_cleanup(room_id)
  VALUES ('f6000000-0000-0000-0000-000000000001')
  ON CONFLICT (room_id) DO UPDATE SET queued_at=now()
  RETURNING ticket INTO v_ticket;

  IF public.room_music_cleanup_room(v_ticket) IS DISTINCT FROM
     'f6000000-0000-0000-0000-000000000001'::uuid THEN
    RAISE EXCEPTION 'cleanup ticket did not resolve to its ended room';
  END IF;

  DELETE FROM private.room_music_cleanup WHERE ticket=v_ticket;

  IF public.room_music_cleanup_room(v_ticket) IS NOT NULL THEN
    RAISE EXCEPTION 'consumed cleanup ticket remained valid';
  END IF;
END;
$$;

SELECT ok(has_function_privilege('service_role','public.room_music_cleanup_room(uuid)','execute'),
          'service role can resolve cleanup room tickets');
SELECT ok(NOT has_function_privilege('anon','public.room_music_cleanup_room(uuid)','execute'),
          'anonymous role cannot resolve cleanup room tickets');
SELECT ok(NOT has_function_privilege('authenticated','public.room_music_cleanup_room(uuid)','execute'),
          'authenticated users cannot resolve cleanup room tickets');
SELECT ok(has_function_privilege('service_role','public.room_music_cleanup_batch(uuid)','execute'),
          'service role can process cleanup batches');

SELECT * FROM finish();
ROLLBACK;
