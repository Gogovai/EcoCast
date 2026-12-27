create table private.live_health_sample (
  room uuid not null references public.live_audio_rooms("Id") on delete cascade,
  member uuid not null references auth.users(id) on delete cascade,
  sampled timestamptz not null default now(),
  state text not null,
  poor boolean not null,
  mic text not null,
  retries int not null,
  primary key(room, member)
);
alter table private.live_health_sample enable row level security;
revoke all on private.live_health_sample from public, anon, authenticated;
create index live_health_age on private.live_health_sample(sampled);

create function private.report_room_health(p_id bigint,p_state text,p_poor boolean,p_mic text,p_retries int)
returns void language plpgsql security definer set search_path='' as $$
declare r uuid; u uuid := auth.uid();
begin
  if u is null or p_state is null or p_mic is null or p_retries is null
    or p_state not in ('connected','connecting','error','blocked','idle')
    or p_mic not in ('off','publishing','failed') or p_retries not between 0 and 9999
    then raise exception 'Invalid sample'; end if;
  select "Id" into r from public.live_audio_rooms x
  where x."PublicId"=p_id and x."Status"='live' and
    (x."HostCreatorId"=u or exists (select 1 from public.live_room_members m
      where m."RoomId"=x."Id" and m."UserId"=u and m."LeftAt" is null));
  if r is null then return; end if;
  insert into private.live_health_sample as h(room,member,state,poor,mic,retries)
  values(r,u,p_state,coalesce(p_poor,false),p_mic,p_retries)
  on conflict(room,member) do update set sampled=now(), state=excluded.state,
    poor=excluded.poor,mic=excluded.mic,retries=excluded.retries
    where h.sampled < now()-interval '10 seconds';
  if found and random()<0.02 then
    delete from private.live_health_sample where sampled<now()-interval '1 day';
  end if;
end $$;

create function private.admin_room_health()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if auth.uid() is null or public.has_admin_permission('admin') is not true
    then raise exception 'Forbidden' using errcode='42501'; end if;
  select coalesce(jsonb_agg(to_jsonb(s) order by s.started desc),'[]'::jsonb) into result from (
    select x."PublicId" id, left(x."Title",100) title,x."StartedAt" started,
      greatest(0,extract(epoch from now()-coalesce(x."LastHeartbeatAt",x."StartedAt"))::int) heartbeat,
      count(*) filter(where m."Role"='listener') listeners,
      count(*) filter(where m."Role" in ('speaker','co_host','moderator')) stage,
      count(h.member) samples,
      count(*) filter(where h.state='connected') connected,
      count(*) filter(where h.poor) weak,
      count(*) filter(where h.state in ('error','blocked')) errors,
      count(*) filter(where h.mic='failed') mic_errors,
      count(*) filter(where h.mic='publishing') publishing,
      coalesce(sum(h.retries),0) retries,
      max(h.state) filter(where h.member=x."HostCreatorId") host_state,
      max(h.mic) filter(where h.member=x."HostCreatorId") host_mic
    from public.live_audio_rooms x
    left join lateral (select x."Id" as "RoomId",x."HostCreatorId" as "UserId",'host'::text as "Role"
       union all
       (select distinct on ("RoomId","UserId") "RoomId","UserId","Role"::text
       from public.live_room_members where "RoomId"=x."Id" and "LeftAt" is null and "UserId"<>x."HostCreatorId"
       order by "RoomId","UserId","JoinedAt" desc)) m on m."RoomId"=x."Id"
    left join private.live_health_sample h on h.room=x."Id" and h.member=m."UserId"
      and h.sampled>now()-interval '100 seconds'
    where x."Status"='live' group by x."Id"
  ) s;
  return result;
end $$;

create function public.report_room_health(p_id bigint,p_state text,p_poor boolean,p_mic text,p_retries int)
returns void language sql security invoker set search_path='' as $$
  select private.report_room_health(p_id,p_state,p_poor,p_mic,p_retries)
$$;
create function public.admin_room_health() returns jsonb language sql stable security invoker set search_path='' as $$
  select private.admin_room_health()
$$;
revoke all on function private.report_room_health(bigint,text,boolean,text,int),public.report_room_health(bigint,text,boolean,text,int),private.admin_room_health(),public.admin_room_health() from public,anon;
grant execute on function private.report_room_health(bigint,text,boolean,text,int),public.report_room_health(bigint,text,boolean,text,int),private.admin_room_health(),public.admin_room_health() to authenticated;
create function private.clear_room_health() returns trigger language plpgsql security definer set search_path='' as $trigger$
begin
  delete from private.live_health_sample where room=new."Id";
  return new;
end $trigger$;
revoke all on function private.clear_room_health() from public,anon,authenticated;
create trigger clear_room_health after update of "Status" on public.live_audio_rooms
  for each row when (old."Status"='live' and new."Status" is distinct from 'live')
  execute function private.clear_room_health();
notify pgrst,'reload schema';
