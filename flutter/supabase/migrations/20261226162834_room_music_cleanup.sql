-- Discard only room-scoped temporary music. Keep recordings and ledgers.
create table private.room_music_cleanup (
  ticket uuid primary key default gen_random_uuid(),
  room_id uuid not null unique,
  queued_at timestamptz not null default now()
);
revoke all on private.room_music_cleanup from public, anon, authenticated;
alter table private.room_music_cleanup enable row level security;

create or replace function private.queue_room_music_cleanup()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  job uuid;
begin
  if new."Status" <> 'ended' or old."Status" is not distinct from new."Status" then return new; end if;
  if not exists(select 1 from storage.objects where bucket_id='audio'
       and name like new."HostCreatorId"::text||'/bg-music/'||new."PublicId"::text||'/%') then return new; end if;
  insert into private.room_music_cleanup(room_id) values (new."Id")
    on conflict(room_id) do update set queued_at=now() returning ticket into job;
  perform net.http_post(
    url := 'https://rxhtbajuimtfnjbqhfji.supabase.co/functions/v1/cleanup-room-music',
    body := jsonb_build_object('ticket',job), timeout_milliseconds := 55000);
  return new;
exception when others then
  raise warning 'Unable to schedule temporary music cleanup';
  return new;
end $$;
revoke all on function private.queue_room_music_cleanup() from public,anon,authenticated;

create trigger queue_ended_room_music after update of "Status" on public.live_audio_rooms
for each row when (new."Status"='ended') execute function private.queue_room_music_cleanup();

create or replace function public.room_music_cleanup_batch(p_ticket uuid)
returns text[] language plpgsql security definer set search_path='' as $$
declare
  prefix text;
  targets text[];
  ended_room uuid;
begin
  select r."HostCreatorId"::text||'/bg-music/'||r."PublicId"::text||'/',r."Id"
    into prefix, ended_room from private.room_music_cleanup j join public.live_audio_rooms r on j.room_id=r."Id"
    where j.ticket=p_ticket and r."Status"='ended';
  if prefix is null then return null; end if;
  targets := array(select name from storage.objects where bucket_id='audio'
    and name like prefix||'%' and substring(name from length(prefix)+1) ~ '^[0-9a-f-]{36}_[0-9]{1,9}_[0-9]{1,2}[.](mp3|wav|m4a|aac|ogg)$' limit 200);
  if cardinality(targets)=0 then
    delete from private.room_music_cleanup where ticket=p_ticket;
    update public.live_audio_rooms set "BackgroundAudioUrl"=null,"BackgroundAudioPlaying"=false
      where "Id"=ended_room and "Status"='ended'
      and "BackgroundAudioUrl" like '%/audio/'||prefix||'%';
  end if;
  return targets;
end $$;
revoke all on function public.room_music_cleanup_batch(uuid) from public,anon,authenticated;
grant execute on function public.room_music_cleanup_batch(uuid) to service_role;
