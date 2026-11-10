-- Disposable, empty local Postgres database only. Run with psql -v
-- migration_file=<absolute path to authorize_private_scripture migration>.
-- Tests the actual migration under authenticated roles, then rolls back.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
END $$;
CREATE SCHEMA auth;
CREATE SCHEMA realtime;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
  $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
CREATE FUNCTION realtime.topic() RETURNS text LANGUAGE sql STABLE AS
  $$ SELECT current_setting('realtime.topic', true) $$;
CREATE TABLE public.live_audio_rooms (
  "Id" uuid PRIMARY KEY, "PublicId" bigint UNIQUE,
  "HostCreatorId" uuid, "Status" text
);
CREATE TABLE public.live_room_members (
  "RoomId" uuid, "UserId" uuid, "Role" text, "LeftAt" timestamptz
);
CREATE TABLE public.live_room_bans (room_id uuid, user_id uuid);
CREATE TABLE realtime.messages (
  id integer, extension text, payload jsonb,event text,topic text,private boolean,
  inserted_at timestamp NOT NULL DEFAULT timezone('utc',now())
);
CREATE TABLE public.scripture_test_sends(payload jsonb,event text,topic text,private boolean);
-- Platform boundary stub with the catalog-confirmed realtime.send signature.
-- Authorization under test comes from the exact repository migration.
CREATE FUNCTION realtime.send(payload jsonb,event text,topic text,private boolean DEFAULT true)
RETURNS void LANGUAGE sql AS $$
  INSERT INTO public.scripture_test_sends VALUES($1,$2,$3,$4);
  INSERT INTO realtime.messages(id,extension,payload,event,topic,private)
  VALUES(100,'broadcast',$1,$2,$3,$4)
$$;
GRANT SELECT ON public.scripture_test_sends TO authenticated;
ALTER TABLE realtime.messages ENABLE ROW LEVEL SECURITY;
-- An unrelated permissive policy must not re-enable scripture socket writes.
CREATE POLICY unrelated_broadcast_sender ON realtime.messages
  FOR INSERT TO authenticated WITH CHECK (true);
ALTER TABLE public.live_audio_rooms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_room_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_room_bans ENABLE ROW LEVEL SECURITY;
-- Model the final source-table read policies too: nested authorization
-- predicates execute with the caller's SELECT privileges and RLS.
CREATE POLICY live_rooms_select_public ON public.live_audio_rooms
  FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY members_select_public ON public.live_room_members
  FOR SELECT TO authenticated USING (true);
CREATE POLICY bans_select_own_or_host ON public.live_room_bans
  FOR SELECT TO authenticated USING (
    user_id=auth.uid() OR EXISTS (
      SELECT 1 FROM public.live_audio_rooms r
      WHERE r."Id"=live_room_bans.room_id AND r."HostCreatorId"=auth.uid()
    )
  );
GRANT USAGE ON SCHEMA auth, realtime TO anon, authenticated;
GRANT SELECT ON public.live_audio_rooms, public.live_room_members,
  public.live_room_bans TO authenticated;
GRANT SELECT, INSERT ON realtime.messages TO anon, authenticated;
\i :migration_file
-- Re-applying the exact migration must preserve the access boundary.
\i :migration_file

INSERT INTO public.live_audio_rooms VALUES
  ('00000000-0000-0000-0000-000000000001', 7,
   '10000000-0000-0000-0000-000000000001', 'live'),
  ('00000000-0000-0000-0000-000000000002', 8,
   '10000000-0000-0000-0000-000000000008', 'live'),
  ('00000000-0000-0000-0000-000000000003', 9,
   '10000000-0000-0000-0000-000000000001', 'ended');
INSERT INTO public.live_room_members VALUES
  ('00000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000002', 'co_host', null),
  ('00000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000003', 'listener', null),
  ('00000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000005', 'co_host', now()),
  ('00000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000006', 'co_host', null);
INSERT INTO public.live_room_bans VALUES
  ('00000000-0000-0000-0000-000000000001',
   '10000000-0000-0000-0000-000000000006');
INSERT INTO realtime.messages(id,extension) VALUES (1, 'broadcast'), (2, 'presence');

CREATE FUNCTION pg_temp.assert_access(
  user_suffix text, topic_name text, can_read boolean, can_send boolean
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE visible boolean;
BEGIN
  PERFORM set_config('request.jwt.claim.sub',
    '10000000-0000-0000-0000-' || lpad(user_suffix, 12, '0'), true);
  PERFORM set_config('realtime.topic', topic_name, true);
  SELECT EXISTS(SELECT 1 FROM realtime.messages WHERE id = 1) INTO visible;
  IF visible IS DISTINCT FROM can_read THEN
    RAISE EXCEPTION 'Read permission mismatch for user % topic %', user_suffix, topic_name;
  END IF;
  IF EXISTS(SELECT 1 FROM realtime.messages WHERE id = 2) THEN
    RAISE EXCEPTION 'Scripture policies exposed Presence messages';
  END IF;
  BEGIN
    INSERT INTO realtime.messages(id,extension) VALUES (3, 'broadcast');
    IF NOT can_send THEN
      RAISE EXCEPTION 'Unauthorized send succeeded for user % topic %', user_suffix, topic_name;
    END IF;
  EXCEPTION WHEN insufficient_privilege THEN
    IF can_send THEN RAISE; END IF;
  END;
END $$;

CREATE FUNCTION pg_temp.assert_publish(
  user_suffix text, room_id bigint, event_name text, payload jsonb, allowed boolean
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE before_count bigint;
BEGIN
  PERFORM set_config('request.jwt.claim.sub',
    CASE WHEN user_suffix IS NULL THEN '' ELSE
      '10000000-0000-0000-0000-' || lpad(user_suffix,12,'0') END,true);
  SELECT count(*) INTO before_count FROM public.scripture_test_sends;
  BEGIN
    PERFORM public.broadcast_live_scripture(room_id,event_name,payload);
    IF NOT allowed THEN RAISE EXCEPTION 'Unauthorized publishing succeeded'; END IF;
  EXCEPTION WHEN insufficient_privilege OR invalid_parameter_value THEN
    IF allowed THEN RAISE; END IF;
  END;
  IF (SELECT count(*) FROM public.scripture_test_sends) <> before_count + (CASE WHEN allowed THEN 1 ELSE 0 END) THEN
    RAISE EXCEPTION 'Unexpected send count for user % room %',user_suffix,room_id;
  END IF;
END $$;

SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_publish('1',7,'scripture_shared','{"fullText":"Host passage"}',true);
SELECT pg_temp.assert_publish('2',7,'scripture_shared','{"fullText":"Co-host passage"}',true);
SELECT pg_temp.assert_publish('1',7,'scripture_clear','{"ignored":"fields"}',true);
DO $$ BEGIN
  IF EXISTS(SELECT 1 FROM public.scripture_test_sends WHERE topic<>'scripture:7' OR private IS DISTINCT FROM true)
    OR NOT EXISTS(SELECT 1 FROM public.scripture_test_sends WHERE event='scripture_clear' AND payload - 'id'='{}') THEN
    RAISE EXCEPTION 'Publishing did not canonicalize topic, privacy and clear payload';
  END IF;
END $$;
SELECT pg_temp.assert_publish('3',7,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('4',7,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('5',7,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('6',7,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('1',8,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('1',9,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish(NULL,7,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('1',NULL,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('1',0,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('1',-1,'scripture_shared','{}',false);
SELECT pg_temp.assert_publish('1',7,'forged_event','{}',false);
SELECT pg_temp.assert_publish('1',7,NULL,'{}',false);
SELECT pg_temp.assert_publish('1',7,'scripture_shared',NULL,false);
SELECT pg_temp.assert_publish('1',7,'scripture_shared','[]',false);
SELECT pg_temp.assert_publish('1',7,'scripture_shared',jsonb_build_object('fullText',repeat('x',65536)),false);
SELECT pg_temp.assert_access('1', 'scripture:7', true, false);
SELECT pg_temp.assert_access('2', 'scripture:7', true, false);
SELECT pg_temp.assert_access('3', 'scripture:7', true, false);
SELECT pg_temp.assert_access('4', 'scripture:7', false, false);
SELECT pg_temp.assert_access('5', 'scripture:7', false, false);
SELECT pg_temp.assert_access('6', 'scripture:7', false, false);
SELECT pg_temp.assert_access('1', 'scripture:8', false, false);
SELECT pg_temp.assert_access('1', 'scripture:9', false, false);
SELECT pg_temp.assert_access('1', 'scripture:07', false, false);
SELECT pg_temp.assert_access('1', 'scripture:7:spoof', false, false);
SELECT pg_temp.assert_access('1', 'scripture:999999999999999999999999999999', false, false);
RESET ROLE;
UPDATE public.live_room_members SET "Role" = 'listener'
WHERE "UserId" = '10000000-0000-0000-0000-000000000002';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_access('2', 'scripture:7', true, false);
SELECT pg_temp.assert_publish('2',7,'scripture_shared','{}',false);
RESET ROLE;
DO $$ BEGIN
  IF has_function_privilege('anon','public.broadcast_live_scripture(bigint,text,jsonb)','execute') THEN
    RAISE EXCEPTION 'Anonymous role can publish through RPC';
  END IF;
END $$;
SET LOCAL ROLE anon;
SELECT pg_temp.assert_access('1', 'scripture:7', false, false);
RESET ROLE;
-- Model the managed function swallowing an internal INSERT failure. The
-- guarded RPC must fail instead of acknowledging an absent submission.
CREATE OR REPLACE FUNCTION realtime.send(payload jsonb,event text,topic text,private boolean DEFAULT true)
RETURNS void LANGUAGE plpgsql AS $$ BEGIN
  RAISE WARNING 'WarnSendingBroadcastMessage: simulated unavailable partition';
END $$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000001',true);
DO $$ BEGIN
  BEGIN
    PERFORM public.broadcast_live_scripture(7,'scripture_shared','{}');
    RAISE EXCEPTION 'Missing broadcast submission was acknowledged';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
  END;
END $$;
RESET ROLE;
ROLLBACK;
\echo 'Private scripture broadcast policies: 13 admission/direct-send cases, 19 publish RPC cases and 1 swallowed-send-error case passed (including demotion, rerun and source-table RLS).'
