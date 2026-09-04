-- ============================================================================
-- Fix: live_audio_rooms NOT NULL columns without defaults
-- ============================================================================
-- The live_audio_rooms table was created by EF Core with NOT NULL columns
-- that have no DEFAULT values. Multiple RPCs (start_live_room, etc.) insert
-- without specifying these columns, causing constraint violations.
--
-- This migration adds sensible defaults for ALL affected columns.
-- ============================================================================

ALTER TABLE public.live_audio_rooms
  ALTER COLUMN "Id" SET DEFAULT gen_random_uuid();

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
