-- ============================================================================
-- EcoCast · Seed demo live rooms
-- ----------------------------------------------------------------------------
-- Creates the six rooms from the app's mock live catalog (hosts are the demo
-- creators already seeded), plus host membership, analytics rows, seed chat
-- messages, reactions and a few follows. Keyed by fixed UUIDs so re-runs are
-- safe. Room PublicIds are assigned by the identity sequence (1..6) matching
-- the UI's int room ids.
-- ============================================================================

-- ── Live rooms (mock catalog) ────────────────────────────────────────────
INSERT INTO public.live_audio_rooms
  ("Id", "HostCreatorId", "Title", "Description", "Category", "Language",
   "CoverImageUrl", "Status", "IsRecording", "SaveAsPodcast", "ListenerCount",
   "ReactionCount", "GiftCount", "SpeakerCount", "StartedAt", "CreatedAt", "UpdatedAt")
VALUES
  ('50000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000003',
   'Tech Founders Live',
   'How I went from $0 to $10M ARR in 18 months — sharing every step live tonight!',
   'Business', 'English', NULL, 'live', false, false, 1247, 96, 0, 3,
   now() - interval '42 min', now() - interval '42 min', now()),
  ('50000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000001',
   'AI in 2026: Live Q&A',
   'Ask me anything about the models shipping this year.',
   'Technology', 'English', NULL, 'live', false, false, 892, 64, 0, 2,
   now() - interval '58 min', now() - interval '58 min', now()),
  ('50000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000002',
   'Mindful Mornings Live',
   'Tonight: breathwork + journaling for deep focus.',
   'Health', 'English', NULL, 'live', false, false, 1051, 41, 0, 2,
   now() - interval '31 min', now() - interval '31 min', now()),
  ('50000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000005',
   'Comedy After Dark',
   'Open mic night — drop a joke in the chat!',
   'Comedy', 'English', NULL, 'live', false, false, 2384, 188, 0, 2,
   now() - interval '76 min', now() - interval '76 min', now()),
  ('50000000-0000-0000-0000-000000000005', '20000000-0000-0000-0000-000000000004',
   'Deep Space Live',
   'Live telescope tour of the Orion Nebula.',
   'Science', 'English', NULL, 'live', false, false, 764, 33, 0, 2,
   now() - interval '24 min', now() - interval '24 min', now()),
  ('50000000-0000-0000-0000-000000000006', '20000000-0000-0000-0000-000000000003',
   'Finance Hour',
   'Markets this week — and where the smart money goes.',
   'Finance', 'English', NULL, 'live', false, false, 1320, 77, 0, 2,
   now() - interval '53 min', now() - interval '53 min', now())
ON CONFLICT ("Id") DO NOTHING;

-- ── Host + guest membership ──────────────────────────────────────────────
-- Host first, then up to two guest speakers (deterministic per room).
INSERT INTO public.live_room_members ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
SELECT gen_random_uuid(), r."Id", g.user_id, g.role, now(), false, now(), now()
FROM public.live_audio_rooms r
CROSS JOIN LATERAL (
  SELECT * FROM (
    SELECT r."HostCreatorId" AS user_id, 'host' AS role
    UNION ALL
    SELECT u.id, 'speaker'
    FROM public.users u
    WHERE u.id::text LIKE '20000000%'
      AND u.id <> r."HostCreatorId"
    ORDER BY 1
    LIMIT 2
  ) s
) g
ON CONFLICT DO NOTHING;

-- ── Analytics rows ───────────────────────────────────────────────────────
INSERT INTO public.live_room_analytics
  ("RoomId", "PeakListeners", "CurrentListeners", "TotalReactions",
   "TotalMessages", "TotalShares", "NewFollowers", "AverageWatchTime",
   "RoomDuration", "EngagementScore", "UpdatedAt")
SELECT "Id", "ListenerCount" + 86, "ListenerCount", "ReactionCount",
       180, 12, 9, 780, extract(epoch from (now() - "StartedAt")), 0.72, now()
FROM public.live_audio_rooms
ON CONFLICT ("RoomId") DO NOTHING;

-- ── Seed chat messages (host + guests) ───────────────────────────────────
INSERT INTO public.live_room_messages ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
SELECT gen_random_uuid(), r."Id", m.user_id::uuid, m.message, 'chat', now() - (m.min_ago || ' minutes')::interval, now()
FROM public.live_audio_rooms r
CROSS JOIN (VALUES
  (1, '20000000-0000-0000-0000-000000000001', 'Welcome everyone! 🔥', 2),
  (2, '20000000-0000-0000-0000-000000000002', 'Great insights, thank you!', 5),
  (3, '20000000-0000-0000-0000-000000000003', 'This is incredible!', 8),
  (4, '20000000-0000-0000-0000-000000000004', 'Can you share the slides?', 11),
  (5, '20000000-0000-0000-0000-000000000005', 'Love this content!', 14)
) AS m(num, user_id, message, min_ago)
WHERE m.num <= 5
ON CONFLICT DO NOTHING;

-- ── Seed reactions ───────────────────────────────────────────────────────
INSERT INTO public.live_room_reactions ("Id", "RoomId", "UserId", "ReactionType", "CreatedAt")
SELECT gen_random_uuid(), r."Id", u.id, 'heart', now() - interval '2 minutes'
FROM public.live_audio_rooms r
CROSS JOIN public.users u
WHERE u.id::text LIKE '20000000%'
  AND r."PublicId" <= 3
ON CONFLICT DO NOTHING;

-- ── Creator follows (followers-only gate) ────────────────────────────────
INSERT INTO public.user_follows (follower_id, following_id, created_at)
SELECT u.id, c.id, now()
FROM public.users u
CROSS JOIN public.users c
WHERE u.id::text LIKE '20000000%'
  AND c.id::text LIKE '20000000%'
  AND u.id <> c.id
ON CONFLICT DO NOTHING;

-- ── Pin the first message of each room ───────────────────────────────────
UPDATE public.live_room_messages m
SET "IsPinned" = true
WHERE m."Id" IN (
  SELECT DISTINCT ON (r."Id") m2."Id"
  FROM public.live_room_messages m2
  JOIN public.live_audio_rooms r ON r."Id" = m2."RoomId"
  WHERE r."PublicId" <= 6
  ORDER BY r."Id", m2."CreatedAt"
);
