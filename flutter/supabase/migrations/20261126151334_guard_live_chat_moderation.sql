-- The sender's existing UPDATE policy lets them remove their own comment.
-- Limit that policy to moderation fields and keep pin control with the host.
create function public.guard_live_comment_update()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if current_user = 'authenticated' then
    if row(new."Id", new."RoomId", new."UserId", new."Message",
           new."MessageType", new."ReplyToId", new."CreatedAt")
       is distinct from
       row(old."Id", old."RoomId", old."UserId", old."Message",
           old."MessageType", old."ReplyToId", old."CreatedAt") then
      raise exception 'Live comment content and ownership cannot be changed'
        using errcode = '42501';
    end if;

    if new."IsPinned" is distinct from old."IsPinned" and not exists (
      select 1 from public.live_audio_rooms as room
      where room."Id" = old."RoomId" and room."HostCreatorId" = (select auth.uid())
    ) then
      raise exception 'Only the room host can pin comments' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

revoke execute on function public.guard_live_comment_update() from public, anon, authenticated;

create trigger guard_live_comment_update
before update on public.live_room_messages
for each row execute function public.guard_live_comment_update();

-- Lock the room row so simultaneous creator sessions cannot leave multiple
-- pinned comments or a room pointer that disagrees with the message flags.
create function public.set_live_comment_pin(p_room_id uuid, p_message_id uuid, p_pinned boolean)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  previous_pin uuid;
begin
  select "PinnedMessageId" into previous_pin
  from public.live_audio_rooms
  where "Id" = p_room_id and "Status" = 'live'
    and "HostCreatorId" = (select auth.uid())
  for update;

  if not found then
    raise exception 'Only the live room host can pin comments' using errcode = '42501';
  end if;

  update public.live_room_messages
  set "IsPinned" = p_pinned
  where "RoomId" = p_room_id and "Id" = p_message_id and "DeletedAt" is null;
  if not found then
    raise exception 'The comment is no longer available' using errcode = 'P0002';
  end if;

  if p_pinned then
    update public.live_room_messages
    set "IsPinned" = false
    where "RoomId" = p_room_id and "IsPinned" and "Id" <> p_message_id;
    update public.live_audio_rooms set "PinnedMessageId" = p_message_id
    where "Id" = p_room_id;
  elsif previous_pin = p_message_id then
    update public.live_audio_rooms set "PinnedMessageId" = null
    where "Id" = p_room_id;
  end if;
end;
$$;

revoke execute on function public.set_live_comment_pin(uuid, uuid, boolean) from public, anon;
grant execute on function public.set_live_comment_pin(uuid, uuid, boolean) to authenticated;

-- Soft-deleted rows are hidden by the chat SELECT policy. Give room clients
-- a separate, content-free record so they can remove the message in Realtime.
create table public.live_comment_removals (
  message_id uuid primary key references public.live_room_messages("Id") on delete cascade,
  room_id uuid not null references public.live_audio_rooms("Id") on delete cascade,
  removed_at timestamptz not null default now()
);
create index live_comment_removals_room_time_idx
  on public.live_comment_removals (room_id, removed_at desc);
alter table public.live_comment_removals enable row level security;
revoke all on public.live_comment_removals from public, anon, authenticated;
grant select on public.live_comment_removals to authenticated;
create policy live_comment_removals_read_room on public.live_comment_removals
  for select to authenticated using (
    exists (
      select 1 from public.live_audio_rooms as room
      where room."Id" = room_id and room."HostCreatorId" = (select auth.uid())
    ) or exists (
      select 1 from public.live_room_members as member
      where member."RoomId" = room_id and member."UserId" = (select auth.uid())
        and member."LeftAt" is null
    )
  );
alter publication supabase_realtime add table public.live_comment_removals;

create schema if not exists private;
grant usage on schema private to authenticated;

create function private.remove_live_comment(p_room_id uuid, p_message_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  host_id uuid;
begin
  -- Serialize with pin/unpin before taking the message row lock.
  select room."HostCreatorId" into host_id from public.live_audio_rooms as room
  where room."Id" = p_room_id for update;

  if caller is null or host_id is null or not exists (
    select 1 from public.live_room_messages as message
    where message."RoomId" = p_room_id and message."Id" = p_message_id
      and (caller = host_id or message."UserId" = caller)
  ) then
    raise exception 'Only the room host or author can remove this comment'
      using errcode = '42501';
  end if;

  update public.live_room_messages
  set "DeletedAt" = now(), "IsPinned" = false
  where "RoomId" = p_room_id and "Id" = p_message_id and "DeletedAt" is null;
  if found then
    update public.live_audio_rooms set "PinnedMessageId" = null
    where "Id" = p_room_id and "PinnedMessageId" = p_message_id;
    insert into public.live_comment_removals(message_id, room_id)
    values (p_message_id, p_room_id);
  end if;
end;
$$;
revoke execute on function private.remove_live_comment(uuid, uuid) from public, anon;
grant execute on function private.remove_live_comment(uuid, uuid) to authenticated;

create function public.remove_live_comment(p_room_id uuid, p_message_id uuid)
returns void
language sql
security invoker
set search_path = ''
as $$
  select private.remove_live_comment(p_room_id, p_message_id);
$$;
revoke execute on function public.remove_live_comment(uuid, uuid) from public, anon;
grant execute on function public.remove_live_comment(uuid, uuid) to authenticated;
