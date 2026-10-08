-- Allow a creator to publish a discoverable episode without first creating a
-- podcast. Existing podcast-linked episodes retain their parent and ownership.

ALTER TABLE public.episodes
  ADD COLUMN IF NOT EXISTS "CreatorId" uuid REFERENCES auth.users (id) ON DELETE CASCADE;

UPDATE public.episodes e
SET "CreatorId" = p."CreatorId"
FROM public.podcasts p
WHERE e."PodcastId" = p."Id"
  AND e."CreatorId" IS NULL;

ALTER TABLE public.episodes
  ALTER COLUMN "PodcastId" DROP NOT NULL,
  ALTER COLUMN "CreatorId" SET NOT NULL;

CREATE INDEX IF NOT EXISTS idx_episodes_creator_published
  ON public.episodes ("CreatorId", "IsPublished", "PublishedAt" DESC);

ALTER TABLE public.listening_history
  ALTER COLUMN podcast_id DROP NOT NULL;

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
