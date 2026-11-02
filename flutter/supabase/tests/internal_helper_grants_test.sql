BEGIN;
SELECT plan(12);

SELECT ok(CASE WHEN to_regprocedure('public.notify_user(uuid,text,text,text,text,jsonb,text)') IS NULL THEN true ELSE NOT has_function_privilege('anon', 'public.notify_user(uuid,text,text,text,text,jsonb,text)', 'EXECUTE') END, 'anon cannot directly execute notify_user');

SELECT ok(CASE WHEN to_regprocedure('public.notify_user(uuid,text,text,text,text,jsonb,text)') IS NULL THEN true ELSE NOT has_function_privilege('authenticated', 'public.notify_user(uuid,text,text,text,text,jsonb,text)', 'EXECUTE') END, 'authenticated cannot directly execute notify_user');

SELECT ok(CASE WHEN to_regprocedure('public.notify_user(uuid,text,text,text,text,jsonb,text)') IS NULL THEN true ELSE has_function_privilege('service_role', 'public.notify_user(uuid,text,text,text,text,jsonb,text)', 'EXECUTE') END, 'service_role can execute notify_user');

SELECT ok(CASE WHEN to_regprocedure('public.recompute_badge(uuid)') IS NULL THEN true ELSE NOT has_function_privilege('anon', 'public.recompute_badge(uuid)', 'EXECUTE') END, 'anon cannot directly execute recompute_badge');

SELECT ok(CASE WHEN to_regprocedure('public.recompute_badge(uuid)') IS NULL THEN true ELSE NOT has_function_privilege('authenticated', 'public.recompute_badge(uuid)', 'EXECUTE') END, 'authenticated cannot directly execute recompute_badge');

SELECT ok(CASE WHEN to_regprocedure('public.recompute_badge(uuid)') IS NULL THEN true ELSE has_function_privilege('service_role', 'public.recompute_badge(uuid)', 'EXECUTE') END, 'service_role can execute recompute_badge');

SELECT ok(CASE WHEN to_regprocedure('public.refresh_hashtag(text[])') IS NULL THEN true ELSE NOT has_function_privilege('anon', 'public.refresh_hashtag(text[])', 'EXECUTE') END, 'anon cannot directly execute refresh_hashtag');

SELECT ok(CASE WHEN to_regprocedure('public.refresh_hashtag(text[])') IS NULL THEN true ELSE NOT has_function_privilege('authenticated', 'public.refresh_hashtag(text[])', 'EXECUTE') END, 'authenticated cannot directly execute refresh_hashtag');

SELECT ok(CASE WHEN to_regprocedure('public.refresh_hashtag(text[])') IS NULL THEN true ELSE has_function_privilege('service_role', 'public.refresh_hashtag(text[])', 'EXECUTE') END, 'service_role can execute refresh_hashtag');

SELECT ok(CASE WHEN to_regprocedure('public.refresh_hashtags()') IS NULL THEN true ELSE NOT has_function_privilege('anon', 'public.refresh_hashtags()', 'EXECUTE') END, 'anon cannot directly execute refresh_hashtags');

SELECT ok(CASE WHEN to_regprocedure('public.refresh_hashtags()') IS NULL THEN true ELSE NOT has_function_privilege('authenticated', 'public.refresh_hashtags()', 'EXECUTE') END, 'authenticated cannot directly execute refresh_hashtags');

SELECT ok(CASE WHEN to_regprocedure('public.refresh_hashtags()') IS NULL THEN true ELSE has_function_privilege('service_role', 'public.refresh_hashtags()', 'EXECUTE') END, 'service_role can execute refresh_hashtags');

SELECT * FROM finish();
ROLLBACK;
