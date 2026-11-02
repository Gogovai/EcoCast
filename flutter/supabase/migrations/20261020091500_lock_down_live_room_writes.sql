-- Close direct-write paths that let any authenticated user bypass the
-- host-authorized live-room RPCs.
--
-- The client joins/leaves/requests through SECURITY DEFINER RPCs
-- (join_live_room, leave_live_room, request_to_speak, start_live_room,
-- send_live_message, ...). The permissive INSERT/UPDATE policies below were
-- leftovers from the first schema and allowed a user to add themselves to
-- live_room_members with Role='speaker'/'co_host', edit IsForceMuted, or
-- spam the speaker queue and chat without any room checks.

-- ── live_room_members ───────────────────────────────────────────────────
drop policy if exists members_insert_own on public.live_room_members;

drop policy if exists members_update_host_or_own on public.live_room_members;

drop policy if exists members_delete_host_or_own on public.live_room_members;

create policy members_update_host
  on public.live_room_members
  for update
  to authenticated
  using (
    exists (
      select 1 from public.live_audio_rooms r
      where r."Id" = live_room_members."RoomId"
        and r."HostCreatorId" = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.live_audio_rooms r
      where r."Id" = live_room_members."RoomId"
        and r."HostCreatorId" = auth.uid()
    )
  );

create policy members_delete_host
  on public.live_room_members
  for delete
  to authenticated
  using (
    exists (
      select 1 from public.live_audio_rooms r
      where r."Id" = live_room_members."RoomId"
        and r."HostCreatorId" = auth.uid()
    )
  );

revoke insert on public.live_room_members from anon, authenticated;

-- ── live_room_messages ──────────────────────────────────────────────────
-- Sending goes through send_live_message (bans, slow mode, membership,
-- live-status and length checks). Keep SELECT/UPDATE for history and host
-- moderation, but remove the direct INSERT path.
drop policy if exists messages_insert_own on public.live_room_messages;

revoke insert on public.live_room_messages from anon, authenticated;

-- ── live_speaker_requests ───────────────────────────────────────────────
-- request_to_speak enforces stage switches, locks, bans, membership and the
-- speaker limit; approve/reject enforce host ownership.
drop policy if exists speaker_requests_insert_own on public.live_speaker_requests;

revoke insert on public.live_speaker_requests from anon, authenticated;

-- ── live_audio_rooms ────────────────────────────────────────────────────
-- start_live_room creates the room, host membership and analytics row.
-- A direct INSERT skipped those side effects and the creator gate.
drop policy if exists live_rooms_insert_own on public.live_audio_rooms;

revoke insert on public.live_audio_rooms from anon, authenticated;

-- ── iap_receipts ────────────────────────────────────────────────────────
-- Receipt lifecycle must be server-owned. The old UPDATE policy matched every
-- row, and the INSERT policy trusted any client-supplied status.
drop policy if exists "System can update receipts" on public.iap_receipts;

revoke insert, update, delete on public.iap_receipts from anon, authenticated;

-- ── ad_impressions ──────────────────────────────────────────────────────
-- Impressions may only be attributed to the caller and to a real ad.
drop policy if exists "Ad impressions insert" on public.ad_impressions;

create policy "Ad impressions insert own"
  on public.ad_impressions
  for insert
  to authenticated
  with check (
    user_id = auth.uid()
    and exists (select 1 from public.ads a where a.id = ad_impressions.ad_id)
  );

-- ── creator_applications ────────────────────────────────────────────────
-- Users may create/edit their own application, but they may not approve
-- themselves, forge reviewer fields, or record a review outcome.
create or replace function public.prevent_creator_application_self_review()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  trusted boolean;
begin
  trusted := coalesce(auth.role() = 'service_role', false)
    or current_user in ('postgres', 'service_role', 'supabase_admin')
    or coalesce(public.is_admin(auth.uid()), false);

  if trusted then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.user_id is distinct from auth.uid()
       or new.status not in ('draft', 'submitted')
       or new.verification_status not in ('pending', 'submitted')
       or new.reviewed_by is not null
       or new.verification_reviewed_by is not null
       or new.reviewed_at is not null
       or new.verification_reviewed_at is not null
       or new.rejection_reason is not null then
      raise exception 'Creator applications may only be created as draft or submitted.';
    end if;
  else
    if new.user_id is distinct from old.user_id then
      raise exception 'Creator application ownership cannot change.';
    end if;
    if new.status is distinct from old.status
       and new.status not in ('draft', 'submitted') then
      raise exception 'Only administrators can review creator applications.';
    end if;
    if new.verification_status is distinct from old.verification_status
       and new.verification_status not in ('pending', 'submitted') then
      raise exception 'Only administrators can review creator verification.';
    end if;
    if new.reviewed_by is distinct from old.reviewed_by
       or new.verification_reviewed_by is distinct from old.verification_reviewed_by
       or new.reviewed_at is distinct from old.reviewed_at
       or new.verification_reviewed_at is distinct from old.verification_reviewed_at
       or new.rejection_reason is distinct from old.rejection_reason then
      raise exception 'Only administrators can record creator application review details.';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists prevent_creator_application_self_review
  on public.creator_applications;

create trigger prevent_creator_application_self_review
  before insert or update on public.creator_applications
  for each row execute function public.prevent_creator_application_self_review();