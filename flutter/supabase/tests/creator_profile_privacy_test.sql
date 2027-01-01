BEGIN;

INSERT INTO auth.users
  (id, instance_id, email, encrypted_password, email_confirmed_at,
   raw_user_meta_data, aud, role, created_at, updated_at)
VALUES
  ('f7000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
   'creator-private@test.local', 'x', now(), '{"full_name":"Private Creator"}',
   'authenticated', 'authenticated', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
VALUES
  ('f7000000-0000-0000-0000-000000000001', 'creator-private@test.local',
   'private_creator', 'Private Creator', 'creator', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.creator_profiles
  (user_id, categories, languages, social_links, donation_links, podcast_links,
   followers_settings, visibility_settings, is_verified, premium_verified, premium_until)
VALUES
  ('f7000000-0000-0000-0000-000000000001',
   ARRAY['Podcast'], ARRAY['English'], '[]'::jsonb, '[]'::jsonb, '[]'::jsonb,
   '{"showFollowerCount":false}'::jsonb, '{"showEmail":false}'::jsonb,
   false, false, null)
ON CONFLICT (user_id) DO UPDATE SET
  followers_settings=EXCLUDED.followers_settings,
  visibility_settings=EXCLUDED.visibility_settings;

SELECT plan(9);

SELECT ok(NOT has_column_privilege('anon','public.creator_profiles','followers_settings','SELECT'),
          'anonymous users cannot read follower privacy settings');
SELECT ok(NOT has_column_privilege('authenticated','public.creator_profiles','followers_settings','SELECT'),
          'other authenticated users cannot read follower privacy settings');
SELECT ok(NOT has_column_privilege('anon','public.creator_profiles','visibility_settings','SELECT'),
          'anonymous users cannot read visibility settings');
SELECT ok(NOT has_column_privilege('authenticated','public.creator_profiles','premium_until','SELECT'),
          'other authenticated users cannot read premium expiry timestamps');
SELECT ok(NOT has_column_privilege('anon','public.creator_profiles','premium_verified','SELECT'),
          'anonymous users cannot read private premium verification metadata');
SELECT ok(has_column_privilege('authenticated','public.creator_profiles','social_links','SELECT'),
          'public creator social links remain readable');
SELECT ok(has_function_privilege('authenticated','public.get_my_creator_private_settings()','EXECUTE'),
          'authenticated creators can call the self-service settings RPC');
SELECT ok(NOT has_function_privilege('anon','public.get_my_creator_private_settings()','EXECUTE'),
          'anonymous users cannot call the private settings RPC');

SELECT set_config('request.jwt.claim.sub','f7000000-0000-0000-0000-000000000001',true);
SELECT ok(
  public.get_my_creator_private_settings()->'followers_settings' = '{"showFollowerCount":false}'::jsonb,
  'creator can retrieve their own private follower settings through the RPC'
);

SELECT * FROM finish();
ROLLBACK;
