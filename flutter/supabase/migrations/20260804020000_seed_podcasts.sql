-- ============================================================================
-- EcoCast · Seed demo podcast content
-- ----------------------------------------------------------------------------
-- Creates demo creator accounts (auth.users → the handle_new_auth_user
-- trigger auto-provisions users / profiles / settings), the six podcasts from
-- the app's mock catalog, matching episodes, and a few comments. All rows are
-- keyed by fixed UUIDs so the seed is idempotent-ish (re-runs are safe).
-- ============================================================================

-- ── Demo creators (auth users; trigger creates users/profiles/settings) ────
INSERT INTO auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_user_meta_data, created_at, updated_at)
VALUES
  ('20000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'sarah@ecocast.app', 'x', now(),
   '{"full_name":"Sarah Chen","avatar_url":"https://images.unsplash.com/photo-1494790108377-be9c29b29330","role":"creator"}', now(), now()),
  ('20000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'james@ecocast.app', 'x', now(),
   '{"full_name":"James Wilson","avatar_url":"https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d","role":"creator"}', now(), now()),
  ('20000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'priya@ecocast.app', 'x', now(),
   '{"full_name":"Priya Nair","avatar_url":"https://images.unsplash.com/photo-1438761681033-6461ffad8d80","role":"creator"}', now(), now()),
  ('20000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'marcus@ecocast.app', 'x', now(),
   '{"full_name":"Marcus Reed","avatar_url":"https://images.unsplash.com/photo-1500648767791-00dcc994a43e","role":"creator"}', now(), now()),
  ('20000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'kenji@ecocast.app', 'x', now(),
   '{"full_name":"Kenji Tanaka","avatar_url":"https://images.unsplash.com/photo-1472099645785-5658abf4ff4e","role":"creator"}', now(), now())
ON CONFLICT (id) DO NOTHING;

-- The `on_auth_user_created` trigger only fires on NEW auth.users rows. If
-- these demo accounts already exist (e.g. an earlier manual setup), no
-- users / profiles / settings rows are created and the podcast FK below
-- would fail. Insert them explicitly so the seed is idempotent either way.
INSERT INTO public.users (id, email, username, full_name, avatar_url, role)
VALUES
  ('20000000-0000-0000-0000-000000000001', 'sarah@ecocast.app', 'sarah', 'Sarah Chen', 'https://images.unsplash.com/photo-1494790108377-be9c29b29330', 'creator'),
  ('20000000-0000-0000-0000-000000000002', 'james@ecocast.app', 'james', 'James Wilson', 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d', 'creator'),
  ('20000000-0000-0000-0000-000000000003', 'priya@ecocast.app', 'priya', 'Priya Nair', 'https://images.unsplash.com/photo-1438761681033-6461ffad8d80', 'creator'),
  ('20000000-0000-0000-0000-000000000004', 'marcus@ecocast.app', 'marcus', 'Marcus Reed', 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e', 'creator'),
  ('20000000-0000-0000-0000-000000000005', 'kenji@ecocast.app', 'kenji', 'Kenji Tanaka', 'https://images.unsplash.com/photo-1472099645785-5658abf4ff4e', 'creator')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (id, display_name, username, avatar_url)
VALUES
  ('20000000-0000-0000-0000-000000000001', 'Sarah Chen', 'sarah', 'https://images.unsplash.com/photo-1494790108377-be9c29b29330'),
  ('20000000-0000-0000-0000-000000000002', 'James Wilson', 'james', 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d'),
  ('20000000-0000-0000-0000-000000000003', 'Priya Nair', 'priya', 'https://images.unsplash.com/photo-1438761681033-6461ffad8d80'),
  ('20000000-0000-0000-0000-000000000004', 'Marcus Reed', 'marcus', 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e'),
  ('20000000-0000-0000-0000-000000000005', 'Kenji Tanaka', 'kenji', 'https://images.unsplash.com/photo-1472099645785-5658abf4ff4e')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.settings (user_id)
VALUES
  ('20000000-0000-0000-0000-000000000001'),
  ('20000000-0000-0000-0000-000000000002'),
  ('20000000-0000-0000-0000-000000000003'),
  ('20000000-0000-0000-0000-000000000004'),
  ('20000000-0000-0000-0000-000000000005')
ON CONFLICT (user_id) DO NOTHING;

-- Mark Sarah Chen as a verified creator (creator_profiles row + verified).
INSERT INTO public.creator_profiles (user_id, is_verified, categories)
VALUES ('20000000-0000-0000-0000-000000000001', true, '{Technology,Science}')
ON CONFLICT (user_id) DO NOTHING;
INSERT INTO public.creator_profiles (user_id, is_verified, categories)
VALUES ('20000000-0000-0000-0000-000000000002', true, '{Health}')
ON CONFLICT (user_id) DO NOTHING;
INSERT INTO public.creator_profiles (user_id, is_verified, categories)
VALUES ('20000000-0000-0000-0000-000000000005', true, '{Comedy}')
ON CONFLICT (user_id) DO NOTHING;

-- Promote the demo creators in `users.role` (the auth trigger defaults new
-- accounts to 'listener'; the seed runs as superuser so it can bypass the
-- column-level UPDATE revoke and set the real role used by the app's gate).
UPDATE public.users SET role = 'creator', updated_at = now()
WHERE id IN (
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000003',
  '20000000-0000-0000-0000-000000000004',
  '20000000-0000-0000-0000-000000000005'
);

-- Ensure the creator role is recorded in the legacy roles table too.
INSERT INTO public.user_roles ("UserId", "RoleId")
SELECT u.id, r."Id" FROM public.users u, public.roles r
WHERE u.id IN (
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000003',
  '20000000-0000-0000-0000-000000000004',
  '20000000-0000-0000-0000-000000000005'
) AND r."Name" = 'Creator'
ON CONFLICT DO NOTHING;

-- ── Podcasts (mock catalog, published) ─────────────────────────────────────
INSERT INTO public.podcasts
  ("Id", "CreatorId", "Title", "Description", "Category", "Language", "Country",
   "CoverImageUrl", "BannerImageUrl", "IsPublic", "IsVerified", "FollowersCount",
   "EpisodeCount", "TotalPlays", "Status", "PublishedAt", "CreatedAt", "UpdatedAt")
VALUES
  ('30000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001',
   'The Future of AI',
   'Exploring the cutting edge of artificial intelligence, machine learning, and what it means for our future.',
   'Technology', 'English', 'United States',
   'https://images.unsplash.com/photo-1724185773486-0b39642e607e',
   'https://images.unsplash.com/photo-1518770660439-4636190af475',
   true, true, 48200, 84, 2400000, 'published', now() - interval '500 days', now() - interval '500 days', now() - interval '500 days'),
  ('30000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000002',
   'Mindful Mornings',
   'Start every day with intention, clarity, and a calm mind. Meditations and conversations for modern wellness.',
   'Health', 'English', 'United States',
   'https://images.unsplash.com/photo-1736176421274-546a4eaf57d6',
   'https://images.unsplash.com/photo-1508672019048-805c876b67e2',
   true, true, 32700, 136, 1800000, 'published', now() - interval '800 days', now() - interval '800 days', now() - interval '800 days'),
  ('30000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000003',
   'Startup Stories',
   'Raw, unfiltered stories from founders who built something from nothing—and lived to tell the tale.',
   'Business', 'English', 'United Kingdom',
   'https://images.unsplash.com/photo-1687618084591-8523977ae737',
   'https://images.unsplash.com/photo-1556761175-b413da4baf72',
   true, false, 61400, 52, 3100000, 'published', now() - interval '300 days', now() - interval '300 days', now() - interval '300 days'),
  ('30000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000004',
   'Deep Space Lore',
   'Journeying to the edges of the known universe through storytelling, science, and imagination.',
   'Science', 'English', 'United States',
   'https://images.unsplash.com/photo-1668018193167-570b148406ba',
   'https://images.unsplash.com/photo-1446776811953-b23d57bd21aa',
   true, true, 28900, 29, 980000, 'published', now() - interval '200 days', now() - interval '200 days', now() - interval '200 days'),
  ('30000000-0000-0000-0000-000000000005', '20000000-0000-0000-0000-000000000005',
   'Stand-Up Hour',
   'The best comedians on the planet, live and unscripted. Laugh until it hurts.',
   'Comedy', 'English', 'United States',
   'https://images.unsplash.com/photo-1780723131317-d758e61afd26',
   'https://images.unsplash.com/photo-1524368535928-5b5e00ddc76b',
   true, true, 91300, 220, 4200000, 'published', now() - interval '600 days', now() - interval '600 days', now() - interval '600 days'),
  ('30000000-0000-0000-0000-000000000006', '20000000-0000-0000-0000-000000000002',
   'Finance Unlocked',
   'Breaking down complex financial concepts into actionable advice for every income level.',
   'Finance', 'English', 'Nigeria',
   'https://images.unsplash.com/photo-1554224155-6726b3ff858f',
   'https://images.unsplash.com/photo-1454165804606-c3d57bc86b40',
   true, false, 12400, 67, 1300000, 'published', now() - interval '150 days', now() - interval '150 days', now() - interval '150 days')
ON CONFLICT ("Id") DO NOTHING;

-- ── Episodes for each podcast ───────────────────────────────────────────────
INSERT INTO public.episodes
  ("Id", "PodcastId", "Title", "Description", "EpisodeNumber", "SeasonNumber",
   "Duration", "AudioUrl", "ThumbnailUrl", "PublishedAt", "Status", "PlayCount",
   "IsPublished", "CreatedAt", "UpdatedAt")
SELECT ('40000000-0000-0000-0000-0000000000' || lpad((p."PublicId" * 10 + e.s)::text, 2, '0'))::uuid,
       p."Id", e.title, e.description, e.s, 1,
       make_interval(mins => e.mins),
       'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-'
         || (((p."PublicId" * 3 + e.s) % 17) + 1) || '.mp3',
       p."CoverImageUrl",
       p."PublishedAt" + (e.s || ' days')::interval, 'Published', e.plays, true,
       now() - (e.s || ' days')::interval, now() - (e.s || ' days')::interval
FROM public.podcasts p
CROSS JOIN (
  VALUES
    (1, 'GPT-5 and What Comes Next', 'A deep dive into the next generation of AI models.', 42, 124000),
    (2, 'The Ethics of Autonomous Systems', 'Who is accountable when machines decide?', 58, 98000),
    (3, 'Human Creativity in the Age of AI', 'How artists are collaborating with models.', 46, 76000)
) AS e(s, title, description, mins, plays)
ON CONFLICT ("Id") DO NOTHING;

-- ── A few comments on the first episodes ────────────────────────────────────
INSERT INTO public.comments (episode_id, user_id, body, likes_count, created_at)
SELECT e."Id", c.id::uuid,
       CASE c.num
         WHEN 1 THEN 'This episode completely changed my perspective on AI!'
         WHEN 2 THEN 'Great discussion. Would love to hear more about the ethical implications.'
         ELSE 'I shared this with my team. So valuable!'
       END,
       CASE c.num WHEN 1 THEN 24 WHEN 2 THEN 18 ELSE 12 END,
       now() - (c.num * 2 || ' hours')::interval
FROM public.episodes e
CROSS JOIN (
  VALUES (1, '20000000-0000-0000-0000-000000000003'),
         (2, '20000000-0000-0000-0000-000000000005'),
         (3, '20000000-0000-0000-0000-000000000004')
) AS c(num, id)
WHERE e."EpisodeNumber" = 1
ON CONFLICT DO NOTHING;
