BEGIN;

INSERT INTO auth.users
  (id, instance_id, email, encrypted_password, email_confirmed_at,
   raw_user_meta_data, aud, role, created_at, updated_at)
VALUES
  ('f8000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
   'patron-creator@test.local', 'x', now(), '{"full_name":"Patron Creator"}',
   'authenticated', 'authenticated', now(), now()),
  ('f8000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000',
   'patron-user@test.local', 'x', now(), '{"full_name":"Patron User"}',
   'authenticated', 'authenticated', now(), now()),
  ('f8000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000',
   'patron-outsider@test.local', 'x', now(), '{"full_name":"Patron Outsider"}',
   'authenticated', 'authenticated', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
VALUES
  ('f8000000-0000-0000-0000-000000000001', 'patron-creator@test.local', 'patron_creator', 'Patron Creator', 'creator', now(), now()),
  ('f8000000-0000-0000-0000-000000000002', 'patron-user@test.local', 'patron_user', 'Patron User', 'listener', now(), now()),
  ('f8000000-0000-0000-0000-000000000003', 'patron-outsider@test.local', 'patron_outsider', 'Patron Outsider', 'listener', now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.patron_tiers
  (id, creator_id, name, amount_coins, interval_months, perks, is_active, patron_count, created_at, updated_at)
VALUES
  ('f9000000-0000-0000-0000-000000000001',
   'f8000000-0000-0000-0000-000000000001',
   'Test Tier', 100, 1, '[]'::jsonb, true, 1, now(), now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.patron_subscriptions
  (id, patron_id, tier_id, status, started_at, next_billing_at, created_at)
VALUES
  ('fa000000-0000-0000-0000-000000000001',
   'f8000000-0000-0000-0000-000000000002',
   'f9000000-0000-0000-0000-000000000001',
   'active', now(), now()+interval '1 month', now())
ON CONFLICT (id) DO NOTHING;

SELECT plan(20);

SELECT ok(NOT has_table_privilege('authenticated','public.patron_subscriptions','INSERT'),
          'clients cannot create patron subscriptions directly');
SELECT ok(NOT has_table_privilege('authenticated','public.patron_subscriptions','UPDATE'),
          'clients cannot alter subscription status or billing dates directly');
SELECT ok(NOT has_table_privilege('authenticated','public.patron_subscriptions','DELETE'),
          'clients cannot delete subscription history directly');
SELECT ok(NOT has_table_privilege('authenticated','public.patron_transactions','INSERT'),
          'clients cannot fabricate patron payment transactions');
SELECT ok(NOT has_table_privilege('authenticated','public.patron_transactions','UPDATE'),
          'clients cannot alter patron payment transactions');
SELECT ok(NOT has_column_privilege('authenticated','public.patron_subscriptions','status','INSERT'),
          'clients cannot insert subscription status through column grants');
SELECT ok(NOT has_column_privilege('authenticated','public.patron_subscriptions','status','UPDATE'),
          'clients cannot update subscription status through column grants');
SELECT ok(NOT has_column_privilege('anon','public.patron_subscriptions','status','INSERT'),
          'anonymous users cannot insert subscription status');
SELECT ok(NOT has_column_privilege('authenticated','public.patron_transactions','amount_coins','INSERT'),
          'clients cannot fabricate transaction amounts through column grants');
SELECT ok(NOT has_column_privilege('authenticated','public.patron_transactions','status','UPDATE'),
          'clients cannot alter transaction status through column grants');
SELECT ok(NOT has_table_privilege('authenticated','public.gift_transactions','INSERT'),
          'clients cannot fabricate gift ledger rows');
SELECT ok(NOT has_column_privilege('authenticated','public.gift_transactions','Status','UPDATE'),
          'clients cannot alter gift settlement status');
SELECT ok(NOT has_table_privilege('anon','public.gift_transactions','INSERT'),
          'anonymous users cannot write gift ledger rows');
SELECT ok(has_function_privilege('authenticated','public.cancel_my_patron_subscription(uuid)','EXECUTE'),
          'authenticated patrons can cancel through the server-side RPC');
SELECT ok(NOT has_function_privilege('anon','public.cancel_my_patron_subscription(uuid)','EXECUTE'),
          'anonymous users cannot cancel subscriptions');

SELECT set_config('request.jwt.claim.sub','f8000000-0000-0000-0000-000000000002',true);
SELECT ok((public.cancel_my_patron_subscription('fa000000-0000-0000-0000-000000000001')->>'ok')='true',
          'a patron can cancel their own subscription');
SELECT is((SELECT status FROM public.patron_subscriptions WHERE id='fa000000-0000-0000-0000-000000000001'),
          'cancelled','cancellation is persisted');
SELECT is((SELECT patron_count FROM public.patron_tiers WHERE id='f9000000-0000-0000-0000-000000000001'),
          0,'cancellation decrements patron count exactly once');

SELECT set_config('request.jwt.claim.sub','f8000000-0000-0000-0000-000000000003',true);
SELECT ok((public.cancel_my_patron_subscription('fa000000-0000-0000-0000-000000000001')->>'ok')='false',
          'another user cannot cancel someone else subscription');
SELECT is((SELECT status FROM public.patron_subscriptions WHERE id='fa000000-0000-0000-0000-000000000001'),
          'cancelled','unauthorized cancellation leaves the subscription unchanged');

SELECT * FROM finish();
ROLLBACK;
