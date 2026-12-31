-- Verify published standalone episodes contribute to public creator stats.
-- This test runs in a transaction and leaves no fixture data behind.
BEGIN;

SELECT plan(3);

DO $$
BEGIN
  INSERT INTO auth.users (
    id, instance_id, email, encrypted_password, email_confirmed_at,
    raw_user_meta_data, aud, role, created_at, updated_at
  )
  VALUES (
    'dddd0000-0000-0000-0000-000000000001',
    '00000000-0000-0000-0000-000000000000',
    'profile-stats-standalone@test.local',
    'x', now(), '{"full_name":"Profile Stats Test Creator"}',
    'authenticated', 'authenticated', now(), now()
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
  VALUES (
    'dddd0000-0000-0000-0000-000000000001',
    'profile-stats-standalone@test.local',
    'profile_stats_test_creator',
    'Profile Stats Test Creator',
    'creator', now(), now()
  )
  ON CONFLICT (id) DO UPDATE SET
    email = EXCLUDED.email,
    username = EXCLUDED.username,
    full_name = EXCLUDED.full_name,
    role = EXCLUDED.role,
    updated_at = now();

  INSERT INTO public.episodes (
    "Id", "PodcastId", "Title", "Status", "PlayCount",
    "IsPublished", "CreatedAt", "PublicId", "CreatorId"
  )
  SELECT
    'dddd0000-0000-0000-0000-000000000002',
    NULL,
    'Standalone profile stats test episode',
    'published',
    17,
    true,
    now(),
    COALESCE(MAX("PublicId"), 0) + 1,
    'dddd0000-0000-0000-0000-000000000001'
  FROM public.episodes
  ON CONFLICT ("Id") DO NOTHING;

  INSERT INTO public.likes (id, user_id, content_type, content_id, created_at)
  SELECT
    COALESCE(MAX(id), 0) + 1,
    'dddd0000-0000-0000-0000-000000000001',
    'episode',
    'dddd0000-0000-0000-0000-000000000002',
    now()
  FROM public.likes
  ON CONFLICT DO NOTHING;
END;
$$;

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT ok(
  (public.get_profile_stats('dddd0000-0000-0000-0000-000000000001')->>'episodes_published')::integer = 1,
  'public profile stats include a published standalone episode'
);
SELECT ok(
  (public.get_profile_stats('dddd0000-0000-0000-0000-000000000001')->>'plays')::bigint = 17,
  'public profile stats include plays from a standalone episode'
);
SELECT ok(
  (public.get_profile_stats('dddd0000-0000-0000-0000-000000000001')->>'likes')::integer = 1,
  'public profile stats include likes on a standalone episode'
);

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
