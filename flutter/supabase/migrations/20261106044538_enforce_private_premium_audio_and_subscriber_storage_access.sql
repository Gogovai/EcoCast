-- Production migration recovered from recorded Supabase SQL; version 20261106044538.
ALTER TABLE public.episodes ADD CONSTRAINT episodes_premium_private_audio_only CHECK (
  "IsPremium" IS DISTINCT FROM TRUE
  OR "AudioUrl" IS NULL
  OR "AudioUrl" LIKE '%/storage/v1/object/authenticated/premium-audio/%'
  OR "AudioUrl" LIKE 'premium-audio/%'
);
CREATE POLICY premium_audio_select_subscriber ON storage.objects FOR SELECT TO authenticated
USING (
 bucket_id = 'premium-audio'
 AND (SELECT public.has_active_premium())
 AND EXISTS (
  SELECT 1 FROM public.episodes e
  WHERE e."IsPremium" = true AND e."IsPublished" = true
   AND e."Status" = 'published'
   AND (e."AudioUrl" = 'premium-audio/' || storage.objects.name
        OR e."AudioUrl" LIKE '%/storage/v1/object/authenticated/premium-audio/' || storage.objects.name)
 )
);
