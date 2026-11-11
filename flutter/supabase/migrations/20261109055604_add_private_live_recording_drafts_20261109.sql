-- Keep unpublished live recordings out of the publicly readable audio
-- bucket. Published episodes continue to use the existing public audio URLs.
-- Finalizer copies Egress/local uploads to this bucket and removes the
-- temporary public source. The editor copies to audio only when publishing.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
SELECT 'recording-drafts', 'recording-drafts', false,
       file_size_limit, allowed_mime_types
  FROM storage.buckets WHERE id = 'audio'
ON CONFLICT (id) DO UPDATE
  SET public = false,
      file_size_limit = EXCLUDED.file_size_limit,
      allowed_mime_types = EXCLUDED.allowed_mime_types;

CREATE POLICY recording_drafts_select_own
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'recording-drafts'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
  );

CREATE POLICY recording_drafts_delete_own
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'recording-drafts'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
  );

