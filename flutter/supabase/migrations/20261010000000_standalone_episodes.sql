-- Allow a creator to publish a discoverable episode without first creating a
-- podcast. Existing podcast-linked episodes retain their parent and ownership.

ALTER TABLE public.episodes
  ADD COLUMN IF NOT EXISTS "CreatorId" uuid REFERENCES auth.users (id) ON DELETE CASCADE;

UPDATE public.episodes e
SET "CreatorId" = p."CreatorId"
FROM public.podcasts p
WHERE e."PodcastId" = p."Id"
  AND e."CreatorId" IS NULL;


-- Live recording finalization is a trusted server action and may omit CreatorId
-- for compatibility during rolling deployments. Derive it only from the parent
-- podcast; standalone episodes must always provide their owner explicitly.
CREATE OR REPLACE FUNCTION public.populate_episode_creator_id()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $episode_owner$
BEGIN
  IF NEW."CreatorId" IS NULL AND NEW."PodcastId" IS NOT NULL THEN
    SELECT p."CreatorId" INTO NEW."CreatorId"
    FROM public.podcasts p
    WHERE p."Id" = NEW."PodcastId";
  END IF;
  RETURN NEW;
END;
$episode_owner$;

DROP TRIGGER IF EXISTS trg_populate_episode_creator_id ON public.episodes;
CREATE TRIGGER trg_populate_episode_creator_id
  BEFORE INSERT OR UPDATE OF "PodcastId", "CreatorId"
  ON public.episodes
  FOR EACH ROW
  EXECUTE FUNCTION public.populate_episode_creator_id();

ALTER TABLE public.episodes
  ALTER COLUMN "PodcastId" DROP NOT NULL,
  ALTER COLUMN "CreatorId" SET NOT NULL;

CREATE INDEX IF NOT EXISTS idx_episodes_creator_published
  ON public.episodes ("CreatorId", "IsPublished", "PublishedAt" DESC);

ALTER TABLE public.listening_history
  ALTER COLUMN podcast_id DROP NOT NULL;

-- Keep the denormalized show episode count accurate for live recordings,
-- Creator Studio uploads, edits, unpublishes, and deletes.
CREATE OR REPLACE FUNCTION public.sync_podcast_episode_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $episode_count$
DECLARE
  v_old_podcast_id uuid;
  v_new_podcast_id uuid;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    v_old_podcast_id := OLD."PodcastId";
  END IF;
  IF TG_OP <> 'DELETE' THEN
    v_new_podcast_id := NEW."PodcastId";
  END IF;

  IF v_old_podcast_id IS NOT NULL THEN
    UPDATE public.podcasts p
    SET "EpisodeCount" = (
      SELECT count(*)
      FROM public.episodes e
      WHERE e."PodcastId" = v_old_podcast_id
        AND e."IsPublished" = true
        AND e."Status" = 'published'
    )
    WHERE p."Id" = v_old_podcast_id;
  END IF;

  IF v_new_podcast_id IS NOT NULL
     AND v_new_podcast_id IS DISTINCT FROM v_old_podcast_id THEN
    UPDATE public.podcasts p
    SET "EpisodeCount" = (
      SELECT count(*)
      FROM public.episodes e
      WHERE e."PodcastId" = v_new_podcast_id
        AND e."IsPublished" = true
        AND e."Status" = 'published'
    )
    WHERE p."Id" = v_new_podcast_id;
  END IF;

  RETURN NULL;
END;
$episode_count$;

DROP TRIGGER IF EXISTS trg_sync_podcast_episode_count ON public.episodes;
CREATE TRIGGER trg_sync_podcast_episode_count
  AFTER INSERT OR UPDATE OR DELETE ON public.episodes
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_podcast_episode_count();

-- Repair counts already stale before the trigger was installed.
UPDATE public.podcasts p
SET "EpisodeCount" = (
  SELECT count(*)
  FROM public.episodes e
  WHERE e."PodcastId" = p."Id"
    AND e."IsPublished" = true
    AND e."Status" = 'published'
)
WHERE p."EpisodeCount" IS DISTINCT FROM (
  SELECT count(*)
  FROM public.episodes e
  WHERE e."PodcastId" = p."Id"
    AND e."IsPublished" = true
    AND e."Status" = 'published'
);


-- Episode ownership is stored directly so it remains enforceable when there
-- is no parent podcast.
DROP POLICY IF EXISTS "episodes_select_public" ON public.episodes;
CREATE POLICY "episodes_select_public" ON public.episodes
  FOR SELECT TO anon, authenticated
  USING (
    "IsPublished" = true
    AND "Status" = 'published'
    AND "IsPremium" = false
    AND (
      "PodcastId" IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.podcasts p
        WHERE p."Id" = episodes."PodcastId"
          AND p."Status" = 'published'
          AND p."IsPublic" = true
      )
    )
  );

DROP POLICY IF EXISTS "episodes_select_premium" ON public.episodes;
CREATE POLICY "episodes_select_premium" ON public.episodes
  FOR SELECT TO authenticated
  USING (
    "IsPublished" = true
    AND "Status" = 'published'
    AND "IsPremium" = true
    AND (
      "PodcastId" IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.podcasts p
        WHERE p."Id" = episodes."PodcastId"
          AND p."Status" = 'published'
          AND p."IsPublic" = true
      )
    )
    AND public.has_active_premium()
  );

DROP POLICY IF EXISTS "episodes_select_owner" ON public.episodes;
CREATE POLICY "episodes_select_owner" ON public.episodes
  FOR SELECT TO authenticated
  USING ("CreatorId" = auth.uid());

DROP POLICY IF EXISTS "episodes_insert_own" ON public.episodes;
CREATE POLICY "episodes_insert_own" ON public.episodes
  FOR INSERT TO authenticated
  WITH CHECK (
    "CreatorId" = auth.uid()
    AND public.is_creator()
    AND (
      "PodcastId" IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.podcasts p
        WHERE p."Id" = episodes."PodcastId"
          AND p."CreatorId" = auth.uid()
      )
    )
  );

DROP POLICY IF EXISTS "episodes_update_own" ON public.episodes;
CREATE POLICY "episodes_update_own" ON public.episodes
  FOR UPDATE TO authenticated
  USING ("CreatorId" = auth.uid())
  WITH CHECK (
    "CreatorId" = auth.uid()
    AND (
      "PodcastId" IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.podcasts p
        WHERE p."Id" = episodes."PodcastId"
          AND p."CreatorId" = auth.uid()
      )
    )
  );

DROP POLICY IF EXISTS "episodes_delete_own" ON public.episodes;
CREATE POLICY "episodes_delete_own" ON public.episodes
  FOR DELETE TO authenticated
  USING ("CreatorId" = auth.uid());

CREATE OR REPLACE FUNCTION public.record_play(
  p_episode_id uuid,
  p_position_seconds integer DEFAULT 0,
  p_duration_seconds integer DEFAULT 0
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_podcast_id uuid;
  v_uid uuid := auth.uid();
BEGIN
  SELECT "PodcastId" INTO v_podcast_id
  FROM public.episodes
  WHERE "Id" = p_episode_id;
  IF NOT FOUND THEN RETURN; END IF;

  UPDATE public.episodes
  SET "PlayCount" = "PlayCount" + 1, "UpdatedAt" = now()
  WHERE "Id" = p_episode_id;

  IF v_podcast_id IS NOT NULL THEN
    UPDATE public.podcasts
    SET "TotalPlays" = "TotalPlays" + 1, "UpdatedAt" = now()
    WHERE "Id" = v_podcast_id;
  END IF;

  IF v_uid IS NOT NULL THEN
    INSERT INTO public.listening_history
      (user_id, episode_id, podcast_id, position_seconds, duration_seconds, progress, updated_at)
    VALUES (
      v_uid,
      p_episode_id,
      v_podcast_id,
      greatest(p_position_seconds, 0),
      greatest(p_duration_seconds, 0),
      CASE
        WHEN p_duration_seconds > 0
          THEN least(greatest(p_position_seconds, 0)::double precision / p_duration_seconds, 1.0)
        ELSE 0
      END,
      now()
    )
    ON CONFLICT (user_id, episode_id) DO UPDATE SET
      podcast_id = EXCLUDED.podcast_id,
      position_seconds = EXCLUDED.position_seconds,
      duration_seconds = EXCLUDED.duration_seconds,
      progress = EXCLUDED.progress,
      updated_at = now();
  END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.record_play(uuid, integer, integer)
  TO authenticated;

-- Shared search/trending endpoint for standalone episodes. Only published,
-- non-premium episodes with a playable audio URL are visible here.
CREATE OR REPLACE FUNCTION public.get_standalone_episodes(
  p_query text DEFAULT NULL,
  p_limit integer DEFAULT 10,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_query text := lower(trim(coalesce(p_query, '')));
BEGIN
  RETURN coalesce((
    SELECT jsonb_agg(row_to_json(t))
    FROM (
      SELECT
        e."PublicId",
        e."Title",
        e."Description",
        e."Duration",
        e."PublishedAt",
        e."PlayCount",
        e."AudioUrl" AS audio_url,
        e."ThumbnailUrl" AS artwork_url,
        NULL::bigint AS podcast_public_id,
        'Standalone episode'::text AS podcast_title,
        pr.display_name AS creator_name,
        pr.avatar_url AS creator_avatar,
        pr.username AS creator_username
      FROM public.episodes e
      LEFT JOIN public.profiles pr ON pr.id = e."CreatorId"
      WHERE e."PodcastId" IS NULL
        AND e."IsPublished" = true
        AND e."Status" = 'published'
        AND e."IsPremium" = false
        AND e."AudioUrl" IS NOT NULL
        AND (
          v_query = ''
          OR strpos(lower(coalesce(e."Title", '')), v_query) > 0
          OR strpos(lower(coalesce(e."Description", '')), v_query) > 0
          OR strpos(lower(coalesce(pr.display_name, '')), v_query) > 0
          OR strpos(lower(coalesce(pr.username, '')), v_query) > 0
          OR similarity(lower(coalesce(e."Title", '')), v_query) >= 0.25
        )
      ORDER BY
        CASE
          WHEN v_query = '' THEN e."PlayCount"::double precision
          ELSE similarity(lower(coalesce(e."Title", '')), v_query)
        END DESC,
        e."PublishedAt" DESC NULLS LAST
      LIMIT greatest(1, least(coalesce(p_limit, 10), 50))
      OFFSET greatest(coalesce(p_offset, 0), 0)
    ) t
  ), '[]'::jsonb);
END;
$$;

REVOKE ALL ON FUNCTION public.get_standalone_episodes(text, integer, integer)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_standalone_episodes(text, integer, integer)
  TO anon, authenticated;
