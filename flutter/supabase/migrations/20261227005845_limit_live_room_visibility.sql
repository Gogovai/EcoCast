-- Room cards remain discoverable. Ended rooms disappear except for the
-- host and a short window for participants receiving the final status.
drop policy if exists live_rooms_select_public on public.live_audio_rooms;
create policy live_rooms_select_visible on public.live_audio_rooms
for select to authenticated using (
  "HostCreatorId" = (select auth.uid())
  or ("Status" = 'live' and not coalesce("IsLocked",false)
      and (not coalesce("FollowersOnly",false) or exists (
        select from public.user_follows f where f.follower_id = (select auth.uid())
        and f.following_id = "HostCreatorId"
      )))
  or ("Status" = 'ended' and "EndedAt" >= now() - interval '2 minutes'
      and exists (select from public.live_room_members m
        where m."RoomId" = live_audio_rooms."Id" and m."UserId" = (select auth.uid())))
);
revoke select on public.live_audio_rooms from anon;
do $$
declare cols text;
begin
  select string_agg(quote_ident(attname), ',') into cols
  from pg_attribute where attrelid='public.live_audio_rooms'::regclass and attnum>0 and not attisdropped;
  execute format('revoke select (%s) on public.live_audio_rooms from anon',cols);
end $$;
notify pgrst, 'reload schema';
-- The discovery functions run as their owner. Keep their existing ordering,
-- return types, and paging, applying the same visibility before LIMIT.
do $migration$
declare f record; prefix text; needle text; body text; changed int := 0;
begin
  for f in select oid, proname,prosrc from pg_proc
    where pronamespace='rpc_internal'::regnamespace
    and proname in ('get_live_rooms','discover_search','get_trending')
    and prosrc like '%public.live_audio_rooms%'
  loop
    prefix := case when f.proname='get_live_rooms' then 'r' else 'lr' end;
    needle := format('WHERE %s."Status" = ''live''',prefix);
    body := pg_get_functiondef(f.oid);
    if array_length(string_to_array(body,needle),1) <> 2 then
      raise exception 'Unexpected discovery query in %',f.proname;
    end if;
    execute replace(body,needle,needle || format($filter$
      AND (%1$s."HostCreatorId" = (select auth.uid()) OR (
        NOT coalesce(%1$s."IsLocked",false)
        AND (NOT coalesce(%1$s."FollowersOnly",false) OR EXISTS (
          SELECT 1 FROM public.user_follows allowed
          WHERE allowed.follower_id = (select auth.uid())
          AND allowed.following_id = %1$s."HostCreatorId"
        ))
      ))$filter$,prefix));
    changed := changed + 1;
  end loop;
  if changed <> 3 then raise exception 'Unexpected discovery function count'; end if;
end $migration$;
