-- ═════════════════════════════════════════════════════════════════════
-- Local behavior harness for the Podbean call-in state machine.
--
-- Builds a scratch database with the minimal schema the live feature
-- depends on, applies 20260918000000_podbean_callin_state_machine.sql,
-- then exercises the state machine with three simulated users
-- (host, listener A, listener B) impersonated per statement, with hard
-- assertions. Kept under scripts/ so Supabase's pgTAP runner does not execute it as a test. The real pgTAP suite (security_test.sql) stays authoritative.
--
-- Run:  psql -U postgres -d ecocast_harness -f supabase/scripts/callin_harness.sql
-- ═════════════════════════════════════════════════════════════════════
\set ON_ERROR_STOP on

-- ═══ 0. Minimal schema the live feature depends on ═══
-- Supabase's fixed roles must exist before the migration's REVOKE/GRANT
-- statements run.
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    CREATE ROLE service_role NOLOGIN BYPASSRLS;
  END IF;
END $$;

CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users (
  id uuid PRIMARY KEY,
  email text,
  instance_id uuid DEFAULT '00000000-0000-0000-0000-000000000000'::uuid,
  encrypted_password text DEFAULT 'x',
  email_confirmed_at timestamptz DEFAULT now(),
  raw_user_meta_data jsonb DEFAULT '{}'::jsonb,
  aud text DEFAULT 'authenticated',
  role text DEFAULT 'authenticated',
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.users (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email text,
  full_name text,
  display_name text,
  role text NOT NULL DEFAULT 'listener',
  avatar_url text,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.live_audio_rooms (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "PublicId" bigserial UNIQUE,
  "HostCreatorId" uuid NOT NULL REFERENCES public.users(id),
  "Title" text NOT NULL,
  "Description" text,
  "Category" text DEFAULT 'Other',
  "Language" text DEFAULT 'English',
  "CoverImageUrl" text,
  "Status" text NOT NULL DEFAULT 'live'
    CHECK ("Status" IN ('live', 'ended')),
  "IsLocked" boolean DEFAULT false,
  "IsRecording" boolean DEFAULT false,
  "SaveAsPodcast" boolean DEFAULT false,
  "StartedAt" timestamptz DEFAULT now(),
  "EndedAt" timestamptz,
  "LastHeartbeatAt" timestamptz DEFAULT now(),
  "ListenerCount" integer DEFAULT 0,
  "SpeakerCount" integer DEFAULT 0,
  "ReactionCount" integer DEFAULT 0,
  "MaxSpeakers" integer DEFAULT 8,
  "ChatMode" text DEFAULT 'normal',
  "SlowModeEnabled" boolean DEFAULT false,
  "SlowModeSeconds" integer DEFAULT 10,
  "FollowersOnly" boolean DEFAULT false,
  "StageRequestsEnabled" boolean DEFAULT true,
  "GiftsEnabled" boolean DEFAULT true,
  "GreetingMessage" text DEFAULT '',
  "CreatedAt" timestamptz DEFAULT now(),
  "UpdatedAt" timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.live_room_members (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "RoomId" uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  "UserId" uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  "Role" text NOT NULL DEFAULT 'listener'
    CHECK ("Role" IN ('host', 'co_host', 'speaker', 'moderator', 'listener')),
  "IsMuted" boolean NOT NULL DEFAULT false,
  "JoinedAt" timestamptz NOT NULL DEFAULT now(),
  "LeftAt" timestamptz,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_members_active
  ON public.live_room_members ("RoomId", "UserId") WHERE "LeftAt" IS NULL;

CREATE TABLE IF NOT EXISTS public.live_room_messages (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "RoomId" uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  "UserId" uuid REFERENCES public.users(id) ON DELETE SET NULL,
  "Message" text NOT NULL,
  "MessageType" text NOT NULL DEFAULT 'chat',
  "ReplyToId" uuid,
  "IsPinned" boolean DEFAULT false,
  "DeletedAt" timestamptz,
  "CreatedAt" timestamptz NOT NULL DEFAULT now(),
  "UpdatedAt" timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.live_room_bans (
  room_id uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (room_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.live_room_analytics (
  "RoomId" uuid PRIMARY KEY REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  "CurrentListeners" integer DEFAULT 0,
  "PeakListeners" integer DEFAULT 0,
  "TotalMessages" integer DEFAULT 0,
  "TotalReactions" integer DEFAULT 0,
  "RoomDuration" double precision DEFAULT 0,
  "UpdatedAt" timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.live_room_presence (
  "RoomId" uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  "UserId" uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  "Status" text DEFAULT 'online',
  "Role" text DEFAULT 'listener',
  "JoinedAt" timestamptz DEFAULT now(),
  "LastSeen" timestamptz DEFAULT now(),
  PRIMARY KEY ("RoomId", "UserId")
);

CREATE TABLE IF NOT EXISTS public.app_secrets (
  name text PRIMARY KEY,
  value text NOT NULL
);

CREATE TABLE IF NOT EXISTS public.live_speaker_requests (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  room_id uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now(),
  decided_at timestamptz
);
CREATE INDEX IF NOT EXISTS idx_speaker_requests_room
  ON public.live_speaker_requests (room_id, status, created_at);

CREATE TABLE IF NOT EXISTS public.live_room_reactions (
  "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "RoomId" uuid NOT NULL REFERENCES public.live_audio_rooms("Id") ON DELETE CASCADE,
  "UserId" uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  "ReactionType" text NOT NULL,
  "CreatedAt" timestamptz NOT NULL DEFAULT now()
);

-- The migration's realtime block expects Supabase's publication.
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    CREATE PUBLICATION supabase_realtime;
  END IF;
END $$;

-- auth.uid() shim: reads the impersonation GUC (Supabase's convention).
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid
LANGUAGE sql STABLE
AS $$ SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

-- ═══ 1b. join/leave RPCs (copied verbatim from the project chain:
-- 20260804040000_connect_live.sql as hardened by 20260915020000) ═══
CREATE OR REPLACE FUNCTION public.join_live_room(p_room_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF EXISTS (SELECT 1 FROM public.live_room_bans WHERE room_id = p_room_id AND user_id = v_uid) THEN
    RAISE EXCEPTION 'You are banned from this room';
  END IF;

  SELECT * INTO v_room FROM public.live_audio_rooms WHERE "Id" = p_room_id;
  IF v_room."Id" IS NULL THEN RAISE EXCEPTION 'Room not found'; END IF;
  IF v_room."IsLocked" AND v_room."HostCreatorId" <> v_uid THEN
    RAISE EXCEPTION 'This room is locked';
  END IF;

  INSERT INTO public.live_room_presence ("RoomId", "UserId", "Status", "Role", "JoinedAt", "LastSeen")
  VALUES (p_room_id, v_uid, 'online', 'listener', now(), now())
  ON CONFLICT ("RoomId", "UserId") DO UPDATE SET "Status" = 'online', "LastSeen" = now();

  INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  VALUES (gen_random_uuid(), p_room_id, v_uid, 'listener', now(), false, now(), now())
  ON CONFLICT DO NOTHING;

  UPDATE public.live_audio_rooms
  SET "ListenerCount" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
  WHERE "Id" = p_room_id;

  INSERT INTO public.live_room_analytics ("RoomId", "CurrentListeners", "PeakListeners")
  VALUES (
    p_room_id,
    (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online'),
    (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
  )
  ON CONFLICT ("RoomId") DO UPDATE SET
    "CurrentListeners" = (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online'),
    "PeakListeners" = greatest(
      live_room_analytics."PeakListeners",
      (SELECT count(*) FROM public.live_room_presence WHERE "RoomId" = p_room_id AND "Status" = 'online')
    ),
    "UpdatedAt" = now();

  RETURN jsonb_build_object('ok', true, 'room_id', p_room_id);
END;
$$;

GRANT EXECUTE ON FUNCTION public.join_live_room(uuid) TO authenticated;

-- users trigger shim: Supabase auto-creates public.users on signup.
CREATE OR REPLACE FUNCTION public.on_auth_user_created() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
AS $$
BEGIN
  INSERT INTO public.users (id, email, display_name)
  VALUES (NEW.id, NEW.email, coalesce(NEW.raw_user_meta_data->>'full_name', 'User'))
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.on_auth_user_created();

-- ═══ 1. The migration under test ═══
\i supabase/migrations/20260918000000_podbean_callin_state_machine.sql

-- ═══ 2. Fixtures: host (creator) + two listeners ═══
-- Host   H: 11111111-1111-1111-1111-111111111111
-- Alice  A: 22222222-2222-2222-2222-222222222222
-- Bob    B: 33333333-3333-3333-3333-333333333333
INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
  ('11111111-1111-1111-1111-111111111111', 'host@test.local', '{"full_name":"Host"}'),
  ('22222222-2222-2222-2222-222222222222', 'a@test.local',    '{"full_name":"Alice"}'),
  ('33333333-3333-3333-3333-333333333333', 'b@test.local',    '{"full_name":"Bob"}');

UPDATE public.users SET role = 'creator' WHERE id = '11111111-1111-1111-1111-111111111111';

-- Impersonation helper: set the jwt claim for the current transaction.
CREATE OR REPLACE FUNCTION public.h_act_as(p_uid uuid) RETURNS void
LANGUAGE sql AS $fn$
  SELECT set_config('request.jwt.claim.sub', p_uid::text, true);
$fn$;

-- Assertion helper: raise if actual <> expected.
CREATE OR REPLACE FUNCTION public.h_expect(p_actual text, p_expected text, p_label text)
RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  IF p_actual IS DISTINCT FROM p_expected THEN
    RAISE EXCEPTION 'ASSERT FAILED [%]: expected <%> got <%>', p_label, p_expected, p_actual;
  END IF;
  RAISE NOTICE 'PASS: %', p_label;
END;
$$;

-- ═══ 3. State machine scenarios ═══
DO $$
DECLARE
  v_room uuid;
  v_res jsonb;
  v_req uuid;
  v_req_b uuid;
  v_slots int;
BEGIN
  -- Host creates a room (start_live_room seeds 8 slots).
  PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
  v_res := public.start_live_room('Podbean parity room', 'Technology');
  PERFORM public.h_expect(v_res->>'ok', 'true', 'host creates room');
  v_room := (v_res->>'room_id')::uuid;

  SELECT count(*) INTO v_slots FROM public.live_callin_slots WHERE room_id = v_room;
  PERFORM public.h_expect(v_slots::text, '8', 'new room seeded with 8 call-in slots');

  -- Listeners join (join_live_room semantics via direct member inserts —
  -- join RPC needs presence tables only; use the real RPC where possible).
  PERFORM public.h_act_as('22222222-2222-2222-2222-222222222222');
  v_res := public.join_live_room(v_room);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'Alice joins room');

  PERFORM public.h_act_as('33333333-3333-3333-3333-333333333333');
  v_res := public.join_live_room(v_room);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'Bob joins room');

  -- ── Call-in: no auto request; explicit only ──
  PERFORM public.h_act_as('22222222-2222-2222-2222-222222222222');
  v_res := public.request_to_speak(v_room);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'Alice requests to speak (explicit)');
  v_req := (SELECT id FROM public.live_speaker_requests
            WHERE room_id = v_room AND user_id = '22222222-2222-2222-2222-222222222222'
              AND status = 'pending' LIMIT 1);

  -- Duplicate request rejected (waiting list discipline).
  v_res := public.request_to_speak(v_room);
  PERFORM public.h_expect(v_res->>'reason', 'already_pending', 'duplicate request rejected');

  -- Held exactly one seat while pending.
  SELECT count(*) INTO v_slots FROM public.live_callin_slots
  WHERE room_id = v_room AND member_user_id = '22222222-2222-2222-2222-222222222222';
  PERFORM public.h_expect(v_slots::text, '1', 'pending request holds exactly one seat');

  -- Bob requests too; two held seats.
  PERFORM public.h_act_as('33333333-3333-3333-3333-333333333333');
  v_res := public.request_to_speak(v_room);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'Bob requests to speak');
  v_req_b := (SELECT id FROM public.live_speaker_requests
              WHERE room_id = v_room AND user_id = '33333333-3333-3333-3333-333333333333'
                AND status = 'pending' LIMIT 1);

  -- Host approves Alice → speaker, seat occupied, system message emitted.
  PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
  v_res := public.approve_speaker_request(v_room, v_req);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'host approves Alice');

  PERFORM public.h_expect(
    (SELECT "Role" FROM public.live_room_members
     WHERE "RoomId" = v_room AND "UserId" = '22222222-2222-2222-2222-222222222222'
       AND "LeftAt" IS NULL LIMIT 1),
    'speaker', 'Alice promoted to speaker');

  PERFORM public.h_expect(
    (SELECT status FROM public.live_callin_slots
     WHERE room_id = v_room AND member_user_id = '22222222-2222-2222-2222-222222222222'),
    'occupied', 'Alice seat occupied');

  PERFORM public.h_expect(
    (SELECT count(*)::text FROM public.live_room_messages
     WHERE "RoomId" = v_room AND "MessageType" = 'system'
       AND "Message" LIKE '%Alice%joined the stage%'),
    '1', 'system message: Alice joined the stage');

  -- Double-approve rejected (not pending anymore).
  v_res := public.approve_speaker_request(v_room, v_req);
  PERFORM public.h_expect(v_res->>'reason', 'not_pending', 'double-approve rejected');

  -- Listener cannot approve.
  PERFORM public.h_act_as('33333333-3333-3333-3333-333333333333');
  v_res := public.approve_speaker_request(v_room, v_req_b);
  PERFORM public.h_expect(v_res->>'reason', 'not_authorized', 'listener cannot approve');

  -- Non-host cannot mute.
  v_res := public.mute_speaker(v_room, '22222222-2222-2222-2222-222222222222', true);
  PERFORM public.h_expect(v_res->>'reason', 'not_authorized', 'listener cannot mute speaker');

  -- Host mutes Alice.
  PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
  v_res := public.mute_speaker(v_room, '22222222-2222-2222-2222-222222222222', true);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'host mutes Alice');
  PERFORM public.h_expect(
    (SELECT "IsMuted"::text FROM public.live_room_members
     WHERE "RoomId" = v_room AND "UserId" = '22222222-2222-2222-2222-222222222222'
       AND "LeftAt" IS NULL LIMIT 1),
    'true', 'Alice member row IsMuted=true');

  -- ── Chat gates ──
  -- Speaker (muted member ≠ banned) can chat; mute ≠ ban.
  PERFORM public.h_act_as('22222222-2222-2222-2222-222222222222');
  v_res := public.send_live_message(v_room, 'hello from the stage');
  PERFORM public.h_expect(v_res->>'ok', 'true', 'muted speaker can still chat (mute ≠ ban)');

  -- Ban a user (real ban) → banned.
  INSERT INTO public.live_room_bans (room_id, user_id, reason)
  VALUES (v_room, '33333333-3333-3333-3333-333333333333', 'spam');
  PERFORM public.h_act_as('33333333-3333-3333-3333-333333333333');
  v_res := public.send_live_message(v_room, 'spam');
  PERFORM public.h_expect(v_res->>'reason', 'banned', 'banned user rejected with banned');

  -- Mute ≠ ban distinction: mute Bob instead → muted.
  DELETE FROM public.live_room_bans
  WHERE room_id = v_room AND user_id = '33333333-3333-3333-3333-333333333333';
  INSERT INTO public.live_room_bans (room_id, user_id, reason)
  VALUES (v_room, '33333333-3333-3333-3333-333333333333', 'muted');
  v_res := public.send_live_message(v_room, 'still here');
  PERFORM public.h_expect(v_res->>'reason', 'muted', 'muted user rejected with muted (not banned)');
  DELETE FROM public.live_room_bans
  WHERE room_id = v_room AND user_id = '33333333-3333-3333-3333-333333333333';

  -- ChatMode = muted: listener silenced, staff still posts.
  UPDATE public.live_audio_rooms SET "ChatMode" = 'muted' WHERE "Id" = v_room;
  PERFORM public.h_act_as('33333333-3333-3333-3333-333333333333');
  v_res := public.send_live_message(v_room, 'listener cannot chat');
  PERFORM public.h_expect(v_res->>'reason', 'chat_muted', 'ChatMode=muted silences listener');

  PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
  v_res := public.send_live_message(v_room, 'host can chat');
  PERFORM public.h_expect(v_res->>'ok', 'true', 'host can chat while chat muted');
  UPDATE public.live_audio_rooms SET "ChatMode" = 'normal' WHERE "Id" = v_room;

  -- Non-member cannot chat (regression: membership gate was missing).
  PERFORM public.h_act_as('44444444-4444-4444-4444-444444444444');
  -- (user 4 does not exist → insert quickly under host session)
  PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
  INSERT INTO auth.users (id, email, raw_user_meta_data)
  VALUES ('44444444-4444-4444-4444-444444444444', 'carol@test.local', '{"full_name":"Carol"}');
  PERFORM public.h_act_as('44444444-4444-4444-4444-444444444444');
  v_res := public.send_live_message(v_room, 'not a member');
  PERFORM public.h_expect(v_res->>'reason', 'not_member', 'non-member rejected');

  -- Stage requests toggle off → request rejected.
  PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
  UPDATE public.live_audio_rooms SET "StageRequestsEnabled" = false WHERE "Id" = v_room;
  PERFORM public.h_act_as('44444444-4444-4444-4444-444444444444');
  v_res := public.join_live_room(v_room);
  v_res := public.request_to_speak(v_room);
  PERFORM public.h_expect(v_res->>'reason', 'stage_requests_disabled', 'stage toggle blocks requests');
  UPDATE public.live_audio_rooms SET "StageRequestsEnabled" = true WHERE "Id" = v_room;

  -- ── Bob withdraws → cancelled + seat released ──
  PERFORM public.h_act_as('33333333-3333-3333-3333-333333333333');
  v_res := public.cancel_speaker_request(v_room);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'Bob withdraws request');
  PERFORM public.h_expect(
    (SELECT status FROM public.live_speaker_requests
     WHERE id = v_req_b),
    'cancelled', 'Bob request marked cancelled');
  PERFORM public.h_expect(
    (SELECT count(*)::text FROM public.live_callin_slots
     WHERE room_id = v_room AND member_user_id = '33333333-3333-3333-3333-333333333333'),
    '0', 'withdraw releases seat');

  -- Host invites Bob directly → speaker with occupied seat (Podbean parity).
  PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
  v_res := public.invite_speaker(v_room, '33333333-3333-3333-3333-333333333333');
  PERFORM public.h_expect(v_res->>'ok', 'true', 'host invites Bob to stage');
  PERFORM public.h_expect(
    (SELECT status FROM public.live_callin_slots
     WHERE room_id = v_room AND member_user_id = '33333333-3333-3333-3333-333333333333'),
    'occupied', 'invited speaker seat occupied');

  -- Host disconnects Bob → listener + free seat (Podbean Disconnect control).
  v_res := public.disconnect_speaker(v_room, '33333333-3333-3333-3333-333333333333');
  PERFORM public.h_expect(v_res->>'ok', 'true', 'host disconnects Bob');
  PERFORM public.h_expect(
    (SELECT "Role" FROM public.live_room_members
     WHERE "RoomId" = v_room AND "UserId" = '33333333-3333-3333-3333-333333333333'
       AND "LeftAt" IS NULL LIMIT 1),
    'listener', 'disconnected speaker back to listener');
  PERFORM public.h_expect(
    (SELECT count(*)::text FROM public.live_callin_slots
     WHERE room_id = v_room AND member_user_id = '33333333-3333-3333-3333-333333333333'),
    '0', 'disconnect frees seat');

  -- Alice leaves stage voluntarily → seat free.
  PERFORM public.h_act_as('22222222-2222-2222-2222-222222222222');
  v_res := public.leave_stage(v_room);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'Alice leaves stage');
  PERFORM public.h_expect(
    (SELECT count(*)::text FROM public.live_callin_slots
     WHERE room_id = v_room AND member_user_id = '22222222-2222-2222-2222-222222222222'),
    '0', 'leave_stage frees seat');

  -- ── Slot exhaustion: fill all 8 seats, 9th claimant rejected ──
  DECLARE
    v_uid uuid;
    k int;
  BEGIN
    FOR k IN 1..7 LOOP
      v_uid := ('aaaaaaaa-0000-0000-0000-' || lpad(k::text, 12, '0'))::uuid;
      PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
      INSERT INTO auth.users (id, email, raw_user_meta_data)
      VALUES (v_uid, 'filler' || k || '@test.local',
              jsonb_build_object('full_name', 'F' || k))
      ON CONFLICT (id) DO NOTHING;
      PERFORM public.join_live_room(v_room) WHERE false; -- noop guard
      PERFORM public.h_act_as(v_uid);
      PERFORM public.join_live_room(v_room);
      PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
      v_res := public.invite_speaker(v_room, v_uid);
      IF v_res->>'ok' <> 'true' THEN
        RAISE EXCEPTION 'filler % invite failed: %', k, v_res->>'reason';
      END IF;
    END LOOP;
  END;

  -- Host (a speaker by role) + Alice + 7 fillers... count active speakers:
  SELECT public.p_count_speakers(v_room) INTO v_slots;
  PERFORM public.h_expect(v_slots::text, '8', 'room full: 8 on stage');

  -- One more request must fail with speaker_limit.
  PERFORM public.h_act_as('44444444-4444-4444-4444-444444444444');
  v_res := public.request_to_speak(v_room);
  PERFORM public.h_expect(v_res->>'reason', 'speaker_limit', '9th seat claimant rejected');

  -- Ending the room frees all seats.
  PERFORM public.h_act_as('11111111-1111-1111-1111-111111111111');
  v_res := public.end_live_room(v_room);
  PERFORM public.h_expect(v_res->>'ok', 'true', 'host ends room');
  SELECT count(*) INTO v_slots FROM public.live_callin_slots
  WHERE room_id = v_room AND status <> 'free';
  PERFORM public.h_expect(v_slots::text, '0', 'end_live_room frees all seats');

  RAISE NOTICE '═══ ALL STATE-MACHINE ASSERTIONS PASSED ═══';
END $$;

-- ═══ 4. Impersonation GUC reset (paranoia) ═══
SELECT set_config('request.jwt.claim.sub', '', true);

