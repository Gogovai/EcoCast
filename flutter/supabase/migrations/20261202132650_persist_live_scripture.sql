create table public.live_room_scriptures (
  room_id bigint primary key references public.live_audio_rooms ("PublicId") on delete cascade,
  passage jsonb check (passage is null or (jsonb_typeof(passage) = 'object' and octet_length(passage::text) <= 65536))
);
alter table public.live_room_scriptures enable row level security;
revoke all on public.live_room_scriptures from public, anon, authenticated;
grant select, insert, update on public.live_room_scriptures to authenticated;
create policy room_members_read_scripture on public.live_room_scriptures for select to authenticated using (
  exists (select 1 from public.live_audio_rooms r where r."PublicId" = room_id and r."Status" = 'live' and
    (r."HostCreatorId" = (select auth.uid()) or exists (select 1 from public.live_room_members m
      where m."RoomId" = r."Id" and m."UserId" = (select auth.uid()) and m."LeftAt" is null)))
);
create policy host_inserts_scripture on public.live_room_scriptures for insert to authenticated with check (
  exists (select 1 from public.live_audio_rooms r where r."PublicId" = room_id and r."Status" = 'live' and r."HostCreatorId" = (select auth.uid()))
);
create policy host_updates_scripture on public.live_room_scriptures for update to authenticated using (
  exists (select 1 from public.live_audio_rooms r where r."PublicId" = room_id and r."Status" = 'live' and r."HostCreatorId" = (select auth.uid()))
);
alter publication supabase_realtime add table public.live_room_scriptures;

