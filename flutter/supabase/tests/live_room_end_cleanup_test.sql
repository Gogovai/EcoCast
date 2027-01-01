BEGIN;

INSERT INTO auth.users
  (id, instance_id, email, encrypted_password, email_confirmed_at,
   raw_user_meta_data, aud, role, created_at, updated_at)
VALUES
  ('f1000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
   'end-room-host@test.local', 'x', now(), '{"full_name":"End Room Host"}',
   'authenticated', 'authenticated', now(), now()),
  ('f1000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000',
   'end-room-listener@test.local', 'x', now(), '{"full_name":"End Room Listener"}',
   'authenticated', 'authenticated', now(), now()),
  ('f1000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000',
   'end-room-speaker@test.local', 'x', now(), '{"full_name":"End Room Speaker"}',
   'authenticated', 'authenticated', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
VALUES
  ('f1000000-0000-0000-0000-000000000001', 'end-room-host@test.local', 'end_room_host', 'End Room Host', 'creator', now(), now()),
  ('f1000000-0000-0000-0000-000000000002', 'end-room-listener@test.local', 'end_room_listener', 'End Room Listener', 'listener', now(), now()),
  ('f1000000-0000-0000-0000-000000000003', 'end-room-speaker@test.local', 'end_room_speaker', 'End Room Speaker', 'listener', now(), now())
ON CONFLICT (id) DO UPDATE SET
  email = EXCLUDED.email, username = EXCLUDED.username,
  full_name = EXCLUDED.full_name, role = EXCLUDED.role, updated_at = now();

INSERT INTO public.live_audio_rooms
  ("Id", "HostCreatorId", "Title", "Category", "Language", "Status",
   "IsRecording", "SaveAsPodcast", "ListenerCount", "ReactionCount", "GiftCount",
   "SpeakerCount", "CreatedAt", "StartedAt", "IsLocked", "HostMicMuted",
   "SlowModeEnabled", "SlowModeSeconds", "FollowersOnly", "ChatMode",
   "LastHeartbeatAt", "GiftsEnabled", "StageRequestsEnabled", "MaxSpeakers")
VALUES
  ('f2000000-0000-0000-0000-000000000001',
   'f1000000-0000-0000-0000-000000000001',
   'End room cleanup regression', 'talk', 'en', 'live',
   false, false, 1, 0, 0, 1, now(), now(), false, false,
   false, 0, false, 'normal', now(), true, true, 8);

INSERT INTO public.live_room_members
  ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
VALUES
  (gen_random_uuid(), 'f2000000-0000-0000-0000-000000000001',
   'f1000000-0000-0000-0000-000000000001', 'host', now(), false, now(), now()),
  (gen_random_uuid(), 'f2000000-0000-0000-0000-000000000001',
   'f1000000-0000-0000-0000-000000000002', 'listener', now(), false, now(), now()),
  (gen_random_uuid(), 'f2000000-0000-0000-0000-000000000001',
   'f1000000-0000-0000-0000-000000000003', 'speaker', now(), false, now(), now());

INSERT INTO public.live_room_presence ("RoomId", "UserId", "Status", "Role", "JoinedAt", "LastSeen")
VALUES
  ('f2000000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000002', 'online', 'listener', now(), now()),
  ('f2000000-0000-0000-0000-000000000001', 'f1000000-0000-0000-0000-000000000003', 'online', 'speaker', now(), now());

INSERT INTO public.live_callin_slots (room_id, slot_index, member_user_id, status, updated_at)
VALUES ('f2000000-0000-0000-0000-000000000001', 0, 'f1000000-0000-0000-0000-000000000003', 'occupied', now());

INSERT INTO public.live_speaker_requests (room_id, user_id, status, created_at)
VALUES ('f2000000-0000-0000-0000-000000000001',
        'f1000000-0000-0000-0000-000000000002', 'pending', now());

INSERT INTO public.live_room_analytics ("RoomId", "CurrentListeners", "PeakListeners", "TotalReactions",
                                        "TotalMessages", "TotalShares", "NewFollowers",
                                        "AverageWatchTime", "RoomDuration", "EngagementScore", "UpdatedAt")
VALUES ('f2000000-0000-0000-0000-000000000001', 1, 1, 0, 0, 0, 0, 0, 0, 0, now());

SELECT plan(10);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'f1000000-0000-0000-0000-000000000001', true);
SELECT ok(
  (public.end_live_room('f2000000-0000-0000-0000-000000000001')->>'ok')::boolean,
  'host can end the room'
);
RESET ROLE;

SELECT is(
  (SELECT "Status" FROM public.live_audio_rooms WHERE "Id"='f2000000-0000-0000-0000-000000000001'),
  'ended',
  'room status is ended'
);
SELECT ok(
  (SELECT "LeftAt" IS NOT NULL FROM public.live_room_members
   WHERE "RoomId"='f2000000-0000-0000-0000-000000000001'
     AND "UserId"='f1000000-0000-0000-0000-000000000002'),
  'listener membership is closed'
);
SELECT ok(
  (SELECT "LeftAt" IS NOT NULL FROM public.live_room_members
   WHERE "RoomId"='f2000000-0000-0000-0000-000000000001'
     AND "UserId"='f1000000-0000-0000-0000-000000000003'),
  'speaker membership is closed'
);
SELECT ok(
  (SELECT "LeftAt" IS NULL FROM public.live_room_members
   WHERE "RoomId"='f2000000-0000-0000-0000-000000000001'
     AND "UserId"='f1000000-0000-0000-0000-000000000001'),
  'host membership is preserved'
);
SELECT is(
  (SELECT count(*)::integer FROM public.live_room_presence
   WHERE "RoomId"='f2000000-0000-0000-0000-000000000001'),
  0,
  'room presence is cleared'
);
SELECT is(
  (SELECT count(*)::integer FROM public.live_callin_slots
   WHERE room_id='f2000000-0000-0000-0000-000000000001'
     AND status <> 'free'),
  0,
  'all stage slots are released'
);
SELECT is(
  (SELECT status FROM public.live_speaker_requests
   WHERE room_id='f2000000-0000-0000-0000-000000000001'
     AND user_id='f1000000-0000-0000-0000-000000000002'),
  'cancelled',
  'pending speaker requests are cancelled'
);
SELECT is(
  (SELECT "ListenerCount" + "SpeakerCount" FROM public.live_audio_rooms
   WHERE "Id"='f2000000-0000-0000-0000-000000000001'),
  0,
  'room counters reset to zero'
);
SELECT is(
  (SELECT "CurrentListeners" FROM public.live_room_analytics
   WHERE "RoomId"='f2000000-0000-0000-0000-000000000001'),
  0,
  'analytics current listeners reset to zero'
);

SELECT * FROM finish();
ROLLBACK;
