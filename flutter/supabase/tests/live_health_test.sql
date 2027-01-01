begin;
SELECT plan(3);
INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at,
                          raw_user_meta_data, aud, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000',
          'pgtap-sender@test.local', 'x', now(), '{"full_name":"pgTAP Sender"}',
          'authenticated', 'authenticated', now(), now())
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at,
                          raw_user_meta_data, aud, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000',
          'pgtap-creator@test.local', 'x', now(), '{"full_name":"pgTAP Creator"}',
          'authenticated', 'authenticated', now(), now())
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at,
                          raw_user_meta_data, aud, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000',
          'pgtap-rate@test.local', 'x', now(), '{"full_name":"pgTAP Rate"}',
          'authenticated', 'authenticated', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- Sender (authenticated gifter).
  INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000001', 'pgtap-sender@test.local', 'pgtap_sender', 'pgTAP Sender', 'listener', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- Creator (room host / gift recipient).
  INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000002', 'pgtap-creator@test.local', 'pgtap_creator', 'pgTAP Creator', 'creator', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- Dedicated sender for the rate-limit test (isolated ledger).
  INSERT INTO public.users (id, email, username, full_name, role, created_at, updated_at)
  VALUES ('aaaa0000-0000-0000-0000-000000000003', 'pgtap-rate@test.local', 'pgtap_rate', 'pgTAP Rate', 'listener', now(), now())
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.live_audio_rooms ("Id", "HostCreatorId", "Title", "Category", "Language",
      "Status", "IsRecording", "SaveAsPodcast", "ListenerCount", "ReactionCount", "GiftCount",
      "SpeakerCount", "CreatedAt", "IsLocked", "HostMicMuted", "SlowModeEnabled",
      "SlowModeSeconds", "FollowersOnly", "ChatMode", "LastHeartbeatAt", "GiftsEnabled",
      "StageRequestsEnabled", "MaxSpeakers")
  VALUES ('bbbb0000-0000-0000-0000-000000000001', 'aaaa0000-0000-0000-0000-000000000002',
          'pgTAP Room', 'talk', 'en', 'live', false, false, 0, 0, 0, 0,
          now(), false, false, false, 0, false, 'normal', now(), true, false, 5);
  INSERT INTO public.live_room_members
    ("Id","RoomId","UserId","Role","JoinedAt","IsMuted","CreatedAt","UpdatedAt")
  VALUES
    (gen_random_uuid(),'bbbb0000-0000-0000-0000-000000000001',
     'aaaa0000-0000-0000-0000-000000000003','listener',now(),false,now(),now());

insert into public.admin_permissions(user_id,tier) values('aaaa0000-0000-0000-0000-000000000002','admin');
do $test$
declare i bigint; j jsonb;
begin
select "PublicId" into strict i from public.live_audio_rooms where "Title"='pgTAP Room';
perform set_config('request.jwt.claim.sub','aaaa0000-0000-0000-0000-000000000001',true);
begin perform public.admin_room_health();raise exception 'allowed nonadmin';exception when insufficient_privilege then null;end;
perform public.report_room_health(i,'connected',false,'off',0);
if exists(select from private.live_health_sample where room='bbbb0000-0000-0000-0000-000000000001') then raise exception 'outsider';end if;
perform set_config('request.jwt.claim.sub','aaaa0000-0000-0000-0000-000000000002',true);
perform public.report_room_health(i,'connected',false,'publishing',0);
if not exists(select from public.live_room_presence
  where "RoomId"='bbbb0000-0000-0000-0000-000000000001'
    and "UserId"='aaaa0000-0000-0000-0000-000000000002'
    and "Status"='online' and "LastSeen">now()-interval '1 minute')
then raise exception 'host presence heartbeat missing'; end if;
perform public.report_room_health(i,'error',true,'failed',2);
if not exists(select from public.live_room_presence
  where "RoomId"='bbbb0000-0000-0000-0000-000000000001'
    and "UserId"='aaaa0000-0000-0000-0000-000000000002'
    and "Status"='offline')
then raise exception 'failed host transport not marked offline'; end if;
perform set_config('request.jwt.claim.sub','aaaa0000-0000-0000-0000-000000000003',true);
perform public.report_room_health(i,'connected',false,'off',0);
if not exists(select from public.live_room_presence
  where "RoomId"='bbbb0000-0000-0000-0000-000000000001'
    and "UserId"='aaaa0000-0000-0000-0000-000000000003'
    and "Status"='online' and "LastSeen">now()-interval '1 minute')
then raise exception 'listener presence heartbeat missing'; end if;
perform set_config('request.jwt.claim.sub','aaaa0000-0000-0000-0000-000000000002',true);
select value into j from jsonb_array_elements(public.admin_room_health()) where value->>'id'=i::text;
if j->>'host_mic' is distinct from 'publishing' then raise exception 'bad host %',j; end if;
update public.live_audio_rooms set "Status"='ended' where "PublicId"=i;
if exists(select from private.live_health_sample where room='bbbb0000-0000-0000-0000-000000000001') then raise exception 'live snapshot cleanup';end if;
if not exists(select from private.live_health_sample_history where room='bbbb0000-0000-0000-0000-000000000001') then raise exception 'historical health sample was not retained';end if;
raise notice 'Health checks passed';
end $test$;
SELECT ok(not has_table_privilege('authenticated','private.live_health_sample','select'), 'Device reports are private');
SELECT ok(not has_function_privilege('anon','public.admin_room_health()','execute'), 'Anonymous dashboard access denied');
SELECT ok(not has_table_privilege('authenticated','private.live_health_sample_history','select'), 'Historical health snapshots are not directly readable by clients');
select * from finish();
rollback;
