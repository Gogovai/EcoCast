-- A recording URL is also the stable RSS GUID for the episode.
-- Enforce uniqueness so concurrent finalization retries cannot create duplicate
-- episodes for the same uploaded recording. NULL GUIDs on legacy/manual episodes
-- remain allowed.
CREATE UNIQUE INDEX IF NOT EXISTS "UX_episodes_Guid_not_null"
  ON public.episodes ("Guid")
  WHERE "Guid" IS NOT NULL;
