-- ============================================================================
-- EcoCast · Make audio bucket public
-- ----------------------------------------------------------------------------
-- The audio bucket was created as private (public=false) in the initial
-- podcast migration, but all code uses getPublicUrl() for episode playback.
-- RSS directories and podcast players also need unauthenticated access.
-- This migration makes the bucket public and adds a public SELECT policy.
-- ============================================================================

-- 1. Flip the bucket to public.
UPDATE storage.buckets
SET public = true
WHERE id = 'audio';

-- 2. Add a public SELECT policy (anon + authenticated) so any visitor can
--    stream published episode audio without a signed URL.
DROP POLICY IF EXISTS "audio_select_public" ON storage.objects;
CREATE POLICY "audio_select_public" ON storage.objects
  FOR SELECT TO anon, authenticated
  USING (bucket_id = 'audio');
