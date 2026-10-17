BEGIN;
SELECT plan(17);

INSERT INTO auth.users (
  id, instance_id, email, encrypted_password, email_confirmed_at,
  raw_user_meta_data, aud, role, created_at, updated_at
)
VALUES
  (
    'aaaa0000-0000-0000-0000-000000000101',
    '00000000-0000-0000-0000-000000000000',
    'review-admin@test.local', 'x', now(), '{}',
    'authenticated', 'authenticated', now(), now()
  ),
  (
    'aaaa0000-0000-0000-0000-000000000102',
    '00000000-0000-0000-0000-000000000000',
    'review-creator@test.local', 'x', now(), '{}',
    'authenticated', 'authenticated', now(), now()
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.users (id, email, username, full_name, role)
VALUES
  ('aaaa0000-0000-0000-0000-000000000101', 'review-admin@test.local', 'review_admin', 'Admin', 'admin'),
  ('aaaa0000-0000-0000-0000-000000000102', 'review-creator@test.local', 'review_creator', 'Creator', 'listener')
ON CONFLICT (id) DO UPDATE SET role = EXCLUDED.role;

INSERT INTO public.admin_permissions (user_id, tier)
VALUES ('aaaa0000-0000-0000-0000-000000000101', 'super_admin')
ON CONFLICT (user_id) DO UPDATE SET tier = EXCLUDED.tier;

INSERT INTO public.creator_applications (
  application_id, user_id, legal_name, display_name, category, status
)
VALUES (
  'bbbb0000-0000-0000-0000-000000000101',
  'aaaa0000-0000-0000-0000-000000000102',
  'Test Creator', 'Creator', 'Music', 'submitted'
);

INSERT INTO public.moderation_queue (
  queue_id, content_type, content_id, creator_id, submission_data
)
VALUES (
  'bbbb0000-0000-0000-0000-000000000102',
  'podcast',
  'cccc0000-0000-0000-0000-000000000101',
  'aaaa0000-0000-0000-0000-000000000102',
  '{"title":"Test podcast"}'
);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000101","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.admin_review_creator_application(
    'bbbb0000-0000-0000-0000-000000000101',
    'approved',
    NULL
  )$$,
  'super admin can approve creator applications'
);
RESET ROLE;

SELECT is(
  (SELECT status::text FROM public.creator_applications
   WHERE application_id = 'bbbb0000-0000-0000-0000-000000000101'),
  'approved',
  'creator application status is approved'
);
SELECT is(
  (SELECT reviewed_by FROM public.creator_applications
   WHERE application_id = 'bbbb0000-0000-0000-0000-000000000101'),
  'aaaa0000-0000-0000-0000-000000000101'::uuid,
  'reviewer is recorded using the authenticated UUID'
);
SELECT is(
  (SELECT role FROM public.users
   WHERE id = 'aaaa0000-0000-0000-0000-000000000102'),
  'creator',
  'approval activates the creator role'
);
SELECT is(
  (SELECT count(*) FROM public.creator_profiles
   WHERE user_id = 'aaaa0000-0000-0000-0000-000000000102'),
  1::bigint,
  'approval creates the creator profile'
);
SELECT is(
  (SELECT count(*) FROM public.audit_logs
   WHERE actor_id = 'aaaa0000-0000-0000-0000-000000000101'
     AND action = 'creator_application.review'
     AND entity_id = 'bbbb0000-0000-0000-0000-000000000101'),
  1::bigint,
  'approval is written to the admin audit log'
);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000101","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.admin_review_creator_verification(
    'bbbb0000-0000-0000-0000-000000000101',
    'approved',
    'Verified test document'
  )$$,
  'super admin can approve creator verification'
);
RESET ROLE;

SELECT is(
  (SELECT verification_status::text FROM public.creator_applications
   WHERE application_id = 'bbbb0000-0000-0000-0000-000000000101'),
  'approved',
  'verification status is approved'
);
SELECT is(
  (SELECT verification_reviewed_by FROM public.creator_applications
   WHERE application_id = 'bbbb0000-0000-0000-0000-000000000101'),
  'aaaa0000-0000-0000-0000-000000000101'::uuid,
  'verification reviewer is recorded using the authenticated UUID'
);
SELECT is(
  (SELECT is_verified FROM public.creator_profiles
   WHERE user_id = 'aaaa0000-0000-0000-0000-000000000102'),
  true,
  'verification approval enables creator verification'
);
SELECT is(
  (SELECT count(*) FROM public.audit_logs
   WHERE actor_id = 'aaaa0000-0000-0000-0000-000000000101'
     AND action = 'creator_verification.review'
     AND entity_id = 'bbbb0000-0000-0000-0000-000000000101'),
  1::bigint,
  'verification approval is written to the admin audit log'
);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000101","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.admin_decide_moderation_item(
    'bbbb0000-0000-0000-0000-000000000102',
    'approve',
    'Approved by admin',
    NULL
  )$$,
  'super admin can approve moderation queue items'
);
RESET ROLE;

SELECT is(
  (SELECT status::text FROM public.moderation_queue
   WHERE queue_id = 'bbbb0000-0000-0000-0000-000000000102'),
  'approved',
  'moderation item status is approved'
);
SELECT is(
  (SELECT reviewed_by FROM public.moderation_queue
   WHERE queue_id = 'bbbb0000-0000-0000-0000-000000000102'),
  'aaaa0000-0000-0000-0000-000000000101'::uuid,
  'moderation reviewer is recorded using the authenticated UUID'
);
SELECT is(
  (SELECT assigned_to FROM public.moderation_queue
   WHERE queue_id = 'bbbb0000-0000-0000-0000-000000000102'),
  'aaaa0000-0000-0000-0000-000000000101'::uuid,
  'decision assigns the item to the authenticated reviewer'
);
SELECT is(
  (SELECT count(*) FROM public.audit_logs
   WHERE actor_id = 'aaaa0000-0000-0000-0000-000000000101'
     AND action = 'moderation_queue.review'
     AND entity_id = 'bbbb0000-0000-0000-0000-000000000102'),
  1::bigint,
  'moderation decision is written to the admin audit log'
);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"aaaa0000-0000-0000-0000-000000000102","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.admin_review_creator_application(
    'bbbb0000-0000-0000-0000-000000000101',
    'rejected',
    'Unauthorized attempt'
  )$$,
  'forbidden',
  'non-admin cannot approve or reject creator applications'
);
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
