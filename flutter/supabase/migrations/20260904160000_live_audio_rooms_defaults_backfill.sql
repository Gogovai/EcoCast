-- ============================================================================
-- Backfill: live_audio_rooms NOT NULL column defaults
-- ----------------------------------------------------------------------------
-- The repo's `20260901000000_fix_live_audio_rooms_defaults.sql` shares its
-- version timestamp with a remote-only variant (`..._id_default.sql`) that was
-- applied out-of-band, so the migration runner skips the tracked file and its
-- 11 additional column defaults were never guaranteed to run. This migration
-- re-applies them idempotently (SET DEFAULT is a no-op if already present).
-- ============================================================================

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "ListenerCount" SET DEFAULT 0;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "SpeakerCount" SET DEFAULT 0;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "ReactionCount" SET DEFAULT 0;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "GiftCount" SET DEFAULT 0;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "MaxSpeakers" SET DEFAULT 10;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "IsLocked" SET DEFAULT false;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "HostMicMuted" SET DEFAULT false;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "StageRequestsEnabled" SET DEFAULT true;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "GiftsEnabled" SET DEFAULT true;

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "CreatedAt" SET DEFAULT now();

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "UpdatedAt" SET DEFAULT now();
