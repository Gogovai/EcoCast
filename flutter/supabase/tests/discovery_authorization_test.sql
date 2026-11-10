-- Executable authorization regressions; fixtures must run only in local/test DBs.
-- scripts/test_discovery_security.sh supplies an isolated PostgreSQL 17 harness.
BEGIN;
CREATE FUNCTION pg_temp.assert_true(value boolean, description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', description; END IF;
  RAISE NOTICE 'PASS: %', description;
END $$;
CREATE FUNCTION pg_temp.denied(command text)
RETURNS boolean LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE command;
  RETURN false;
EXCEPTION WHEN insufficient_privilege THEN RETURN true;
END $$;

INSERT INTO auth.users(id,instance_id,aud,role,email,encrypted_password,raw_user_meta_data,created_at,updated_at)
SELECT ('acde0000-0000-4000-8000-' || lpad(n::text,12,'0'))::uuid,
 '00000000-0000-0000-0000-000000000000','authenticated','authenticated',
 'discovery-' || n || '@example.invalid','!','{}',now(),now()
FROM generate_series(1,5) n;
INSERT INTO public.users(id,email,username,full_name,role)
SELECT id,email,'discovery_' || right(id::text,1),'Discovery creator','creator'
FROM auth.users WHERE id::text LIKE 'acde0000-%'
ON CONFLICT(id) DO UPDATE SET role='creator';
INSERT INTO public.profiles(id,display_name,username)
SELECT id,'Original creator','discovery_' || right(id::text,1)
FROM auth.users WHERE id::text LIKE 'acde0000-%'
ON CONFLICT(id) DO UPDATE SET display_name='Original creator';
INSERT INTO public.categories(slug,name,is_active)
VALUES ('__discovery_auth_test','Discovery authorization test',true);

INSERT INTO public.podcasts("Id","CreatorId","Title","Category","Language","IsPublic","Status",
 "TotalPlays","OwnerName","OwnerEmail")
SELECT ('bcde0000-0000-4000-8000-' || lpad(n::text,12,'0'))::uuid,
 ('acde0000-0000-4000-8000-' || lpad((CASE WHEN n=2 THEN 3 WHEN n IN (5,8) THEN 4 WHEN n=6 THEN 1 WHEN n=9 THEN 5 ELSE 2 END)::text,12,'0'))::uuid,
 'Discovery fixture ' || n,'Discovery authorization test',
 CASE WHEN n=3 THEN 'private_lang' WHEN n=4 THEN 'draft_lang' ELSE 'en' END,
 n<>3,CASE WHEN n=4 THEN 'draft' ELSE 'published' END,n*10,
 'Private publisher','private@example.invalid'
FROM generate_series(1,10) n;
INSERT INTO public.user_blocks(blocker_id,blocked_id)
VALUES ('acde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000003');
INSERT INTO public.listening_history(user_id,podcast_id)
VALUES ('acde0000-0000-4000-8000-000000000001','bcde0000-0000-4000-8000-000000000007');
INSERT INTO public.likes(user_id,content_id,content_type)
VALUES ('acde0000-0000-4000-8000-000000000001','bcde0000-0000-4000-8000-000000000001','podcast'),
 ('acde0000-0000-4000-8000-000000000001','bcde0000-0000-4000-8000-000000000003','podcast');
INSERT INTO public.episodes("PodcastId","Title","PublishedAt","IsPublished")
VALUES ('bcde0000-0000-4000-8000-000000000001','Public episode','2025-01-01',true),
 ('bcde0000-0000-4000-8000-000000000001','Draft episode','2026-01-01',false),
 ('bcde0000-0000-4000-8000-000000000003','Private episode','2026-02-01',true);
UPDATE public.episodes SET "PlayCount"=CASE "Title" WHEN 'Public episode' THEN 10 WHEN 'Private episode' THEN 30 ELSE 100 END;
INSERT INTO public.playlists(user_id,name,is_public)
VALUES ('acde0000-0000-4000-8000-000000000002','Public playlist',true),
 ('acde0000-0000-4000-8000-000000000002','Private playlist',false);
INSERT INTO public.listening_history(user_id,duration_seconds)
VALUES ('acde0000-0000-4000-8000-000000000002',120);
INSERT INTO public.search_history(user_id,query)
VALUES ('acde0000-0000-4000-8000-000000000002','search private history');
INSERT INTO public.search_trends(query,search_count,last_searched_at)
VALUES ('search low volume',1,now()),('search shared',2,now()),(' Search Shared ',1,now()),
 ('search expired',100,now()-interval '2 days');
INSERT INTO public.featured_collections(slug,title,collection_type,is_active,sort_order)
VALUES ('__discovery_auth_test','Discovery fixtures','editor_picks',true,1);
UPDATE public.podcasts SET "FollowersCount"=CASE WHEN "IsPublic" THEN 1 ELSE 999 END;

SELECT pg_temp.assert_true(NOT has_function_privilege('anon','public.get_personal_feed(integer,boolean)','EXECUTE'),
 'anonymous callers cannot execute the personalized RPC');
SELECT pg_temp.assert_true(has_function_privilege('authenticated','public.get_personal_feed(integer,boolean)','EXECUTE'),
 'authenticated callers retain the personalized RPC');
SELECT pg_temp.assert_true(NOT has_table_privilege('authenticated','public.recommendation_cache','SELECT,INSERT,UPDATE,DELETE'),
 'raw recommendation payloads and cache mutations are server-only');
SELECT pg_temp.assert_true(NOT has_table_privilege('anon','public.search_trends','SELECT')
 AND NOT has_table_privilege('authenticated','public.search_trends','SELECT'),
 'raw search counters have no client read grant');
SELECT pg_temp.assert_true(NOT has_function_privilege('anon','public.refresh_hashtag(text[])','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.refresh_hashtags()','EXECUTE')
 AND has_function_privilege('service_role','public.refresh_hashtags()','EXECUTE'),
 'topic maintenance is restricted to the trusted server');

SET LOCAL ROLE anon;
SELECT pg_temp.assert_true(pg_temp.denied('SELECT * FROM public.search_trends'),
 'anonymous direct raw search reads fail');
SELECT pg_temp.assert_true((SELECT jsonb_agg(to_jsonb(t)) FROM public.get_trending_searches(25) t)=
 '[{"query":"search shared","search_count":3}]'::jsonb,
 'public trending search RPC retains only aggregated interest');
SELECT pg_temp.assert_true((SELECT podcast_count=8 FROM public.get_categories_with_counts()
 WHERE slug='__discovery_auth_test'),'public category counts exclude private and unpublished shows');
SELECT pg_temp.assert_true(NOT EXISTS (SELECT 1 FROM public.get_podcast_languages() WHERE language IN ('private_lang','draft_lang')),
 'language discovery excludes private and unpublished shows');
SELECT pg_temp.assert_true((SELECT podcast_count=3 AND total_plays=180 AND likes=1
 AND last_activity='2025-01-01'::timestamptz FROM public.get_popular_creators(50)
 WHERE user_id='acde0000-0000-4000-8000-000000000002'),
 'creator counts, plays, likes and last activity contain only public published content');
SELECT pg_temp.assert_true(public.get_profile_stats('acde0000-0000-4000-8000-000000000002') @>
 '{"podcasts":3,"episodes_published":1,"plays":10,"likes":1,"playlists":1,"hours_listened":0,"episodes_played":0}',
 'public profile totals exclude private shows, episodes, likes, playlists and listening history');
SELECT pg_temp.assert_true(jsonb_array_length(public.get_search_suggestions('discovery fixture',25)->'podcasts')=8
 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_search_suggestions('discovery fixture',25)->'podcasts') item
 WHERE item->>'title' IN ('Discovery fixture 3','Discovery fixture 4')),
 'prefix suggestions omit private and draft titles and identifiers');
SELECT pg_temp.assert_true(EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_search_suggestions('original',25)->'creators') item
 WHERE item->>'user_id'='acde0000-0000-4000-8000-000000000002' AND item->>'followers'='3'),
 'creator suggestions aggregate public show followers only');
SELECT pg_temp.assert_true(public.get_search_suggestions('search',25)->'trending'=
 '[{"query":"search shared","search_count":3}]'::jsonb
 AND public.get_search_suggestions('search',25)->'recent'='[]',
 'anonymous suggestions require aggregated search interest and cannot read user search history');
SELECT pg_temp.assert_true(NOT EXISTS (
 SELECT 1 FROM jsonb_array_elements(public.get_featured_collections()) collection,
 jsonb_array_elements(collection->'podcasts') item
 WHERE item->>'IsPublic'<>'true' OR item->>'Status'<>'published' OR item ?| ARRAY['OwnerEmail','OwnerName']),
 'invoker featured collections work with column grants and expose public fields only');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000002","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(pg_temp.denied('SELECT * FROM public.search_trends'),
 'authenticated direct raw search reads fail');
SELECT pg_temp.assert_true(pg_temp.denied('SELECT public.refresh_hashtags()'),
 'authenticated callers cannot force a privileged aggregate rebuild');
SELECT pg_temp.assert_true(public.get_profile_stats('acde0000-0000-4000-8000-000000000002') @>
 '{"podcasts":4,"episodes_published":2,"plays":40,"likes":2,"playlists":2,"hours_listened":2,"episodes_played":1}',
 'profile owners retain their own private statistics');
SELECT pg_temp.assert_true(jsonb_array_length(public.get_search_suggestions('search',25)->'recent')=1,
 'signed-in suggestions retain the caller own recent search history');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000001","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(jsonb_array_length(public.get_personal_feed(50,true))=5,
 'forced computation excludes private, draft, own, blocked and previously listened shows');
SELECT pg_temp.assert_true(NOT EXISTS (SELECT 1 FROM jsonb_array_elements(public.get_personal_feed(50)) item
 WHERE item ?| ARRAY['OwnerEmail','OwnerName','FuturePrivateColumn']),
 'feed output uses a public allowlist and excludes publisher contact fields');
SELECT pg_temp.assert_true(jsonb_array_length(public.get_personal_feed(1))=1,
 'cache hits respect the requested smaller limit');
SELECT pg_temp.assert_true(public.get_personal_feed(0)='[]' AND public.get_personal_feed(-1)='[]',
 'zero and negative limits produce no rows');
SELECT pg_temp.assert_true(jsonb_array_length(public.get_personal_feed(NULL))=5,
 'null limit uses the default without disabling bounds');
DO $$ BEGIN
  BEGIN
    INSERT INTO public.recommendation_cache(user_id,payload,expires_at)
    VALUES(auth.uid(),'[]',now()+interval '1 day');
    RAISE EXCEPTION 'FAIL: cache INSERT unexpectedly allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    UPDATE public.recommendation_cache SET payload='[]' WHERE user_id=auth.uid();
    RAISE EXCEPTION 'FAIL: cache UPDATE unexpectedly allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
SELECT pg_temp.assert_true(NOT EXISTS (
 SELECT 1 FROM public.recommendation_cache rc, jsonb_array_elements(rc.payload) item
 WHERE rc.user_id='acde0000-0000-4000-8000-000000000001' AND
 (item - 'Id' - 'score') <> '{}'::jsonb), 'persisted cache contains only ranking IDs and scores');

-- Change authorization and public metadata after the cache has been populated.
UPDATE public.podcasts SET "IsPublic"=false WHERE "Id"='bcde0000-0000-4000-8000-000000000005';
UPDATE public.podcasts SET "Status"='draft' WHERE "Id"='bcde0000-0000-4000-8000-000000000008';
UPDATE public.podcasts SET "Title"='Fresh public title' WHERE "Id"='bcde0000-0000-4000-8000-000000000010';
UPDATE public.profiles SET display_name='Fresh creator name' WHERE id='acde0000-0000-4000-8000-000000000002';
INSERT INTO public.user_blocks(blocker_id,blocked_id)
VALUES ('acde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000005');
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(jsonb_array_length(public.get_personal_feed(50))=2,
 'cache hits immediately remove newly private, unpublished and blocked shows');
SELECT pg_temp.assert_true(EXISTS (SELECT 1 FROM jsonb_array_elements(public.get_personal_feed(50)) item
 WHERE item->>'Title'='Fresh public title' AND item->>'creator_name'='Fresh creator name'),
 'cache hits return current podcast and profile metadata');
RESET ROLE;
INSERT INTO public.listening_history(user_id,podcast_id)
VALUES ('acde0000-0000-4000-8000-000000000001','bcde0000-0000-4000-8000-000000000001');
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(jsonb_array_length(public.get_personal_feed(50))=1,
 'cache hits remove newly listened shows');
RESET ROLE;
DELETE FROM public.podcasts WHERE "Id"='bcde0000-0000-4000-8000-000000000010';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.get_personal_feed(50)='[]','deleted cache candidates disappear immediately');
RESET ROLE;

-- Legacy or malformed payloads cannot manufacture public fields or reveal IDs
-- that are now private. Invalid UUID strings are harmless rather than cast errors.
DELETE FROM public.listening_history WHERE user_id='acde0000-0000-4000-8000-000000000001';
UPDATE public.recommendation_cache SET payload='[
 {"Id":"invalid-uuid","OwnerEmail":"forged-secret"},
 {"Id":"bcde0000-0000-4000-8000-000000000003","Title":"private show"},
 {"Id":"bcde0000-0000-4000-8000-000000000001","Title":"forged title","OwnerEmail":"forged-secret"}]'
WHERE user_id='acde0000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(jsonb_array_length(public.get_personal_feed(50))=1
 AND public.get_personal_feed(50)->0->>'Title'='Discovery fixture 1'
 AND NOT(public.get_personal_feed(50)->0 ? 'OwnerEmail'),
 'legacy cached JSON is rehydrated and never trusted as authorization or output');
RESET ROLE;
UPDATE public.recommendation_cache SET payload='{"invalid":"shape"}'
WHERE user_id='acde0000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(jsonb_typeof(public.get_personal_feed(50))='array',
 'malformed cached shape is safely recomputed');
RESET ROLE;
INSERT INTO public.podcasts("CreatorId","Title","Category","Language","Status","IsPublic")
SELECT 'acde0000-0000-4000-8000-000000000002','Bound fixture '||n,'Discovery authorization test','en','published',true
FROM generate_series(1,60) n;
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(jsonb_array_length(public.get_personal_feed(2147483647,true))=50,
 'extreme limits cannot bypass the fifty-row work/output bound');
SELECT pg_temp.assert_true(jsonb_array_length(public.get_search_suggestions('bound fixture',2147483647)->'podcasts')=25,
 'extreme suggestion limits remain bounded');
RESET ROLE;

-- Topic visibility follows both parent and episode state and removes old names.
INSERT INTO public.podcasts("Id","CreatorId","Title","Category","Language","Status","IsPublic","Tags") VALUES
 ('bcdf0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000002',
  'Private topic fixture','Discovery authorization test','en','published',false,ARRAY['__topic_private','__topic_shared']),
 ('bcdf0000-0000-4000-8000-000000000002','acde0000-0000-4000-8000-000000000002',
  'Draft topic fixture','Discovery authorization test','en','draft',true,ARRAY['__topic_draft']),
 ('bcdf0000-0000-4000-8000-000000000003','acde0000-0000-4000-8000-000000000002',
  'Public topic fixture','Discovery authorization test','en','published',true,ARRAY['__topic_public','__topic_shared']);
INSERT INTO public.episodes("Id","PodcastId","Title","IsPublished","Tags") VALUES
 ('ccdf0000-0000-4000-8000-000000000001','bcdf0000-0000-4000-8000-000000000001',
  'Private parent episode',true,ARRAY['__topic_private_episode']),
 ('ccdf0000-0000-4000-8000-000000000002','bcdf0000-0000-4000-8000-000000000003',
  'Draft topic episode',false,ARRAY['__topic_draft_episode']),
 ('ccdf0000-0000-4000-8000-000000000003','bcdf0000-0000-4000-8000-000000000003',
  'Public topic episode',true,ARRAY['__topic_episode','__topic_shared']);
SET LOCAL ROLE anon;
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag IN
 ('__topic_private','__topic_private_episode','__topic_draft','__topic_draft_episode')),
 'private parent, draft parent and unpublished episode topic names remain hidden');
SELECT pg_temp.assert_true((SELECT usage_count=2 AND trending_score=2 FROM public.hashtags WHERE tag='__topic_shared'),
 'shared topic counts include only public published uses');
SELECT pg_temp.assert_true(public.get_search_suggestions('__topic_',25)->'hashtags' @>
 '[{"tag":"__topic_public","usage_count":1}]'::jsonb
 AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.get_search_suggestions('__topic_',25)->'hashtags') item
 WHERE item->>'tag' IN ('__topic_private','__topic_private_episode','__topic_draft','__topic_draft_episode')),
 'topic suggestions expose only the current public topic index');
RESET ROLE;
UPDATE public.podcasts SET "Tags"=ARRAY['__topic_renamed','__topic_shared']
 WHERE "Id"='bcdf0000-0000-4000-8000-000000000003';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_public')
 AND EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_renamed'),
 'podcast tag changes remove obsolete public names');
UPDATE public.episodes SET "Tags"=ARRAY['__topic_episode_renamed','__topic_shared']
 WHERE "Id"='ccdf0000-0000-4000-8000-000000000003';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_episode')
 AND EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_episode_renamed'),
 'episode tag changes remove obsolete public names');
UPDATE public.episodes SET "IsPublished"=true WHERE "Id"='ccdf0000-0000-4000-8000-000000000002';
SELECT pg_temp.assert_true(EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_draft_episode' AND usage_count=1),
 'publishing a public episode adds its topics');
UPDATE public.episodes SET "IsPublished"=false WHERE "Id"='ccdf0000-0000-4000-8000-000000000002';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_draft_episode'),
 'unpublishing an episode removes its topics');
UPDATE public.podcasts SET "IsPublic"=true WHERE "Id"='bcdf0000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_private_episode' AND usage_count=1)
 AND (SELECT usage_count=3 FROM public.hashtags WHERE tag='__topic_shared'),
 'publishing a private parent adds its show and published episode topics');
UPDATE public.podcasts SET "Status"='draft' WHERE "Id"='bcdf0000-0000-4000-8000-000000000001';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag IN ('__topic_private','__topic_private_episode'))
 AND (SELECT usage_count=2 FROM public.hashtags WHERE tag='__topic_shared'),
 'unpublishing a parent removes its own and its episode topic uses');
UPDATE public.podcasts SET "IsPublic"=false WHERE "Id"='bcdf0000-0000-4000-8000-000000000003';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag LIKE '__topic_%'),
 'making the remaining public parent private removes every related topic');
UPDATE public.podcasts SET "IsPublic"=true WHERE "Id"='bcdf0000-0000-4000-8000-000000000003';
UPDATE public.episodes SET "PodcastId"='bcdf0000-0000-4000-8000-000000000001'
 WHERE "Id"='ccdf0000-0000-4000-8000-000000000003';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_episode_renamed')
 AND (SELECT usage_count=1 FROM public.hashtags WHERE tag='__topic_shared'),
 'moving an episode to an unpublished parent removes its public topic uses');
UPDATE public.episodes SET "PodcastId"='bcdf0000-0000-4000-8000-000000000003'
 WHERE "Id"='ccdf0000-0000-4000-8000-000000000003';
DELETE FROM public.episodes WHERE "Id"='ccdf0000-0000-4000-8000-000000000003';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_episode_renamed')
 AND (SELECT usage_count=1 FROM public.hashtags WHERE tag='__topic_shared'),
 'deleting an episode removes only its topic uses');
INSERT INTO public.hashtags(tag,usage_count,trending_score) VALUES('__topic_stale_private',100,100);
SELECT public.refresh_hashtags();
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_stale_private')
 AND EXISTS(SELECT 1 FROM public.hashtags WHERE tag='__topic_renamed' AND usage_count=1),
 'aggregate rebuild removes historical private names and retains public topics');
DELETE FROM public.podcasts WHERE "Id"='bcdf0000-0000-4000-8000-000000000003';
SELECT pg_temp.assert_true(NOT EXISTS(SELECT 1 FROM public.hashtags WHERE tag LIKE '__topic_%'),
 'deleting the last public parent removes its topic index entries');
SELECT pg_temp.assert_true((SELECT count(*)=4 FROM public.search_trends),
 'privacy hardening preserves all raw source search counters');
ROLLBACK;
