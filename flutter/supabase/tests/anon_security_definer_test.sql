BEGIN;
SELECT plan(9);

SELECT ok(CASE WHEN to_regprocedure('public.become_creator(uuid)') IS NULL THEN true ELSE NOT has_function_privilege('anon', 'public.become_creator(uuid)', 'EXECUTE') END, 'anon cannot execute admin-only become_creator(uuid)');

SELECT ok(CASE WHEN to_regprocedure('public.become_creator(uuid)') IS NULL THEN true ELSE has_function_privilege('authenticated', 'public.become_creator(uuid)', 'EXECUTE') END, 'authenticated can invoke guarded become_creator(uuid)');

SELECT ok(CASE WHEN to_regprocedure('public.become_creator(uuid)') IS NULL THEN true ELSE has_function_privilege('service_role', 'public.become_creator(uuid)', 'EXECUTE') END, 'service_role can invoke become_creator(uuid)');

SELECT ok(CASE WHEN to_regprocedure('public.populate_episode_creator_id()') IS NULL THEN true ELSE NOT has_function_privilege('anon', 'public.populate_episode_creator_id()', 'EXECUTE') END, 'anon cannot execute episode creator trigger helper');

SELECT ok(CASE WHEN to_regprocedure('public.populate_episode_creator_id()') IS NULL THEN true ELSE NOT has_function_privilege('authenticated', 'public.populate_episode_creator_id()', 'EXECUTE') END, 'authenticated cannot execute episode creator trigger helper');

SELECT ok(CASE WHEN to_regprocedure('public.populate_episode_creator_id()') IS NULL THEN true ELSE EXISTS (SELECT 1 FROM pg_trigger WHERE tgfoid = to_regprocedure('public.populate_episode_creator_id()') AND NOT tgisinternal) END, 'episode creator trigger remains attached');

SELECT ok(CASE WHEN to_regprocedure('public.sync_podcast_episode_count()') IS NULL THEN true ELSE NOT has_function_privilege('anon', 'public.sync_podcast_episode_count()', 'EXECUTE') END, 'anon cannot execute podcast count trigger helper');

SELECT ok(CASE WHEN to_regprocedure('public.sync_podcast_episode_count()') IS NULL THEN true ELSE NOT has_function_privilege('authenticated', 'public.sync_podcast_episode_count()', 'EXECUTE') END, 'authenticated cannot execute podcast count trigger helper');

SELECT ok(CASE WHEN to_regprocedure('public.sync_podcast_episode_count()') IS NULL THEN true ELSE EXISTS (SELECT 1 FROM pg_trigger WHERE tgfoid = to_regprocedure('public.sync_podcast_episode_count()') AND NOT tgisinternal) END, 'podcast count trigger remains attached');

SELECT * FROM finish();
ROLLBACK;
