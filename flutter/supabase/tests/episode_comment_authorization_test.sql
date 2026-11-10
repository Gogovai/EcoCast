BEGIN;
CREATE FUNCTION pg_temp.assert_true(value boolean, description text)
RETURNS void LANGUAGE plpgsql AS $$ BEGIN
 IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %',description; END IF;
 RAISE NOTICE 'PASS: %',description;
END $$;
INSERT INTO public.podcasts("Id","CreatorId") VALUES
 ('beef0000-0000-4000-8000-000000000001','aeef0000-0000-4000-8000-000000000001');
INSERT INTO public.episodes("Id","PublicId","PodcastId","CreatorId","Title") VALUES
 ('ceef0000-0000-4000-8000-000000000001',11,'beef0000-0000-4000-8000-000000000001','aeef0000-0000-4000-8000-000000000001','Owned podcast episode'),
 ('ceef0000-0000-4000-8000-000000000002',12,NULL,'aeef0000-0000-4000-8000-000000000001','Owned standalone episode'),
 ('ceef0000-0000-4000-8000-000000000003',13,NULL,'aeef0000-0000-4000-8000-000000000002','Other creator episode'),
 ('ceef0000-0000-4000-8000-000000000004',14,'beef0000-0000-4000-8000-000000000001','aeef0000-0000-4000-8000-000000000002','Explicit different owner');
INSERT INTO public.profiles VALUES
 ('aeef0000-0000-4000-8000-000000000003','Public listener','https://example.invalid/avatar.png');
INSERT INTO public.comments(id,episode_id,user_id,body,created_at) VALUES
 (1,'ceef0000-0000-4000-8000-000000000001','aeef0000-0000-4000-8000-000000000003','Podcast comment',now()-interval '1 hour'),
 (2,'ceef0000-0000-4000-8000-000000000002','aeef0000-0000-4000-8000-000000000003','Standalone comment',now()),
 (3,'ceef0000-0000-4000-8000-000000000003','aeef0000-0000-4000-8000-000000000003','Private other creator comment',now()),
 (4,'ceef0000-0000-4000-8000-000000000004','aeef0000-0000-4000-8000-000000000003','Explicit episode owner comment',now());
SELECT pg_temp.assert_true(NOT has_function_privilege('anon','public.get_creator_comments(integer)','EXECUTE'),'anonymous creator comment reads denied');
SELECT pg_temp.assert_true(NOT has_function_privilege('anon','public.delete_episode_comment(bigint)','EXECUTE'),'anonymous episode moderation denied');
SELECT set_config('request.jwt.claims','{"sub":"aeef0000-0000-4000-8000-000000000001","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(jsonb_array_length(public.get_creator_comments())=2,'creator sees own podcast and standalone comments only');
SELECT pg_temp.assert_true(public.get_creator_comments()->0->>'body'='Standalone comment','newest standalone comment appears first');
SELECT pg_temp.assert_true(public.get_creator_comments()->0->>'author_name'='Public listener','public profile resolves listener name without users access');
SELECT pg_temp.assert_true(jsonb_array_length(public.get_creator_comments(1))=1,'limit applies before aggregation');
SELECT pg_temp.assert_true(jsonb_array_length(public.get_creator_comments(0))=1,'zero limit remains bounded to one');
SELECT pg_temp.assert_true(NOT public.delete_episode_comment(3),'creator cannot delete another creator standalone comment');
SELECT pg_temp.assert_true(NOT public.delete_episode_comment(4),'podcast association cannot override explicit episode owner');
SELECT pg_temp.assert_true(public.delete_episode_comment(2),'creator can delete own standalone episode comment');
SELECT pg_temp.assert_true(NOT public.delete_episode_comment(2),'repeated delete returns false instead of false success');
SELECT pg_temp.assert_true(public.delete_episode_comment(1),'creator can delete own podcast episode comment');
RESET ROLE;
INSERT INTO public.comments(id,episode_id,user_id,body,created_at)
 SELECT 100+n,'ceef0000-0000-4000-8000-000000000002','aeef0000-0000-4000-8000-000000000004',
 'No public profile',now()+n*interval '1 second' FROM generate_series(1,120) n;
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(jsonb_array_length(public.get_creator_comments(10000))=100,'large requested limit is capped at one hundred');
SELECT pg_temp.assert_true(jsonb_array_length(public.get_creator_comments(NULL))=50,'null limit uses the default bound');
SELECT pg_temp.assert_true(public.get_creator_comments(1)->0->>'author_name'='Listener','missing public profile keeps the comment visible');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
DO $$ BEGIN
 PERFORM public.get_creator_comments();
 RAISE EXCEPTION 'FAIL: missing identity accepted by read';
EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS: missing identity denied by read'; END $$;
DO $$ BEGIN
 PERFORM public.delete_episode_comment(3);
 RAISE EXCEPTION 'FAIL: missing identity accepted by delete';
EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS: missing identity denied by delete'; END $$;
RESET ROLE;
SELECT pg_temp.assert_true((SELECT count(*)=2 FROM public.comments WHERE id IN(3,4)),'denied moderation leaves other creators comments unchanged');
ROLLBACK;
