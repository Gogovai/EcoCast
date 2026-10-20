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
          OR extensions.similarity(lower(coalesce(e."Title", '')), v_query) >= 0.25
        )
      ORDER BY
        CASE
          WHEN v_query = '' THEN e."PlayCount"::double precision
          ELSE extensions.similarity(lower(coalesce(e."Title", '')), v_query)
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
