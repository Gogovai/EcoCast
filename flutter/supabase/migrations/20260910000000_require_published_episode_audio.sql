-- Published and scheduled episodes must have a playable audio object.
-- Drafts remain allowed to omit audio.

CREATE OR REPLACE FUNCTION public.require_episode_audio_for_publication()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW."Status" IN ('published', 'scheduled')
     AND NULLIF(trim(COALESCE(NEW."AudioUrl", '')), '') IS NULL THEN
    RAISE EXCEPTION 'Published or scheduled episodes require audio';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS episodes_require_audio_for_publication
  ON public.episodes;
CREATE TRIGGER episodes_require_audio_for_publication
  BEFORE INSERT OR UPDATE OF "Status", "AudioUrl"
  ON public.episodes
  FOR EACH ROW
  EXECUTE FUNCTION public.require_episode_audio_for_publication();