-- ============================================================================
-- EcoCast · Fix featured collections + podcast/episode upload defaults
-- ----------------------------------------------------------------------------
-- 1. get_featured_collections() previously ordered an aggregate query by
--    fc.sort_order / fc.id without grouping → 42803 "must appear in the GROUP
--    BY clause" → the Discover Featured section always failed with RPC 400.
--    The ORDER BY now lives inside jsonb_agg(... ORDER BY ...), which is the
--    correct way to order the aggregated array.
-- 2. podcasts."Id" and episodes."Id" had no default and inserts (Save Draft,
--    Publish, Episode upload) do not supply them → 23502 not-null violation.
--    Both columns now default to gen_random_uuid() (Postgres 13+ built-in).
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_featured_collections()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  result jsonb;
BEGIN
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', fc.id,
    'slug', fc.slug,
    'title', fc.title,
    'description', fc.description,
    'accent', fc.accent,
    'cover_url', fc.cover_url,
    'collection_type', fc.collection_type,
    'category', fc.category,
    'podcasts', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
          AND (fc.collection_type <> 'category' OR p."Category" = fc.category)
          AND (fc.collection_type <> 'new_releases' OR p."PublishedAt" >= now() - interval '30 days')
        ORDER BY CASE fc.collection_type
                   WHEN 'editor_picks' THEN p."TotalPlays"
                   WHEN 'trending_week' THEN p."TotalPlays"
                   WHEN 'most_shared' THEN p."FollowersCount"
                   WHEN 'new_releases' THEN extract(epoch FROM p."PublishedAt")
                   ELSE p."TotalPlays"
                 END DESC, p."TotalPlays" DESC
        LIMIT 6
      ) t), '[]'::jsonb)
    ) ORDER BY fc.sort_order, fc.id)) INTO result
  FROM public.featured_collections fc
  WHERE fc.is_active;

  RETURN COALESCE(result, '[]'::jsonb);
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_featured_collections() TO anon, authenticated;

-- Podcast / episode primary-key defaults (client inserts do not supply "Id").
ALTER TABLE public.podcasts
  ALTER COLUMN "Id" SET DEFAULT gen_random_uuid();

ALTER TABLE public.episodes
  ALTER COLUMN "Id" SET DEFAULT gen_random_uuid();
