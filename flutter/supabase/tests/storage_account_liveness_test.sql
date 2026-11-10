-- Local/test database only. A deleted account's still-valid JWT must stop
-- authorizing Storage access, while existing account permissions keep working.
BEGIN;
SELECT plan(28);
-- Mirror the Storage API's direct-delete guard for rolled-back SQL fixtures.
SET LOCAL storage.allow_delete_query = 'true';

INSERT INTO auth.users
  (id, instance_id, aud, role, email, encrypted_password, raw_user_meta_data, created_at, updated_at)
SELECT user_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       email, '!', '{}', now(), now()
FROM (VALUES
  ('aabd0000-0000-4000-8000-000000000001'::uuid, 'storage-owner@example.invalid'),
  ('aabd0000-0000-4000-8000-000000000002'::uuid, 'storage-other@example.invalid'),
  ('aabd0000-0000-4000-8000-000000000003'::uuid, 'storage-reviewer@example.invalid'),
  ('aabd0000-0000-4000-8000-000000000004'::uuid, 'storage-subscriber@example.invalid')
) AS fixtures(user_id, email);
INSERT INTO public.admin_permissions (user_id, tier)
VALUES ('aabd0000-0000-4000-8000-000000000003', 'moderator');
INSERT INTO public.subscriptions (user_id, plan, status, current_period_end)
VALUES ('aabd0000-0000-4000-8000-000000000004', 'premium_verified', 'active', now() + interval '1 day');

INSERT INTO public.podcasts
  ("Id", "CreatorId", "Title", "Category", "Language", "IsPublic", "Status")
VALUES ('babd0000-0000-4000-8000-000000000001', 'aabd0000-0000-4000-8000-000000000001',
        'Storage liveness fixture', 'science', 'en', true, 'published');
INSERT INTO public.episodes
  ("Id", "PodcastId", "CreatorId", "Title", "IsPremium", "IsPublished", "Status", "AudioUrl")
VALUES ('cabd0000-0000-4000-8000-000000000001', 'babd0000-0000-4000-8000-000000000001',
        'aabd0000-0000-4000-8000-000000000001', 'Storage liveness episode', true, true, 'published',
        'premium-audio/aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture');
INSERT INTO storage.objects (bucket_id, name)
SELECT bucket_id, 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'
FROM (VALUES ('verification'), ('premium-audio'), ('recording-drafts'), ('audio')) AS fixtures(bucket_id);

SELECT set_config('request.jwt.claims',
  '{"sub":"aabd0000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id IN ('verification','premium-audio','recording-drafts')
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          3::bigint, 'existing account can read its private uploads');
SELECT lives_ok($q$INSERT INTO storage.objects (bucket_id, name)
  SELECT bucket_id, 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-temporary'
  FROM (VALUES ('verification'), ('premium-audio'), ('recording-drafts'), ('audio')) AS fixtures(bucket_id)$q$,
  'existing account can upload to its own private and public folders');
WITH changed AS (
  UPDATE storage.objects SET metadata = '{"audit":"owner"}'
  WHERE bucket_id IN ('verification','premium-audio','audio')
    AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture' RETURNING id
)
SELECT is((SELECT count(*) FROM changed), 3::bigint, 'existing account can update its permitted own objects');
WITH removed AS (
  DELETE FROM storage.objects
  WHERE name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-temporary' RETURNING id
)
SELECT is((SELECT count(*) FROM removed), 4::bigint, 'existing account can delete its own objects');
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aabd0000-0000-4000-8000-000000000002","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id IN ('verification','premium-audio','recording-drafts')
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          0::bigint, 'another existing account cannot read private owner files');
SELECT throws_ok($q$INSERT INTO storage.objects (bucket_id, name)
  VALUES ('verification', 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-forged')$q$,
  '42501', 'new row violates row-level security policy for table "objects"',
  'another account cannot upload into the owner folder');
WITH changed AS (
  UPDATE storage.objects SET metadata = '{"audit":"tampered"}'
  WHERE name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture' RETURNING id
)
SELECT is((SELECT count(*) FROM changed), 0::bigint, 'another account cannot update owner files');
WITH removed AS (
  DELETE FROM storage.objects
  WHERE name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture' RETURNING id
)
SELECT is((SELECT count(*) FROM removed), 0::bigint, 'another account cannot delete owner files');
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aabd0000-0000-4000-8000-000000000004","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id = 'premium-audio'
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          1::bigint, 'valid subscriber can still read published premium media');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id IN ('verification','recording-drafts')
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          0::bigint, 'premium subscription grants no access to owner documents or drafts');
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aabd0000-0000-4000-8000-000000000003","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id = 'verification'
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          1::bigint, 'authorized reviewer can still read verification documents');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id = 'recording-drafts'
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          0::bigint, 'reviewer status grants no access to owner recording drafts');
RESET ROLE;

-- Keep the JWT claims unchanged after the actual account-deletion RPC.
SELECT set_config('request.jwt.claims',
  '{"sub":"aabd0000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($q$SELECT public.delete_account()$q$, 'account owner can delete their account');
RESET ROLE;
SELECT is((SELECT count(*) FROM auth.users WHERE id = 'aabd0000-0000-4000-8000-000000000001'),
          0::bigint, 'account deletion removed the Auth identity');
SELECT is((SELECT count(*) FROM storage.objects
           WHERE name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          4::bigint, 'orphaned Storage rows remain to exercise stale-token authorization');
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id IN ('verification','premium-audio','recording-drafts')
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          0::bigint, 'deleted identity cannot read former private uploads with its old JWT');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id = 'audio'
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          0::bigint, 'deleted identity cannot use authenticated Storage metadata access');
SELECT throws_ok($q$INSERT INTO storage.objects (bucket_id, name)
  VALUES ('verification', 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-deleted')$q$,
  '42501', 'new row violates row-level security policy "storage_requires_current_auth_user" for table "objects"', 'deleted identity cannot upload verification documents');
SELECT throws_ok($q$INSERT INTO storage.objects (bucket_id, name)
  VALUES ('premium-audio', 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-deleted')$q$,
  '42501', 'new row violates row-level security policy "storage_requires_current_auth_user" for table "objects"', 'deleted identity cannot upload premium media');
SELECT throws_ok($q$INSERT INTO storage.objects (bucket_id, name)
  VALUES ('recording-drafts', 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-deleted')$q$,
  '42501', 'new row violates row-level security policy "storage_requires_current_auth_user" for table "objects"', 'deleted identity cannot upload recording drafts');
SELECT throws_ok($q$INSERT INTO storage.objects (bucket_id, name)
  VALUES ('audio', 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-deleted')$q$,
  '42501', 'new row violates row-level security policy "storage_requires_current_auth_user" for table "objects"', 'deleted identity cannot upload public audio');
WITH changed AS (
  UPDATE storage.objects SET metadata = '{"audit":"deleted"}'
  WHERE name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture' RETURNING id
)
SELECT is((SELECT count(*) FROM changed), 0::bigint, 'deleted identity cannot update its former files');
WITH removed AS (
  DELETE FROM storage.objects
  WHERE name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture' RETURNING id
)
SELECT is((SELECT count(*) FROM removed), 0::bigint, 'deleted identity cannot delete its former files');
RESET ROLE;

SELECT set_config('request.jwt.claims', '{"role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM storage.objects
           WHERE name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          0::bigint, 'authenticated claims without an identity do not authorize Storage access');
SELECT throws_ok($q$INSERT INTO storage.objects (bucket_id, name)
  VALUES ('audio', 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-missing-identity')$q$,
  '42501', 'new row violates row-level security policy for table "objects"', 'missing identity cannot upload files');
RESET ROLE;

SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);
SET LOCAL ROLE anon;
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id = 'audio'
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          1::bigint, 'anonymous public-audio access is preserved');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id IN ('verification','premium-audio','recording-drafts')
           AND name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          0::bigint, 'anonymous callers cannot read private uploads');
RESET ROLE;

SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SET LOCAL ROLE service_role;
SELECT is((SELECT count(*) FROM storage.objects
           WHERE name = 'aabd0000-0000-4000-8000-000000000001/ecocast-storage-account-fixture'),
          4::bigint, 'trusted service access is preserved for orphan cleanup');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
