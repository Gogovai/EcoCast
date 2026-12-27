-- Host-only private media reads. The public wrapper uses the caller's identity.
create or replace function private.my_live_room_media(p_room bigint default null)
returns setof public.live_audio_rooms
language sql stable security definer set search_path = ''
as $$
  select r.* from public.live_audio_rooms r
  where r."HostCreatorId" = (select auth.uid())
    and (p_room is null or r."PublicId" = p_room)
$$;
revoke all on function private.my_live_room_media(bigint) from public, anon, authenticated;
grant execute on function private.my_live_room_media(bigint) to authenticated;

create or replace function public.my_live_room_media(p_room bigint default null)
returns setof public.live_audio_rooms
language sql stable security invoker set search_path = ''
as $$ select * from private.my_live_room_media(p_room) $$;
revoke all on function public.my_live_room_media(bigint) from public, anon, authenticated;
grant execute on function public.my_live_room_media(bigint) to authenticated;
notify pgrst, 'reload schema';
