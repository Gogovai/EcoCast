-- Restore the defaults used by fresh databases on the older hosted tables.
ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "Status" SET DEFAULT 'scheduled',
  ALTER COLUMN "IsRecording" SET DEFAULT false,
  ALTER COLUMN "SaveAsPodcast" SET DEFAULT false;

ALTER TABLE public.live_room_messages
  ALTER COLUMN "Id" SET DEFAULT gen_random_uuid(),
  ALTER COLUMN "MessageType" SET DEFAULT 'text',
  ALTER COLUMN "CreatedAt" SET DEFAULT now();

ALTER TABLE public.live_room_members
  ALTER COLUMN "Id" SET DEFAULT gen_random_uuid(),
  ALTER COLUMN "JoinedAt" SET DEFAULT now(),
  ALTER COLUMN "CreatedAt" SET DEFAULT now(),
  ALTER COLUMN "IsMuted" SET DEFAULT false;

ALTER TABLE public.live_room_presence
  ALTER COLUMN "JoinedAt" SET DEFAULT now(),
  ALTER COLUMN "LastSeen" SET DEFAULT now();

ALTER TABLE public.live_room_reactions
  ALTER COLUMN "Id" SET DEFAULT gen_random_uuid(),
  ALTER COLUMN "CreatedAt" SET DEFAULT now();
