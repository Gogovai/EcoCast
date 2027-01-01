BEGIN;

INSERT INTO auth.users
  (id, instance_id, email, encrypted_password, email_confirmed_at,
   raw_user_meta_data, aud, role, created_at, updated_at)
VALUES
  ('f3000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
   'rls-host@test.local', 'x', now(), '{"full_name":"RLS Host"}',
   'authenticated', 'authenticated', now(), now()),
  ('f3000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000',
   'rls-listener@test.local', 'x', now(), '{"full_name":"RLS Listener"}',
   'authenticated', 'authenticated', now(), now()),
  ('f3000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000',
   'rls-outsider@test.local', 'x', now(), '{"full_name":"RLS Outsider"}',
   'authenticated', 'authenticated', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
VALUES
  ('f3000000-0000-0000-0000-000000000001', 'rls-host@test.local', 'rls_host', 'RLS Host', 'creator', now(), now()),
  ('f3000000-0000-0000-0000-000000000002', 'rls-listener@test.local', 'rls_listener', 'RLS Listener', 'listener', now(), now()),
  ('f3000000-0000-0000-0000-000000000003', 'rls-outsider@test.local', 'rls_outsider', 'RLS Outsider', 'listener', now(), now())
ON CONFLICT (id) DO UPDATE SET
  email = EXCLUDED.email, username = EXCLUDED.username,
  full_name = EXCLUDED.full_name, role = EXCLUDED.role, updated_at = now();

INSERT INTO public.live_audio_rooms
  ("Id", "HostCreatorId", "Title", "Category", "Language", "Status",
   "IsRecording", "SaveAsPodcast", "ListenerCount", "ReactionCount", "GiftCount",
   "SpeakerCount", "CreatedAt", "StartedAt", "EndedAt", "IsLocked",
   "HostMicMuted", "SlowModeEnabled", "SlowModeSeconds", "FollowersOnly",
   "ChatMode", "LastHeartbeatAt", "GiftsEnabled", "StageRequestsEnabled", "MaxSpeakers")
VALUES
  ('f4000000-0000-0000-0000-000000000001',
   'f3000000-0000-0000-0000-000000000001',
   'RLS live room', 'talk', 'en', 'live',
   false, false, 1, 0, 0, 0, now(), now(), null, false,
   false, false, 0, false, 'normal', now(), true, true, 8),
  ('f4000000-0000-0000-0000-000000000002',
   'f3000000-0000-0000-0000-000000000001',
   'RLS ended room', 'talk', 'en', 'ended',
   false, false, 0, 0, 0, 0, now(), now() - interval '1 hour', now(), false,
   false, false, 0, false, 'normal', now() - interval '1 hour', true, true, 8);

INSERT INTO public.live_room_members
  ("Id", "RoomId", "UserId", "Role", "JoinedAt", "LeftAt", "IsMuted", "CreatedAt", "UpdatedAt")
VALUES
  (gen_random_uuid(), 'f4000000-0000-0000-0000-000000000001', 'f3000000-0000-0000-0000-000000000001', 'host', now(), null, false, now(), now()),
  (gen_random_uuid(), 'f4000000-0000-0000-0000-000000000001', 'f3000000-0000-0000-0000-000000000002', 'listener', now(), null, false, now(), now()),
  (gen_random_uuid(), 'f4000000-0000-0000-0000-000000000002', 'f3000000-0000-0000-0000-000000000001', 'host', now()-interval '1 hour', null, false, now(), now()),
  (gen_random_uuid(), 'f4000000-0000-0000-0000-000000000002', 'f3000000-0000-0000-0000-000000000002', 'listener', now()-interval '1 hour', now(), false, now(), now());

INSERT INTO public.live_room_presence ("RoomId", "UserId", "Status", "Role", "JoinedAt", "LastSeen")
VALUES
  ('f4000000-0000-0000-0000-000000000001', 'f3000000-0000-0000-0000-000000000001', 'online', 'host', now(), now()),
  ('f4000000-0000-0000-0000-000000000001', 'f3000000-0000-0000-0000-000000000002', 'online', 'listener', now(), now()),
  ('f4000000-0000-0000-0000-000000000002', 'f3000000-0000-0000-0000-000000000002', 'offline', 'listener', now()-interval '1 hour', now()-interval '1 hour');

INSERT INTO public.live_speaker_requests (room_id, user_id, status, created_at)
VALUES
  ('f4000000-0000-0000-0000-000000000001', 'f3000000-0000-0000-0000-000000000002', 'pending', now()),
  ('f4000000-0000-0000-0000-000000000002', 'f3000000-0000-0000-0000-000000000002', 'cancelled', now()-interval '1 hour');

INSERT INTO public.live_callin_slots (room_id, slot_index, member_user_id, status, updated_at)
VALUES
  ('f4000000-0000-0000-0000-000000000001', 0, 'f3000000-0000-0000-0000-000000000002', 'occupied', now()),
  ('f4000000-0000-0000-0000-000000000002', 0, 'f3000000-0000-0000-0000-000000000002', 'occupied', now());

SELECT plan(16);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'f3000000-0000-0000-0000-000000000003', true);
SELECT is((SELECT count(*)::integer FROM public.live_room_members WHERE "RoomId"='f4000000-0000-0000-0000-000000000001'), 2, 'authenticated viewers can see the active live-room roster');
SELECT is((SELECT count(*)::integer FROM public.live_room_members WHERE "RoomId"='f4000000-0000-0000-0000-000000000002'), 0, 'unrelated viewers cannot see ended-room membership history');
SELECT is((SELECT count(*)::integer FROM public.live_room_presence WHERE "RoomId"='f4000000-0000-0000-0000-000000000001'), 2, 'authenticated viewers can see live-room presence');
SELECT is((SELECT count(*)::integer FROM public.live_room_presence WHERE "RoomId"='f4000000-0000-0000-0000-000000000002'), 0, 'ended-room presence is private');
SELECT is((SELECT count(*)::integer FROM public.live_speaker_requests WHERE room_id='f4000000-0000-0000-0000-000000000001'), 1, 'live-room speaker requests remain visible');
SELECT is((SELECT count(*)::integer FROM public.live_speaker_requests WHERE room_id='f4000000-0000-0000-0000-000000000002'), 0, 'unrelated viewers cannot see ended-room speaker requests');
SELECT is((SELECT count(*)::integer FROM public.live_callin_slots WHERE room_id='f4000000-0000-0000-0000-000000000001'), 1, 'live call-in slots remain publicly readable');
SELECT is((SELECT count(*)::integer FROM public.live_callin_slots WHERE room_id='f4000000-0000-0000-0000-000000000002'), 0, 'ended-room call-in slots are not public');

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'f3000000-0000-0000-0000-000000000001', true);
SELECT is((SELECT count(*)::integer FROM public.live_room_members WHERE "RoomId"='f4000000-0000-0000-0000-000000000002'), 2, 'host retains access to own ended-room membership history');
SELECT is((SELECT count(*)::integer FROM public.live_speaker_requests WHERE room_id='f4000000-0000-0000-0000-000000000002'), 1, 'host retains access to own ended-room speaker requests');

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'f3000000-0000-0000-0000-000000000002', true);
SELECT is((SELECT count(*)::integer FROM public.live_room_members WHERE "RoomId"='f4000000-0000-0000-0000-000000000002'), 1, 'users retain access to their own historical membership');
SELECT is((SELECT count(*)::integer FROM public.live_speaker_requests WHERE room_id='f4000000-0000-0000-0000-000000000002'), 1, 'requesters retain access to their own historical request');

RESET ROLE;
SET LOCAL ROLE anon;
SELECT is((SELECT count(*)::integer FROM public.live_callin_slots WHERE room_id='f4000000-0000-0000-0000-000000000001'), 1, 'anonymous viewers can see live-room call-in slots');
SELECT is((SELECT count(*)::integer FROM public.live_callin_slots WHERE room_id='f4000000-0000-0000-0000-000000000002'), 0, 'anonymous viewers cannot see ended-room call-in slots');
RESET ROLE;
SELECT ok(NOT has_table_privilege('anon', 'public.live_room_bans', 'SELECT') AND NOT has_table_privilege('anon', 'public.live_room_analytics', 'SELECT'), 'anonymous role has no direct access to room bans or analytics');
SELECT ok(NOT has_table_privilege('authenticated', 'public.live_room_analytics', 'INSERT') AND NOT has_table_privilege('authenticated', 'public.live_room_analytics', 'UPDATE') AND NOT has_table_privilege('authenticated', 'public.live_room_analytics', 'DELETE'), 'clients cannot write room analytics directly');

SELECT * FROM finish();
ROLLBACK;
