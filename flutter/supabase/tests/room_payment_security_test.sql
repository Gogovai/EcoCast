BEGIN;
SET LOCAL search_path = public, extensions, pg_catalog;
SET LOCAL plpgsql.check_asserts = on;
SELECT plan(1);

-- Only generated fixture identities and wallets participate. An assertion
-- failure aborts the transaction, including when run via the management CLI.
DO $test$
DECLARE
  host_id uuid := gen_random_uuid();
  listener_id uuid := gen_random_uuid();
  room_id uuid := gen_random_uuid();
  public_room_id bigint;
  tier uuid;
  membership uuid;
  target text;
  client_role text;
  privilege text;
BEGIN
  FOREACH target IN ARRAY ARRAY['fan_club_members','super_chats','live_room_reactions',
                                 'wallet_transactions','platform_revenue'] LOOP
    FOREACH client_role IN ARRAY ARRAY['anon','authenticated'] LOOP
      FOREACH privilege IN ARRAY ARRAY['INSERT','UPDATE','DELETE','TRUNCATE'] LOOP
        ASSERT NOT has_table_privilege(client_role, 'public.' || target, privilege),
          format('%s still has %s on %s', client_role, privilege, target);
      END LOOP;
    END LOOP;
  END LOOP;
  ASSERT NOT has_column_privilege('authenticated','public.fan_club_tiers','member_count','UPDATE');
  ASSERT has_column_privilege('authenticated','public.fan_club_tiers','name','UPDATE');
  ASSERT has_column_privilege('authenticated','public.live_room_messages','IsPinned','UPDATE');
  ASSERT NOT has_column_privilege('authenticated','public.live_room_messages','UserId','UPDATE');

  INSERT INTO auth.users(id,email,aud,role,created_at,updated_at)
    SELECT id,id::text || '@example.invalid','authenticated','authenticated',now(),now()
    FROM unnest(ARRAY[host_id,listener_id]) AS fixture(id);
  INSERT INTO public.users(id,email)
    SELECT id,id::text || '@example.invalid' FROM unnest(ARRAY[host_id,listener_id]) AS fixture(id)
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.live_audio_rooms ("Id","HostCreatorId","Title","Category","Language","Status",
    "IsRecording","SaveAsPodcast","ChatMode")
    VALUES (room_id,host_id,'Security test fixture','talk','en','live',false,false,'subscribersOnly')
    RETURNING "PublicId" INTO public_room_id;
  INSERT INTO public.fan_club_tiers(creator_id,name,price_coins_monthly)
    VALUES(host_id,'Fixture membership',10) RETURNING id INTO tier;
  PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',listener_id,'role','authenticated')::text,true);
  PERFORM public.ensure_wallet();
  UPDATE public.coins SET "Balance"=100 WHERE "UserId"=listener_id;
  ASSERT public.send_super_chat(public_room_id,'fixture',5)->>'reason'='not_member';
  INSERT INTO public.live_room_members("Id","RoomId","UserId","Role","JoinedAt","IsMuted","CreatedAt")
    VALUES(gen_random_uuid(),room_id,listener_id,'listener',now(),false,now());
  ASSERT public.send_super_chat(public_room_id,'fixture',5)->>'reason'='subscribers_only';
  ASSERT (SELECT "Balance"=100 FROM public.coins WHERE "UserId"=listener_id);
  ASSERT public.join_fan_club(tier)->>'ok'='true';
  ASSERT public.join_fan_club(tier)->>'already_member'='true';
  ASSERT (SELECT "Balance"=90 FROM public.coins WHERE "UserId"=listener_id);
  ASSERT (SELECT member_count=1 FROM public.fan_club_tiers WHERE id=tier);
  ASSERT public.send_live_message(room_id,'fixture','chat',NULL)->>'ok'='true';
  ASSERT public.send_super_chat(public_room_id,'fixture',5)->>'ok'='true';
  ASSERT (SELECT "Balance"=85 FROM public.coins WHERE "UserId"=listener_id);
  ASSERT (SELECT count(*)=2 FROM public.wallet_transactions w JOIN public.platform_revenue p
    ON p."TransactionId"=w."Id" WHERE w."ActorId"=listener_id);
  UPDATE public.live_audio_rooms SET "ChatMode"='slow', "SlowModeSeconds"=30 WHERE "Id"=room_id;
  ASSERT public.send_super_chat(public_room_id,'fixture',5)->>'reason'='slow_mode';
  ASSERT public.send_live_message(room_id,'fixture','chat',NULL)->>'reason'='slow_mode';
  UPDATE public.live_audio_rooms SET "ChatMode"='muted' WHERE "Id"=room_id;
  ASSERT public.send_super_chat(public_room_id,'fixture',5)->>'reason'='chat_muted';
  UPDATE public.live_audio_rooms SET "ChatMode"='subscribersOnly' WHERE "Id"=room_id;
  ASSERT public.send_live_reaction(room_id,'heart')->>'ok'='true';
  UPDATE public.fan_club_members SET expires_at=now()-interval '1 minute'
    WHERE user_id=listener_id AND tier_id=tier;
  ASSERT public.send_super_chat(public_room_id,'fixture',5)->>'reason'='subscribers_only';
  ASSERT public.join_fan_club(tier)->>'ok'='true';
  ASSERT (SELECT "Balance"=75 FROM public.coins WHERE "UserId"=listener_id);
  ASSERT (SELECT member_count=1 FROM public.fan_club_tiers WHERE id=tier);
  SELECT id INTO STRICT membership FROM public.fan_club_members WHERE user_id=listener_id AND tier_id=tier;
  ASSERT public.cancel_fan_club_membership(membership)->>'ok'='true';
  ASSERT public.cancel_fan_club_membership(membership)->>'already_cancelled'='true';
  ASSERT (SELECT member_count=0 FROM public.fan_club_tiers WHERE id=tier);
  ASSERT public.send_super_chat(public_room_id,'fixture',5)->>'reason'='subscribers_only';
END
$test$;
SELECT pass('room payment, moderation, client grants and membership lifecycle');
SELECT * FROM finish();
ROLLBACK;
