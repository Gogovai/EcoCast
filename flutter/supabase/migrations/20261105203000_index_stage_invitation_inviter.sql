-- Align source-controlled schema with the production performance repair.
-- The inviter foreign key previously lacked a covering index.
create index if not exists live_stage_invitation_inviter_idx
  on public.live_stage_invitations (inviter_id);
