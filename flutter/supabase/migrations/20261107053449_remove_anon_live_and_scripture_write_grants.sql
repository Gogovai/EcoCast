-- Applied to production as 20261107053449 (PostgreSQL 17).
-- Removes unsafe anonymous direct writes and TRUNCATE/MAINTAIN privileges.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
ON public.live_audio_rooms, public.live_room_members,
   public.live_room_presence, public.live_speaker_requests,
   public.bible_scripture_cache
FROM anon;
