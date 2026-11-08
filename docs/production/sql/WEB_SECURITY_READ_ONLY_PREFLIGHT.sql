-- EcoCast: read-only production security preflight (2026-11-07).
-- Run in Supabase SQL editor or SQL tool. No inserts, updates or DDL.
-- Any FALSE in expected-true / TRUE in expected-false is a regression.
SELECT
  has_column_privilege('anon','public.profiles','display_name','SELECT') AS anon_can_read_public_profile,
  has_column_privilege('anon','public.profiles','contact_email','SELECT') AS anon_can_read_private_email__must_be_false,
  has_column_privilege('anon','public.profiles','date_of_birth','SELECT') AS anon_can_read_birth_date__must_be_false,
  has_function_privilege('anon','public.get_my_profile_sensitive()','EXECUTE') AS anon_can_call_private_profile__must_be_false,
  has_function_privilege('authenticated','public.get_my_profile_sensitive()','EXECUTE') AS auth_can_call_private_profile,
  has_column_privilege('anon','public.live_audio_rooms','Title','SELECT') AS anon_can_discover_room,
  has_column_privilege('anon','public.live_audio_rooms','RecordingMetadata','SELECT') AS anon_can_read_recording_metadata__must_be_false,
  has_column_privilege('anon','public.live_audio_rooms','BackgroundAudioUrl','SELECT') AS anon_can_read_background_audio__must_be_false;

SELECT c.relname,
       has_table_privilege('anon',c.oid,'SELECT') AS anon_select__must_be_false,
       has_table_privilege('anon',c.oid,'INSERT') AS anon_insert__must_be_false,
       has_table_privilege('anon',c.oid,'TRUNCATE') AS anon_truncate__must_be_false,
       has_table_privilege('anon',c.oid,'MAINTAIN') AS anon_maintain__must_be_false
FROM pg_class c
WHERE c.oid IN ('public.live_room_members'::regclass,
                'public.live_room_presence'::regclass,
                'public.live_speaker_requests'::regclass)
ORDER BY c.relname;

SELECT c.relname,
       has_table_privilege('anon',c.oid,'INSERT') AS anon_insert__must_be_false,
       has_table_privilege('anon',c.oid,'TRUNCATE') AS anon_truncate__must_be_false,
       has_table_privilege('anon',c.oid,'MAINTAIN') AS anon_maintain__must_be_false
FROM pg_class c
WHERE c.oid IN ('public.live_audio_rooms'::regclass,
                'public.bible_scripture_cache'::regclass)
ORDER BY c.relname;

-- Check which legacy feature-parity tables still need schema restoration.
SELECT x.table_name, to_regclass('public.'||x.table_name) IS NOT NULL AS exists_in_public
FROM (VALUES ('episode_chapters'),('fan_clubs'),('podcast_comments'),
 ('podcast_folder_items'),('podcast_folders'),('podcast_reviews'),
 ('podcast_user_settings'),('recordings'),('super_chats')) AS x(table_name)
ORDER BY x.table_name;

-- Historical migration drift must not be repaired by marking tables applied.
SELECT version,name FROM supabase_migrations.schema_migrations
WHERE version IN ('20260907000000','20261107052218','20261107053027',
                  '20261107053104','20261107053142','20261107053449')
ORDER BY version;
