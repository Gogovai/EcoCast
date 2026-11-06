-- Stateful premium-entitlement regression tests; all fixture writes roll back.
BEGIN;
SELECT plan(7);

INSERT INTO auth.users (
  id, instance_id, aud, role, email, encrypted_password, created_at, updated_at
) VALUES (
  '11111111-1111-4111-8111-111111111111',
  '00000000-0000-0000-0000-000000000000',
  'authenticated', 'authenticated',
  'premium-entitlement-test@example.invalid', '!', now(), now()
);

SELECT set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', true);
SET LOCAL ROLE authenticated;
SELECT is(public.has_active_premium(), false, 'no subscription cannot access premium');
RESET ROLE;

INSERT INTO public.subscriptions (user_id, plan, status, current_period_end)
VALUES ('11111111-1111-4111-8111-111111111111', 'premium_verified', 'active', now() + interval '1 day');

SET LOCAL ROLE authenticated;
SELECT is(public.has_active_premium(), true, 'active unexpired subscriber is entitled');
RESET ROLE;

UPDATE public.subscriptions SET current_period_end = now() - interval '1 minute'
WHERE user_id = '11111111-1111-4111-8111-111111111111';
SET LOCAL ROLE authenticated;
SELECT is(public.has_active_premium(), false, 'expired subscriber loses entitlement');
RESET ROLE;

UPDATE public.subscriptions SET current_period_end = NULL
WHERE user_id = '11111111-1111-4111-8111-111111111111';
SET LOCAL ROLE authenticated;
SELECT is(public.has_active_premium(), false, 'missing period end cannot grant entitlement');
RESET ROLE;

UPDATE public.subscriptions SET current_period_end = now() + interval '1 day', status = 'canceled'
WHERE user_id = '11111111-1111-4111-8111-111111111111';
SET LOCAL ROLE authenticated;
SELECT is(public.has_active_premium(), false, 'canceled subscription cannot grant entitlement');
RESET ROLE;

UPDATE public.subscriptions SET status = 'past_due'
WHERE user_id = '11111111-1111-4111-8111-111111111111';
SET LOCAL ROLE authenticated;
SELECT is(public.has_active_premium(), false, 'past-due subscription cannot grant entitlement');
RESET ROLE;

UPDATE public.subscriptions SET status = 'trialing'
WHERE user_id = '11111111-1111-4111-8111-111111111111';
SET LOCAL ROLE authenticated;
SELECT is(public.has_active_premium(), true, 'unexpired trial grants entitlement');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
