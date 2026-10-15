-- Add the persisted force-mute state used by creator moderation and LiveKit permissions.
ALTER TABLE public.live_room_members
ADD COLUMN IF NOT EXISTS "IsForceMuted" boolean NOT NULL DEFAULT false;
