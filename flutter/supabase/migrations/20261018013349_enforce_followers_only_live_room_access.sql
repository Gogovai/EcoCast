CREATE OR REPLACE FUNCTION public.join_live_room(p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%rowtype;
  v_role text := 'listener';
  v_listener_count integer;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  if exists (
    select 1 from public.live_room_bans
    where room_id = p_room_id and user_id = v_uid
  ) then
    raise exception 'You are banned from this room';
  end if;

  select * into v_room
  from public.live_audio_rooms
  where "Id" = p_room_id;

  if v_room."Id" is null then raise exception 'Room not found'; end if;
  if v_room."Status" <> 'live' then raise exception 'This live room is no longer active'; end if;
  if v_room."IsLocked" and v_room."HostCreatorId" <> v_uid then
    raise exception 'This room is locked';
  end if;

  -- Enforce follower-only access server-side; callers cannot spoof a viewer ID.
  if v_room."FollowersOnly"
     and v_room."HostCreatorId" <> v_uid
     and not exists (
       select 1
       from public.user_follows f
       where f.follower_id = v_uid
         and f.following_id = v_room."HostCreatorId"
     ) then
    raise exception 'This room is for followers only';
  end if;
  if v_room."HostCreatorId" = v_uid then v_role := 'host'; end if;

  update public.live_room_members
  set "LeftAt" = now(), "UpdatedAt" = now()
  where "RoomId" = p_room_id and "UserId" = v_uid and "LeftAt" is null;

  insert into public.live_room_presence
    ("RoomId", "UserId", "Status", "Role", "JoinedAt", "LastSeen")
  values (p_room_id, v_uid, 'online', v_role, now(), now())
  on conflict ("RoomId", "UserId") do update set
    "Status" = 'online', "Role" = excluded."Role", "LastSeen" = now();

  insert into public.live_room_members
    ("Id", "RoomId", "UserId", "Role", "JoinedAt", "IsMuted", "CreatedAt", "UpdatedAt")
  values (gen_random_uuid(), p_room_id, v_uid, v_role, now(), false, now(), now());

  select count(*)::integer into v_listener_count
  from public.live_room_presence
  where "RoomId" = p_room_id and "Status" = 'online' and "Role" = 'listener';

  update public.live_audio_rooms
  set "ListenerCount" = v_listener_count, "UpdatedAt" = now()
  where "Id" = p_room_id;

  insert into public.live_room_analytics ("RoomId", "CurrentListeners", "PeakListeners")
  values (p_room_id, v_listener_count, v_listener_count)
  on conflict ("RoomId") do update set
    "CurrentListeners" = excluded."CurrentListeners",
    "PeakListeners" = greatest(public.live_room_analytics."PeakListeners", excluded."PeakListeners"),
    "UpdatedAt" = now();

  if v_role = 'listener' and length(v_room."GreetingMessage") > 0 then
    insert into public.live_room_messages
      ("Id", "RoomId", "UserId", "Message", "MessageType", "CreatedAt", "UpdatedAt")
    values
      (gen_random_uuid(), p_room_id, v_room."HostCreatorId", v_room."GreetingMessage", 'system', now(), now());
  end if;

  return jsonb_build_object('ok', true, 'room_id', p_room_id, 'role', v_role);
end;
$function$;