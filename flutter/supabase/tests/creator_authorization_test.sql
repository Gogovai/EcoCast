-- Creator authorization regressions. Run only on a local/test database.
-- Signup metadata and owner profile writes must not grant creator or paid
-- verification privileges; reviewed activation and trusted billing still work.
BEGIN;
SELECT plan(26);

INSERT INTO auth.users
  (id, instance_id, aud, role, email, encrypted_password, raw_user_meta_data,
   created_at, updated_at)
VALUES
  ('aabc0000-0000-4000-8000-000000000001', '00000000-0000-0000-0000-000000000000',
   'authenticated', 'authenticated', 'creator-claim@example.invalid', '!',
   '{"role":"creator","full_name":"Creator claim"}', now(), now()),
  ('aabc0000-0000-4000-8000-000000000002', '00000000-0000-0000-0000-000000000000',
   'authenticated', 'authenticated', 'admin-claim@example.invalid', '!',
   '{"role":"admin"}', now(), now()),
  ('aabc0000-0000-4000-8000-000000000003', '00000000-0000-0000-0000-000000000000',
   'authenticated', 'authenticated', 'existing-creator@example.invalid', '!',
   '{}', now(), now());

-- This models a legitimately activated legacy creator. Existing accounts are
-- preserved: changing signup provisioning must not revoke their permissions.
UPDATE public.users SET role = 'creator'
WHERE id = 'aabc0000-0000-4000-8000-000000000003';
INSERT INTO public.creator_profiles (user_id, categories)
VALUES ('aabc0000-0000-4000-8000-000000000003', ARRAY['original']);

SELECT is((SELECT role FROM public.users WHERE id = 'aabc0000-0000-4000-8000-000000000001'),
          'listener', 'creator signup metadata cannot assign creator privileges');
SELECT is((SELECT role FROM public.users WHERE id = 'aabc0000-0000-4000-8000-000000000002'),
          'listener', 'admin signup metadata cannot assign administrator privileges');
SELECT is((SELECT count(*) FROM public.user_roles ur JOIN public.roles r ON r."Id" = ur."RoleId"
           WHERE ur."UserId" = 'aabc0000-0000-4000-8000-000000000001' AND r."Name" = 'Creator'),
          0::bigint, 'forged signup role does not create a legacy Creator mapping');

SELECT set_config('request.jwt.claims',
  '{"sub":"aabc0000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is(public.is_creator(), false, 'forged signup role fails the server creator gate');
SELECT throws_ok($q$SELECT public.become_creator()$q$,
  'A creator application must be approved before activation.',
  'unreviewed signup cannot activate creator privileges');
SELECT lives_ok($q$
  INSERT INTO public.creator_profiles (user_id, categories, visibility_settings)
  VALUES ('aabc0000-0000-4000-8000-000000000001', ARRAY['science'], '{"show_links":true}')
  ON CONFLICT (user_id) DO UPDATE SET user_id = EXCLUDED.user_id,
    categories = EXCLUDED.categories, visibility_settings = EXCLUDED.visibility_settings
$q$, 'owner can save editable creator settings through the client upsert');
SELECT is((SELECT categories FROM public.creator_profiles
           WHERE user_id = 'aabc0000-0000-4000-8000-000000000001'),
          ARRAY['science'], 'editable creator settings are persisted');

SELECT throws_ok($q$UPDATE public.creator_profiles SET is_verified = true
  WHERE user_id = 'aabc0000-0000-4000-8000-000000000001'$q$,
  '42501', 'permission denied for table creator_profiles', 'owner cannot self-verify');
SELECT throws_ok($q$UPDATE public.creator_profiles SET premium_verified = true
  WHERE user_id = 'aabc0000-0000-4000-8000-000000000001'$q$,
  '42501', 'permission denied for table creator_profiles', 'owner cannot self-grant a premium badge');
SELECT throws_ok($q$UPDATE public.creator_profiles SET premium_until = now() + interval '100 years'
  WHERE user_id = 'aabc0000-0000-4000-8000-000000000001'$q$,
  '42501', 'permission denied for table creator_profiles', 'owner cannot extend premium expiry');
SELECT throws_ok($q$INSERT INTO public.creator_profiles (user_id, is_verified)
  VALUES ('aabc0000-0000-4000-8000-000000000001', true)$q$,
  '42501', 'permission denied for table creator_profiles', 'INSERT cannot forge verification');
SELECT throws_ok($q$INSERT INTO public.creator_profiles (user_id, premium_verified)
  VALUES ('aabc0000-0000-4000-8000-000000000001', true)$q$,
  '42501', 'permission denied for table creator_profiles', 'INSERT cannot forge a premium badge');
SELECT throws_ok($q$INSERT INTO public.creator_profiles (user_id, premium_until)
  VALUES ('aabc0000-0000-4000-8000-000000000001', now() + interval '100 years')$q$,
  '42501', 'permission denied for table creator_profiles', 'INSERT cannot forge premium expiry');
SELECT throws_ok($q$
  INSERT INTO public.creator_profiles (user_id, categories, is_verified)
  VALUES ('aabc0000-0000-4000-8000-000000000001', ARRAY['science'], true)
  ON CONFLICT (user_id) DO UPDATE SET is_verified = EXCLUDED.is_verified
$q$, '42501', 'permission denied for table creator_profiles', 'upsert cannot bypass protected columns');
WITH changed AS (
  UPDATE public.creator_profiles SET categories = ARRAY['tampered']
  WHERE user_id = 'aabc0000-0000-4000-8000-000000000003' RETURNING user_id
)
SELECT is((SELECT count(*) FROM changed), 0::bigint, 'owner cannot edit another creator profile');
SELECT throws_ok($q$UPDATE public.creator_profiles
  SET user_id = 'aabc0000-0000-4000-8000-000000000002'
  WHERE user_id = 'aabc0000-0000-4000-8000-000000000001'$q$,
  '42501', 'new row violates row-level security policy for table "creator_profiles"',
  'upsert ownership field cannot reassign the profile');
RESET ROLE;

SELECT is(has_any_column_privilege('anon', 'public.creator_profiles', 'INSERT'), false,
          'anonymous role has no profile insert grant');
SELECT is(has_any_column_privilege('anon', 'public.creator_profiles', 'UPDATE'), false,
          'anonymous role has no profile update grant');

INSERT INTO public.creator_applications
  (user_id, legal_name, display_name, category, status)
VALUES ('aabc0000-0000-4000-8000-000000000001', 'Reviewed creator', 'Reviewed creator', 'science', 'approved');
SET LOCAL ROLE authenticated;
SELECT is((public.become_creator() ->> 'success')::boolean, true,
          'approved applicant can still activate through the reviewed RPC');
SELECT is(public.is_creator(), true, 'reviewed activation grants server creator privileges');
RESET ROLE;

SELECT set_config('request.jwt.claims',
  '{"sub":"aabc0000-0000-4000-8000-000000000003","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT is(public.is_creator(), true, 'existing server-assigned creator role remains valid');
RESET ROLE;

SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SET LOCAL ROLE service_role;
SELECT lives_ok($q$SELECT public.sync_subscription(
  'aabc0000-0000-4000-8000-000000000001', 'premium_verified', 'active',
  now() + interval '1 day', 'sub_creator_authorization_test')$q$,
  'trusted billing RPC can still assign paid verification');
RESET ROLE;
SELECT is((SELECT premium_verified AND is_verified FROM public.creator_profiles
           WHERE user_id = 'aabc0000-0000-4000-8000-000000000001'), true,
          'trusted billing writes verification fields successfully');

SELECT set_config('request.jwt.claims',
  '{"sub":"aabc0000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($q$
  INSERT INTO public.creator_profiles (user_id, languages)
  VALUES ('aabc0000-0000-4000-8000-000000000001', ARRAY['en'])
  ON CONFLICT (user_id) DO UPDATE SET user_id = EXCLUDED.user_id, languages = EXCLUDED.languages
$q$, 'paid creator can still update editable settings');
SELECT is((SELECT premium_verified AND is_verified FROM public.creator_profiles
           WHERE user_id = 'aabc0000-0000-4000-8000-000000000001'), true,
          'editable settings upsert preserves server-assigned badges');
RESET ROLE;
SELECT is((SELECT categories FROM public.creator_profiles
           WHERE user_id = 'aabc0000-0000-4000-8000-000000000003'),
          ARRAY['original'], 'cross-owner write attempt left original settings intact');

SELECT * FROM finish();
ROLLBACK;
