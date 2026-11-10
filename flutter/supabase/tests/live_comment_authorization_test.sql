-- Run only in a local/test database after the pending moderation migration.
BEGIN;
CREATE FUNCTION pg_temp.assert_true(value boolean, description text)
RETURNS void LANGUAGE plpgsql AS $$ BEGIN
 IF value IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %',description; END IF;
 RAISE NOTICE 'PASS: %',description;
END $$;
INSERT INTO public.live_audio_rooms("Id","HostCreatorId") VALUES
 ('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000001'),
 ('bcde0000-0000-4000-8000-000000000002','acde0000-0000-4000-8000-000000000004');
INSERT INTO public.live_room_members("RoomId","UserId","Role","LeftAt") VALUES
 ('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000001','host',NULL),
 ('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000002','moderator',NULL),
 ('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000003','listener',NULL),
 ('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000004','moderator',now());
INSERT INTO public.live_room_messages("Id","RoomId","UserId","Message","CreatedAt") VALUES
 ('dcde0000-0000-4000-8000-000000000001','bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000003','First comment',now()-interval '1 hour'),
 ('dcde0000-0000-4000-8000-000000000002','bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000003','Second comment',now()-interval '1 hour'),
 ('dcde0000-0000-4000-8000-000000000003','bcde0000-0000-4000-8000-000000000002','acde0000-0000-4000-8000-000000000004','Other room',now()-interval '1 hour');
SELECT pg_temp.assert_true(NOT has_function_privilege('anon','public.moderate_live_message(uuid,uuid,text)','EXECUTE'),'anonymous moderation RPC denied');
SELECT pg_temp.assert_true(NOT has_function_privilege('anon','public.set_live_comment_mute(uuid,uuid,boolean)','EXECUTE'),'anonymous mute RPC denied');
SELECT pg_temp.assert_true(NOT has_function_privilege('anon','public.send_live_message(uuid,text,text,uuid)','EXECUTE'),'anonymous send RPC denied');
SELECT pg_temp.assert_true(NOT has_table_privilege('authenticated','public.live_room_messages','INSERT,UPDATE,DELETE'),'direct message mutation grants revoked');
SELECT pg_temp.assert_true(NOT has_column_privilege('authenticated','public.live_room_messages','MessageType','INSERT,UPDATE'),'explicit column grants revoked');

SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000003","role":"authenticated","user_metadata":{"role":"host"}}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000001','pin')->>'reason'='not_allowed','viewer metadata cannot pin');
SELECT pg_temp.assert_true(public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000003','delete')->>'reason'='comment_not_found','cross-room message IDs rejected');
SELECT pg_temp.assert_true(public.set_live_comment_mute('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000002',true)->>'reason'='not_allowed','viewer cannot mute a moderator');
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','forged event','deleted')->>'reason'='invalid_message_type','caller cannot forge deletion/system events');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000004","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000001','pin')->>'reason'='not_allowed','departed moderator cannot pin');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000002","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true((public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000001','pin')->>'ok')::boolean,'active moderator can pin');
SELECT pg_temp.assert_true((public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000002','pin')->>'ok')::boolean,'active moderator can replace pin');
SELECT pg_temp.assert_true((SELECT count(*)=1 FROM public.live_room_messages WHERE "IsPinned"),'one pinned comment remains');
SELECT pg_temp.assert_true((SELECT "PinnedMessageId"='dcde0000-0000-4000-8000-000000000002'::uuid FROM public.live_audio_rooms WHERE "Id"='bcde0000-0000-4000-8000-000000000001'),'room pointer matches replacement pin');
SELECT pg_temp.assert_true((public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000001','unpin')->>'ok')::boolean,'stale unpin remains safe');
SELECT pg_temp.assert_true((SELECT "PinnedMessageId"='dcde0000-0000-4000-8000-000000000002'::uuid FROM public.live_audio_rooms WHERE "Id"='bcde0000-0000-4000-8000-000000000001'),'unpinning older message preserves current pin');
SELECT pg_temp.assert_true((public.set_live_comment_mute('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000003',true)->>'ok')::boolean,'moderator can mute listener');
SELECT pg_temp.assert_true(public.set_live_comment_mute('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000001',true)->>'reason'='not_allowed','moderator cannot mute host');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000003","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','muted comment')->>'reason'='muted','muted listener cannot send');
SELECT pg_temp.assert_true((public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000002','delete')->>'ok')::boolean,'active sender can delete own pinned comment');
SELECT pg_temp.assert_true((SELECT "DeletedAt" IS NOT NULL AND "Message"='' AND "MessageType"='deleted' AND NOT "IsPinned" AND "ReplyToId" IS NULL FROM public.live_room_messages WHERE "Id"='dcde0000-0000-4000-8000-000000000002'),'deleted row remains visible only as scrubbed tombstone');
SELECT pg_temp.assert_true((SELECT "PinnedMessageId" IS NULL FROM public.live_audio_rooms WHERE "Id"='bcde0000-0000-4000-8000-000000000001'),'deleting pinned comment clears room pin');
RESET ROLE;
UPDATE public.live_room_bans SET reason='banned' WHERE user_id='acde0000-0000-4000-8000-000000000003';
SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000002","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.set_live_comment_mute('bcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000003',false);
SELECT pg_temp.assert_true((SELECT reason='banned' FROM public.live_room_bans WHERE user_id='acde0000-0000-4000-8000-000000000003'),'unmute cannot remove a room ban');
RESET ROLE;
UPDATE public.live_room_bans SET reason=NULL WHERE user_id='acde0000-0000-4000-8000-000000000003';
SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000003","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','null reason ban')->>'reason'='banned','null-reason bans still block sends');
RESET ROLE;
DELETE FROM public.live_room_bans;
UPDATE public.live_audio_rooms SET "ChatMode"='subscribersOnly' WHERE "Id"='bcde0000-0000-4000-8000-000000000001';
INSERT INTO public.fan_club_tiers(id,creator_id) VALUES('fcde0000-0000-4000-8000-000000000001','acde0000-0000-4000-8000-000000000001');
INSERT INTO public.fan_club_members(user_id,tier_id,status,expires_at) VALUES('acde0000-0000-4000-8000-000000000003','fcde0000-0000-4000-8000-000000000001','active',now()-interval '1 day');
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','expired member')->>'reason'='subscribers_only','expired fan-club membership cannot send');
RESET ROLE;
UPDATE public.fan_club_members SET expires_at=now()+interval '1 day';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true((public.send_live_message('bcde0000-0000-4000-8000-000000000001','active member')->>'message_id') IS NOT NULL,'active membership can send and receives persisted ID');
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','deleted reply','chat','dcde0000-0000-4000-8000-000000000002')->>'reason'='reply_cross_room','deleted comment cannot receive replies');
RESET ROLE;
UPDATE public.live_audio_rooms SET "SlowModeEnabled"=true WHERE "Id"='bcde0000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT public.moderate_live_message('bcde0000-0000-4000-8000-000000000001',"Id",'delete') FROM public.live_room_messages WHERE "Message"='active member';
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','repeat after delete')->>'reason'='slow_mode','deleting own message cannot bypass slow mode');
RESET ROLE;

-- Membership, following and staff gates use persisted membership roles,
-- including speakers; JWT metadata cannot promote a listener.
UPDATE public.live_audio_rooms SET "SlowModeEnabled"=false,"ChatMode"='normal',"FollowersOnly"=true
 WHERE "Id"='bcde0000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','not following')->>'reason'='followers_only','listener must follow the host in followers-only chat');
RESET ROLE;
INSERT INTO public.user_follows VALUES('acde0000-0000-4000-8000-000000000003','acde0000-0000-4000-8000-000000000001');
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true((public.send_live_message('bcde0000-0000-4000-8000-000000000001','following')->>'ok')::boolean,'active follower can send');
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','cross-room reply','chat','dcde0000-0000-4000-8000-000000000003')->>'reason'='reply_cross_room','reply cannot target another room');
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001',repeat('x',2001))->>'reason'='message_too_long','oversized comment is rejected before persistence');
RESET ROLE;
UPDATE public.live_room_members SET "LeftAt"=now()
 WHERE "RoomId"='bcde0000-0000-4000-8000-000000000001' AND "UserId"='acde0000-0000-4000-8000-000000000003';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','left room')->>'reason'='not_member','departed follower cannot send');
SELECT pg_temp.assert_true(public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000001','delete')->>'reason'='not_allowed','departed sender cannot moderate the room');
RESET ROLE;
UPDATE public.live_room_members SET "LeftAt"=NULL,"Role"='speaker'
 WHERE "RoomId"='bcde0000-0000-4000-8000-000000000001' AND "UserId"='acde0000-0000-4000-8000-000000000003';
UPDATE public.live_audio_rooms SET "ChatMode"='muted' WHERE "Id"='bcde0000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','speaker in muted chat')->>'reason'='chat_muted','speaker cannot bypass host-muted chat');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000001","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true((public.send_live_message('bcde0000-0000-4000-8000-000000000001','host announcement')->>'ok')::boolean,'host can announce while chat is muted');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"acde0000-0000-4000-8000-000000000002","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true((public.send_live_message('bcde0000-0000-4000-8000-000000000001','moderator announcement')->>'ok')::boolean,'moderator can announce while chat is muted');
RESET ROLE;
UPDATE public.live_audio_rooms SET "Status"='ended' WHERE "Id"='bcde0000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true(public.send_live_message('bcde0000-0000-4000-8000-000000000001','after broadcast')->>'reason'='not_live','ended broadcasts reject new comments even for staff');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"anon"}',true);
SELECT pg_temp.assert_true(public.moderate_live_message('bcde0000-0000-4000-8000-000000000001','dcde0000-0000-4000-8000-000000000001','delete')->>'reason'='not_authenticated','missing identity rejected even with execute privilege');
ROLLBACK;
