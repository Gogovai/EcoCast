-- Exact SQL captured from the migration recorded in production Supabase.
-- Canonical version: 20261105142204; recorded name: live_stage_invitations_acceptance_flow.
create table if not exists public.live_stage_invitations (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.live_audio_rooms("Id") on delete cascade,
  inviter_id uuid not null references auth.users(id) on delete cascade,
  invitee_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','declined','expired')),
  expires_at timestamptz not null default (now() + interval '90 seconds'),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint live_stage_invitation_not_self check (inviter_id <> invitee_id)
);
create index if not exists live_stage_invitation_inbox_idx
  on public.live_stage_invitations(invitee_id, status, expires_at desc);
create index if not exists live_stage_invitation_room_idx
  on public.live_stage_invitations(room_id, created_at desc);
alter table public.live_stage_invitations enable row level security;
drop policy if exists "Invitees read their stage invitations" on public.live_stage_invitations;
create policy "Invitees read their stage invitations"
  on public.live_stage_invitations for select to authenticated
  using (invitee_id = (select auth.uid()));
revoke all on public.live_stage_invitations from anon, authenticated;
grant select on public.live_stage_invitations to authenticated;

create or replace function public.create_stage_invitation(p_room_id uuid, p_user_id uuid)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid uuid := auth.uid();
  v_room public.live_audio_rooms%rowtype;
  v_invitation_id uuid;
  v_notification_id bigint;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'reason','not_authenticated'); end if;
  if p_user_id is null or p_user_id = v_uid then
    return jsonb_build_object('ok',false,'reason','invalid_invitee');
  end if;
  select * into v_room from public.live_audio_rooms where "Id" = p_room_id for update;
  if v_room."Id" is null or v_room."HostCreatorId" <> v_uid then
    return jsonb_build_object('ok',false,'reason','not_authorized');
  end if;
  if lower(coalesce(v_room."Status",'')) not in ('live','active') then
    return jsonb_build_object('ok',false,'reason','room_not_live');
  end if;
  if exists (select 1 from public.live_room_bans where room_id=p_room_id and user_id=p_user_id) then
    return jsonb_build_object('ok',false,'reason','banned');
  end if;
  if not exists (
    select 1 from public.live_room_members
    where "RoomId"=p_room_id and "UserId"=p_user_id and "Role" in ('listener','moderator')
      and "LeftAt" is null
  ) then
    return jsonb_build_object('ok',false,'reason','not_a_listener');
  end if;
  update public.live_stage_invitations set status='expired', responded_at=now()
    where room_id=p_room_id and invitee_id=p_user_id and status='pending' and expires_at <= now();
  if exists (select 1 from public.live_stage_invitations
    where room_id=p_room_id and invitee_id=p_user_id and status='pending' and expires_at > now()) then
    return jsonb_build_object('ok',false,'reason','invitation_pending');
  end if;
  insert into public.live_stage_invitations(room_id,inviter_id,invitee_id)
  values(p_room_id,v_uid,p_user_id) returning id into v_invitation_id;
  v_notification_id := public.notify_user(
    p_user_id,'stageInvite','live','You are invited to the stage',
    coalesce(v_room."Title",'A live room') || ' invited you to speak. Accept within 90 seconds.',
    jsonb_build_object('invitation_id',v_invitation_id,'room_id',p_room_id,'room_public_id',v_room."PublicId"),
    null
  );
  return jsonb_build_object('ok',true,'invitation_id',v_invitation_id,'notification_id',v_notification_id);
end;
$$;

create or replace function public.respond_stage_invitation(p_invitation_id uuid,p_accept boolean)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid uuid := auth.uid();
  v_inv public.live_stage_invitations%rowtype;
  v_room public.live_audio_rooms%rowtype;
begin
  if v_uid is null then return jsonb_build_object('ok',false,'reason','not_authenticated'); end if;
  select * into v_inv from public.live_stage_invitations where id=p_invitation_id for update;
  if v_inv.id is null or v_inv.invitee_id <> v_uid then
    return jsonb_build_object('ok',false,'reason','not_authorized');
  end if;
  if v_inv.status <> 'pending' then
    return jsonb_build_object('ok',false,'reason','invitation_not_pending','status',v_inv.status);
  end if;
  if v_inv.expires_at <= now() then
    update public.live_stage_invitations set status='expired',responded_at=now() where id=p_invitation_id;
    return jsonb_build_object('ok',false,'reason','invitation_expired');
  end if;
  if not p_accept then
    update public.live_stage_invitations set status='declined',responded_at=now() where id=p_invitation_id;
    return jsonb_build_object('ok',true,'status','declined');
  end if;
  select * into v_room from public.live_audio_rooms where "Id"=v_inv.room_id for update;
  if v_room."Id" is null or lower(coalesce(v_room."Status",'')) not in ('live','active') then
    update public.live_stage_invitations set status='expired',responded_at=now() where id=p_invitation_id;
    return jsonb_build_object('ok',false,'reason','room_not_live');
  end if;
  if exists (select 1 from public.live_room_bans where room_id=v_inv.room_id and user_id=v_uid) then
    return jsonb_build_object('ok',false,'reason','banned');
  end if;
  if not exists (select 1 from public.live_room_members
    where "RoomId"=v_inv.room_id and "UserId"=v_uid and "LeftAt" is null) then
    return jsonb_build_object('ok',false,'reason','no_longer_in_room');
  end if;
  if not public.p_claim_slot(v_inv.room_id,v_uid) then
    return jsonb_build_object('ok',false,'reason','speaker_limit');
  end if;
  update public.live_room_members set "Role"='speaker',"LeftAt"=null,"IsMuted"=false,"UpdatedAt"=now()
    where "RoomId"=v_inv.room_id and "UserId"=v_uid and "LeftAt" is null;
  update public.live_callin_slots set status='occupied',updated_at=now()
    where room_id=v_inv.room_id and member_user_id=v_uid;
  update public.live_audio_rooms set "SpeakerCount"=public.p_count_speakers(v_inv.room_id),"UpdatedAt"=now()
    where "Id"=v_inv.room_id;
  update public.live_stage_invitations set status='accepted',responded_at=now() where id=p_invitation_id;
  insert into public.live_room_messages("Id","RoomId","UserId","Message","MessageType","CreatedAt","UpdatedAt")
    values(gen_random_uuid(),v_inv.room_id,v_uid,public.p_display_name(v_uid) || ' accepted the stage invitation','system',now(),now());
  return jsonb_build_object('ok',true,'status','accepted','room_id',v_inv.room_id,'room_public_id',v_room."PublicId");
end;
$$;

-- Keep the legacy RPC safe: inviting a listener creates a pending invitation;
-- only the invitee's explicit acceptance can claim a stage seat.
create or replace function public.invite_speaker(p_room_id uuid,p_user_id uuid)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public
as $$
begin
  return public.create_stage_invitation(p_room_id,p_user_id);
end;
$$;

revoke all on function public.create_stage_invitation(uuid,uuid) from public, anon;
revoke all on function public.respond_stage_invitation(uuid,boolean) from public, anon;
revoke all on function public.invite_speaker(uuid,uuid) from public, anon;
grant execute on function public.create_stage_invitation(uuid,uuid) to authenticated;
grant execute on function public.respond_stage_invitation(uuid,boolean) to authenticated;
grant execute on function public.invite_speaker(uuid,uuid) to authenticated;

