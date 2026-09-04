-- ============================================================================
-- EcoCast · Podcast RSS Distribution (Phase 2)
-- ----------------------------------------------------------------------------
-- Podcast feeds (Apple Podcasts, Spotify, Google Podcasts) must be able to
-- fetch every episode enclosure as a permanent, unauthenticated URL — an
-- RSS reader cannot sign in. This flips the `audio` bucket to public (the
-- Podbean model: podcast media is meant to be publicly streamable) and
-- replaces the authenticated-only read policy with a public read. Creator
-- writes are untouched (own-folder policies remain).
--
-- In-app playback continues to work unchanged: previously uploaded rows
-- hold 7-day signed URLs (still valid), and new publishes store permanent
-- public URLs via the updated upload repository.
-- ============================================================================

UPDATE storage.buckets
SET public = true
WHERE id = 'audio';

DROP POLICY IF EXISTS "audio_select_authenticated" ON storage.objects;
DROP POLICY IF EXISTS "audio_select_public" ON storage.objects;
CREATE POLICY "audio_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated USING (bucket_id = 'audio');

COMMENT ON TABLE public.episodes IS
  '"AudioUrl" holds a permanent PUBLIC URL once published (required for RSS '
  'distribution). Drafts may leave it NULL.';