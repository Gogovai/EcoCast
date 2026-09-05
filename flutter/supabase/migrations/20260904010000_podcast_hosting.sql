-- ============================================================================
-- EcoCast · Podcast Hosting (Phase 1)
-- ----------------------------------------------------------------------------
-- Podbean-style hosting hardening on top of the existing podcasts/episodes
-- schema:
--
--   1. RSS-ready distribution metadata on podcasts (author, owner contact,
--      copyright, keywords) and per-episode explicit flag.
--   2. Allow draft/scheduled episodes without an uploaded file yet
--      (EpisodeNumber / SeasonNumber / Duration / AudioUrl were NOT NULL,
--      which made the app's "save draft" flow fail before any upload).
--   3. Storage MIME + size limits on the audio / covers / banners /
--      thumbnails buckets (uploads were unlimited).
--   4. Server-side creator gate on podcasts/episodes INSERT — listeners can
--      no longer create shows by writing rows directly (RLS only, the app
--      still uses direct table inserts, so grants are unchanged).
--   5. Scheduled publishing — a SERVICE-ROLE-only RPC + guarded pg_cron job
--      flips 'scheduled' podcasts/episodes to published when due.
-- ============================================================================

-- ── 1. RSS / distribution metadata ──────────────────────────────────────
ALTER TABLE public.podcasts
  ADD COLUMN IF NOT EXISTS "Author" text,
  ADD COLUMN IF NOT EXISTS "OwnerName" text,
  ADD COLUMN IF NOT EXISTS "OwnerEmail" text,
  ADD COLUMN IF NOT EXISTS "Copyright" text,
  ADD COLUMN IF NOT EXISTS "Keywords" text[] NOT NULL DEFAULT '{}';

ALTER TABLE public.episodes
  ADD COLUMN IF NOT EXISTS "IsExplicit" boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "Guid" text;

CREATE INDEX IF NOT EXISTS idx_episodes_published_due
  ON public.episodes ("Status", "ScheduledFor")
  WHERE "Status" = 'scheduled';
CREATE INDEX IF NOT EXISTS idx_podcasts_published_due
  ON public.podcasts ("Status", "ScheduledFor")
  WHERE "Status" = 'scheduled';

-- ── 2. Drafts without an audio file yet ─────────────────────────────────
ALTER TABLE public.episodes
  ALTER COLUMN "AudioUrl" DROP NOT NULL,
  ALTER COLUMN "EpisodeNumber" DROP NOT NULL,
  ALTER COLUMN "SeasonNumber" DROP NOT NULL,
  ALTER COLUMN "Duration" DROP NOT NULL;

COMMENT ON COLUMN public.episodes."AudioUrl" IS
  'Permanent public storage URL of the episode audio. NULL until the creator '
  'uploads a file (draft/scheduled). Required before an episode is published.';

-- ── 3. Storage bucket MIME + size limits ────────────────────────────────
-- 300 MB audio (MP3/M4A/WAV/AAC/OGG/WebM; also allow MP4 — some creators
-- upload MP4/M4A containers). Images: 10 MB, jpeg/png/webp only. Existing
-- objects are not deleted; only new uploads are constrained.
UPDATE storage.buckets
SET file_size_limit = 314572800, -- 300 MB
    allowed_mime_types = ARRAY[
      'audio/mpeg', 'audio/mp4', 'audio/x-m4a', 'audio/aac',
      'audio/wav', 'audio/x-wav', 'audio/ogg', 'audio/webm', 'video/mp4'
    ]
WHERE id = 'audio';

UPDATE storage.buckets
SET file_size_limit = 10485760, -- 10 MB
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp']
WHERE id IN ('covers', 'banners', 'thumbnails');

-- ── 4. Server-side creator gate on show/episode creation ────────────────
CREATE OR REPLACE FUNCTION public.is_creator()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users
    WHERE id = auth.uid() AND role IN ('creator', 'admin')
  );
$$;
REVOKE ALL ON FUNCTION public.is_creator() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_creator() TO authenticated;

-- Podcasts: only actual creators may create shows. `become_creator` (the
-- onboarding RPC) sets role='creator' first, so an existing creator flow
-- is unchanged — the gate only blocks row-level freeloading.
DROP POLICY IF EXISTS "podcasts_insert_own" ON public.podcasts;
CREATE POLICY "podcasts_insert_own" ON public.podcasts
  FOR INSERT TO authenticated
  WITH CHECK ("CreatorId" = auth.uid() AND public.is_creator());

DROP POLICY IF EXISTS "podcasts_update_own" ON public.podcasts;
CREATE POLICY "podcasts_update_own" ON public.podcasts
  FOR UPDATE TO authenticated
  USING ("CreatorId" = auth.uid())
  WITH CHECK ("CreatorId" = auth.uid());

-- Episodes: same gate — must own the podcast AND be a creator.
DROP POLICY IF EXISTS "episodes_insert_own" ON public.episodes;
CREATE POLICY "episodes_insert_own" ON public.episodes
  FOR INSERT TO authenticated
  WITH CHECK (
    public.is_creator()
    AND EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = episodes."PodcastId" AND p."CreatorId" = auth.uid()
    )
  );

-- ── 5. Scheduled publishing (service-role only + guarded pg_cron) ───────
CREATE OR REPLACE FUNCTION public.publish_due_scheduled()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_episodes integer;
  v_count integer := 0;
BEGIN
  -- Episodes due for publication.
  UPDATE public.episodes
  SET "Status" = 'published',
      "IsPublished" = true,
      "PublishedAt" = COALESCE("PublishedAt", now()),
      "ScheduledFor" = NULL,
      "UpdatedAt" = now()
  WHERE "Status" = 'scheduled'
    AND "ScheduledFor" IS NOT NULL
    AND "ScheduledFor" <= now()
    AND "AudioUrl" IS NOT NULL;
  GET DIAGNOSTICS v_count = ROW_COUNT;

  -- Podcasts due for publication.
  UPDATE public.podcasts
  SET "Status" = 'published',
      "IsPublic" = true,
      "PublishedAt" = COALESCE("PublishedAt", now()),
      "ScheduledFor" = NULL,
      "UpdatedAt" = now()
  WHERE "Status" = 'scheduled'
    AND "ScheduledFor" IS NOT NULL
    AND "ScheduledFor" <= now();
  GET DIAGNOSTICS v_episodes = ROW_COUNT;

  RETURN v_count + v_episodes;
END;
$$;

REVOKE ALL ON FUNCTION public.publish_due_scheduled() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.publish_due_scheduled() TO service_role;

-- Runs every minute; no-ops when pg_cron is unavailable (local dev).
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule(
      'ecocast-publish-due-scheduled',
      '* * * * *',
      'SELECT public.publish_due_scheduled()'
    );
  END IF;
END
$$;