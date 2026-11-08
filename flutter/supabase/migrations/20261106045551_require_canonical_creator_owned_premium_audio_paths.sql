-- Production migration recovered from recorded Supabase SQL; version 20261106045551.
ALTER TABLE public.episodes DROP CONSTRAINT IF EXISTS episodes_premium_private_audio_only;
ALTER TABLE public.episodes ADD CONSTRAINT episodes_premium_private_audio_only CHECK (
  "IsPremium" IS DISTINCT FROM TRUE
  OR "AudioUrl" IS NULL
  OR (
    "AudioUrl" LIKE ('premium-audio/' || "CreatorId"::text || '/%')
    AND "AudioUrl" NOT LIKE '%..%'
    AND "AudioUrl" NOT LIKE '%?%'
    AND "AudioUrl" NOT LIKE '%#%'
  )
);
