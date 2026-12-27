-- Run with a seeded ended recording. Roll back without changing room data.
begin;
do $$
declare host uuid; rid bigint; n integer;
begin
  select "HostCreatorId","PublicId" into strict host,rid from public.live_audio_rooms where "Status"='ended' and "RecordingMetadata" is not null limit 1;
  if has_column_privilege('authenticated','public.live_audio_rooms','RecordingMetadata','SELECT') or has_column_privilege('authenticated','public.live_audio_rooms','BackgroundAudioUrl','SELECT') or has_column_privilege('anon','public.live_audio_rooms','Title','SELECT') or has_function_privilege('anon','public.my_live_room_media(bigint)','execute') then raise exception 'media grants'; end if;
  perform set_config('request.jwt.claim.sub',host::text,true);
  set local role authenticated;
  select count("Id") into n from public.live_audio_rooms where "PublicId"=rid;
  if n<>1 then raise exception 'host history'; end if;
  select count(*) into n from public.my_live_room_media(rid);
  if n<>1 then raise exception 'host media'; end if;
  perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
  select count("Id") into n from public.live_audio_rooms where "PublicId"=rid;
  if n<>0 then raise exception 'listener history'; end if;
  select count(*) into n from public.my_live_room_media(rid);
  if n<>0 then raise exception 'listener media'; end if;
  reset role;
end $$;
set local role authenticated;
select count(*) from public.get_live_rooms();
select public.get_trending(1) is not null as trending_ok, public.discover_search('EcoCast',1) is not null as search_ok;
reset role;
rollback;
