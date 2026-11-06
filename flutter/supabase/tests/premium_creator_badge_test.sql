-- Integration-style database test of creator badge lifecycle.
-- Requires pgTAP and the premium badge synchronization migration.
BEGIN;
SELECT plan(5);
INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,created_at,updated_at)
VALUES('11111111-1111-4111-8111-111111111111','00000000-0000-0000-0000-000000000000','authenticated','authenticated','badge-lifecycle-test@example.invalid','!',now(),now());

DO $$ BEGIN PERFORM public.sync_subscription('11111111-1111-4111-8111-111111111111','premium_verified','active',now()+interval '1 day','sub_test_badge'); END $$;
SELECT is((SELECT premium_verified FROM public.creator_profiles WHERE user_id='11111111-1111-4111-8111-111111111111'),true,'active subscription enables creator badge');

DO $$ BEGIN PERFORM public.sync_subscription('11111111-1111-4111-8111-111111111111','premium_verified','past_due',now()+interval '1 day','sub_test_badge'); END $$;
SELECT is((SELECT premium_verified FROM public.creator_profiles WHERE user_id='11111111-1111-4111-8111-111111111111'),false,'past_due revokes creator badge');

DO $$ BEGIN PERFORM public.sync_subscription('11111111-1111-4111-8111-111111111111','premium_verified','trialing',now()+interval '1 day','sub_test_badge'); END $$;
SELECT is((SELECT premium_verified FROM public.creator_profiles WHERE user_id='11111111-1111-4111-8111-111111111111'),true,'valid trial restores badge');

DO $$ BEGIN PERFORM public.sync_subscription('11111111-1111-4111-8111-111111111111','premium_verified','canceled',now()+interval '1 day','sub_test_badge'); END $$;
SELECT is((SELECT premium_verified FROM public.creator_profiles WHERE user_id='11111111-1111-4111-8111-111111111111'),false,'canceled subscription revokes badge');

DO $$ BEGIN PERFORM public.grant_premium('11111111-1111-4111-8111-111111111111','premium_verified','cs_test_badge',now()-interval '1 day','sub_test_badge',null,'active'); END $$;
SELECT is((SELECT premium_verified FROM public.creator_profiles WHERE user_id='11111111-1111-4111-8111-111111111111'),false,'expired checkout cannot re-enable badge');

SELECT * FROM finish();
ROLLBACK;
