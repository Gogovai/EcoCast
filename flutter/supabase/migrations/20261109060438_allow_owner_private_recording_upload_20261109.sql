-- Local browser/mobile recordings upload directly to private Storage.
-- LiveKit Egress may still write to audio until its S3 bucket is configured
-- for recording-drafts; finalization moves those files as soon as it runs.
CREATE POLICY recording_drafts_insert_own
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'recording-drafts'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
  );

