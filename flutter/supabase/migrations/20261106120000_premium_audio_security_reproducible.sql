-- Reproducible, idempotent representation of production premium-audio hardening.
-- Earlier production-only migrations (20261106044148, 044538, and later
-- canonical path hardening) were applied through the Supabase connector.
-- This file makes fresh environments and CI match the deployed security model.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'premium-audio', 'premium-audio', false, 209715200,
  ARRAY['audio/mpeg','audio/mp4','audio/aac','audio/wav','audio/ogg','audio/flac','audio/webm']
)
ON CONFLICT (id) DO UPDATE SET public = false;

DROP POLICY IF EXISTS premium_audio_insert_own ON storage.objects;
CREATE POLICY premium_audio_insert_own ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'premium-audio'
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
);

DROP POLICY IF EXISTS premium_audio_select_owner ON storage.objects;
CREATE POLICY premium_audio_select_owner ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'premium-audio'
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
);

DROP POLICY IF EXISTS premium_audio_update_own ON storage.objects;
CREATE POLICY premium_audio_update_own ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'premium-audio'
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
)
WITH CHECK (
  bucket_id = 'premium-audio'
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
);

DROP POLICY IF EXISTS premium_audio_delete_own ON storage.objects;
CREATE POLICY premium_audio_delete_own ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id = 'premium-audio'
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
);

-- A subscription without a known future period end is not a valid entitlement.
CREATE OR REPLACE FUNCTION public.has_active_premium()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.subscriptions
    WHERE user_id = (SELECT auth.uid())
      AND status IN ('active', 'trialing')
      AND current_period_end IS NOT NULL
      AND current_period_end > now()
  );
$$;

DROP POLICY IF EXISTS premium_audio_select_subscriber ON storage.objects;
CREATE POLICY premium_audio_select_subscriber ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'premium-audio'
  AND (SELECT public.has_active_premium())
  AND EXISTS (
    SELECT 1 FROM public.episodes e
    WHERE e."IsPremium" = true
      AND e."IsPublished" = true
      AND e."Status" = 'published'
      AND e."AudioUrl" = 'premium-audio/' || storage.objects.name
  )
);

-- Reject all public URLs, other owners' object paths, and query fragments
-- for premium media. Drafts may omit audio until upload completes.
ALTER TABLE public.episodes
DROP CONSTRAINT IF EXISTS episodes_premium_private_audio_only;
ALTER TABLE public.episodes
ADD CONSTRAINT episodes_premium_private_audio_only CHECK (
  "IsPremium" IS DISTINCT FROM TRUE
  OR "AudioUrl" IS NULL
  OR (
    "AudioUrl" LIKE ('premium-audio/' || "CreatorId"::text || '/%')
    AND "AudioUrl" NOT LIKE '%..%'
    AND "AudioUrl" NOT LIKE '%?%'
    AND "AudioUrl" NOT LIKE '%#%'
  )
);
