-- Production migration recovered from recorded Supabase SQL; version 20261106045611.
DROP POLICY IF EXISTS premium_audio_select_subscriber ON storage.objects;
CREATE POLICY premium_audio_select_subscriber ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id='premium-audio'
  AND (SELECT public.has_active_premium())
  AND EXISTS (
    SELECT 1 FROM public.episodes e
    WHERE e."IsPremium"=true
      AND e."IsPublished"=true
      AND e."Status"='published'
      AND e."AudioUrl"='premium-audio/' || storage.objects.name
  )
);
