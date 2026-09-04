-- ============================================================================
-- EcoCast · Sprint 3 — Discover (search, discovery & content exploration)
-- ----------------------------------------------------------------------------
-- * `categories`             — backend-driven browse categories (icon, color,
--   description, sort order). Counts are computed live from published podcasts.
-- * `hashtags`               — aggregated from podcast/episode `Tags` arrays,
--   kept fresh by triggers; powers Trending Topics and hashtag search.
-- * `search_history`         — per-user recent searches (capped at 20), synced
--   from the app. RPCs only; no direct table grants for clients.
-- * `featured_collections`   — backend-configurable shelves (Editor Picks,
--   Trending This Week, New Releases, Most Shared, category picks).
-- * `discover_search()`      — grouped, typo-tolerant search across podcasts,
--   episodes, creators, hashtags and categories (pg_trgm similarity).
-- * `get_filtered_podcasts()`— combinable filters: category, language, creator,
--   hashtag, duration (min/max minutes), date range, sort (popular/newest/
--   oldest) with pagination.
-- * `get_discover_shelves()` — newest / trending / popular / editors /
--   recommended rows for the discovery grid.
-- * `get_recommendations`    — extended with bookmarks + likes affinity.
-- * RLS: categories / hashtags / featured_collections are public-read;
--   search_history is owner-only behind SECURITY DEFINER RPCs.
-- ============================================================================

-- ── 0. pg_trgm for typo-tolerant search ────────────────────────────────────
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- ── 1. Categories ───────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.categories (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL UNIQUE,
  name text NOT NULL UNIQUE,
  description text,
  icon text NOT NULL DEFAULT 'tag_rounded',
  color text NOT NULL DEFAULT '#7C5CFF',
  sort_order integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.categories (slug, name, description, icon, color, sort_order) VALUES
  ('technology', 'Technology', 'AI, gadgets and the future of the web', 'memory_rounded', '#6366F1', 1),
  ('business', 'Business', 'Startups, leadership and money moves', 'business_center_rounded', '#F59E0B', 2),
  ('health', 'Health', 'Wellness, fitness and mental clarity', 'favorite_rounded', '#F97316', 3),
  ('finance', 'Finance', 'Investing, saving and building wealth', 'attach_money_rounded', '#10B981', 4),
  ('education', 'Education', 'Learn something new every episode', 'school_rounded', '#FB923C', 5),
  ('faith', 'Faith', 'Spirituality, belief and purpose', 'church_rounded', '#A78BFA', 6),
  ('comedy', 'Comedy', 'Laughs, sketches and late-night energy', 'theater_comedy_rounded', '#EAB308', 7),
  ('sports', 'Sports', 'Games, athletes and the scoreboard', 'sports_soccer_rounded', '#22C55E', 8),
  ('science', 'Science', 'Discovery, space and the natural world', 'science_rounded', '#38BDF8', 9),
  ('news', 'News', 'What is happening and why it matters', 'newspaper_rounded', '#8B5CF6', 10),
  ('music', 'Music', 'Artists, albums and the culture of sound', 'music_note_rounded', '#A855F7', 11),
  ('gaming', 'Gaming', 'Playthroughs, esports and game design', 'sports_esports_rounded', '#F43F5E', 12),
  ('history', 'History', 'Stories from the past, retold', 'account_balance_rounded', '#B45309', 13),
  ('true-crime', 'True Crime', 'Investigations and unsolved cases', 'search_rounded', '#7F1D1D', 14),
  ('arts', 'Arts & Culture', 'Film, literature and creative life', 'palette_rounded', '#DB2777', 15)
ON CONFLICT (slug) DO NOTHING;

ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "categories_select_public" ON public.categories;
CREATE POLICY "categories_select_public" ON public.categories
  FOR SELECT USING (true);
GRANT SELECT ON public.categories TO anon, authenticated;

-- ── 2. Hashtags ─────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.hashtags (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tag text NOT NULL UNIQUE,
  usage_count bigint NOT NULL DEFAULT 0,
  trending_score numeric NOT NULL DEFAULT 0,
  last_trending_at timestamptz NOT NULL DEFAULT now()
);

-- Recomputes the hashtag table from podcast + episode Tags arrays. Kept small
-- by design (demo scale); production could move to a scheduled job.
CREATE OR REPLACE FUNCTION public.refresh_hashtags()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  TRUNCATE public.hashtags;
  INSERT INTO public.hashtags (tag, usage_count, trending_score)
  SELECT tag,
         count(*) AS usage_count,
         count(*)::numeric AS trending_score
  FROM (
    SELECT unnest(p."Tags") AS tag
      FROM public.podcasts p
     WHERE p."Status" = 'published'
    UNION ALL
    SELECT unnest(e."Tags") AS tag
      FROM public.episodes e
      JOIN public.podcasts p ON p."Id" = e."PodcastId"
     WHERE p."Status" = 'published' AND e."IsPublished"
  ) tags
  WHERE tag <> ''
  GROUP BY tag
  ORDER BY usage_count DESC;
END;
$$;

-- Row-level trigger: only recomputes the tags touched by the changed row,
-- never the whole table, so routine updates (plays, covers, descriptions)
-- don't pay a TRUNCATE + full rebuild per statement.
CREATE OR REPLACE FUNCTION public.refresh_hashtag(p_tags text[])
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  t text;
  c bigint;
BEGIN
  IF p_tags IS NULL THEN
    RETURN;
  END IF;
  FOREACH t IN ARRAY p_tags
  LOOP
    IF t IS NULL OR t = '' THEN
      CONTINUE;
    END IF;
    SELECT count(*) INTO c
    FROM (
      SELECT 1
        FROM public.podcasts p
       WHERE p."Status" = 'published' AND t = ANY(p."Tags")
      UNION ALL
      SELECT 1
        FROM public.episodes e
        JOIN public.podcasts p ON p."Id" = e."PodcastId"
       WHERE p."Status" = 'published' AND e."IsPublished" AND t = ANY(e."Tags")
    ) x;
    IF c > 0 THEN
      INSERT INTO public.hashtags (tag, usage_count, trending_score)
      VALUES (t, c, c::numeric)
      ON CONFLICT (tag) DO UPDATE
        SET usage_count = EXCLUDED.usage_count,
            trending_score = EXCLUDED.trending_score,
            last_trending_at = now();
    ELSE
      DELETE FROM public.hashtags WHERE tag = t;
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.touch_hashtags()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.refresh_hashtag(OLD."Tags");
  ELSE
    PERFORM public.refresh_hashtag(NEW."Tags");
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS refresh_hashtags_podcasts ON public.podcasts;
CREATE TRIGGER refresh_hashtags_podcasts
  AFTER INSERT OR UPDATE OF "Tags" OR DELETE ON public.podcasts
  FOR EACH ROW EXECUTE FUNCTION public.touch_hashtags();

DROP TRIGGER IF EXISTS refresh_hashtags_episodes ON public.episodes;
CREATE TRIGGER refresh_hashtags_episodes
  AFTER INSERT OR UPDATE OF "Tags" OR DELETE ON public.episodes
  FOR EACH ROW EXECUTE FUNCTION public.touch_hashtags();

-- Seed so the UI is never empty before real uploads land.
SELECT public.refresh_hashtags();

ALTER TABLE public.hashtags ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "hashtags_select_public" ON public.hashtags;
CREATE POLICY "hashtags_select_public" ON public.hashtags
  FOR SELECT USING (true);
GRANT SELECT ON public.hashtags TO anon, authenticated;

-- ── 3. Search history (owner-only, RPC access) ─────────────────────────────
CREATE TABLE IF NOT EXISTS public.search_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  query text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_search_history_user_created
  ON public.search_history (user_id, created_at DESC);

ALTER TABLE public.search_history ENABLE ROW LEVEL SECURITY;
-- Owner-only policies as a second layer; the app talks to the RPCs below.
DROP POLICY IF EXISTS "search_history_select_own" ON public.search_history;
CREATE POLICY "search_history_select_own" ON public.search_history
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "search_history_insert_own" ON public.search_history;
CREATE POLICY "search_history_insert_own" ON public.search_history
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "search_history_delete_own" ON public.search_history;
CREATE POLICY "search_history_delete_own" ON public.search_history
  FOR DELETE USING (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.add_search_history(p_query text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL OR trim(p_query) = '' THEN RETURN; END IF;
  INSERT INTO public.search_history (user_id, query) VALUES (v_uid, trim(p_query));
  -- Cap per user at 20 most recent rows.
  DELETE FROM public.search_history
  WHERE user_id = v_uid
    AND id IN (
      SELECT id FROM public.search_history
      WHERE user_id = v_uid
      ORDER BY created_at DESC
      OFFSET 20
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_search_history()
RETURNS TABLE (query text, created_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT sh.query, max(sh.created_at) AS created_at
  FROM public.search_history sh
  WHERE sh.user_id = auth.uid()
  GROUP BY sh.query
  ORDER BY created_at DESC
  LIMIT 20;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_search_history(p_query text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  DELETE FROM public.search_history
  WHERE user_id = auth.uid() AND query = trim(p_query);
END;
$$;

CREATE OR REPLACE FUNCTION public.clear_search_history()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  DELETE FROM public.search_history WHERE user_id = auth.uid();
END;
$$;

GRANT EXECUTE ON FUNCTION public.add_search_history(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_search_history() TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_search_history(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.clear_search_history() TO authenticated;

-- ── 4. Featured collections (backend-configurable shelves) ─────────────────
CREATE TABLE IF NOT EXISTS public.featured_collections (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  slug text NOT NULL UNIQUE,
  title text NOT NULL,
  description text,
  accent text NOT NULL DEFAULT '#7C5CFF',
  cover_url text,
  collection_type text NOT NULL DEFAULT 'trending_week'
    CHECK (collection_type IN ('editor_picks', 'trending_week', 'new_releases', 'most_shared', 'category')),
  category text,
  sort_order integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.featured_collections (slug, title, description, accent, collection_type, category, sort_order) VALUES
  ('editor-picks', 'Editor Picks', 'Hand-curated shows our editors are loving right now', '#6366F1', 'editor_picks', NULL, 1),
  ('trending-this-week', 'Trending This Week', 'The fastest-rising podcasts across the platform', '#10B981', 'trending_week', NULL, 2),
  ('new-releases', 'New Releases', 'Fresh episodes and brand-new shows', '#F59E0B', 'new_releases', NULL, 3),
  ('most-shared', 'Most Shared', 'Podcasts listeners cannot stop recommending', '#F43F5E', 'most_shared', NULL, 4),
  ('faith-picks', 'Faith Picks', 'Faith, belief and purpose', '#A78BFA', 'category', 'Faith', 5),
  ('technology-picks', 'Technology Picks', 'AI, gadgets and the future of the web', '#38BDF8', 'category', 'Technology', 6),
  ('business-picks', 'Business Picks', 'Startups, leadership and money moves', '#F59E0B', 'category', 'Business', 7)
ON CONFLICT (slug) DO NOTHING;

ALTER TABLE public.featured_collections ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "featured_collections_select_public" ON public.featured_collections;
CREATE POLICY "featured_collections_select_public" ON public.featured_collections
  FOR SELECT USING (true);
GRANT SELECT ON public.featured_collections TO anon, authenticated;

-- ── 5. discover_search: grouped, typo-tolerant search ──────────────────────
CREATE OR REPLACE FUNCTION public.discover_search(
  p_query text,
  p_limit integer DEFAULT 6,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_q text := lower(coalesce(trim(p_query), ''));
  v_like text := '%' || v_q || '%';
  v_sim real := 0.25;
BEGIN
  IF v_q = '' THEN RETURN '{}'::jsonb; END IF;

  RETURN jsonb_build_object(
    'podcasts', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
          AND (p."Title" ILIKE v_like OR p."Subtitle" ILIKE v_like
               OR p."Description" ILIKE v_like OR p."Tags"::text ILIKE v_like
               OR similarity(lower(p."Title"), v_q) >= v_sim)
        ORDER BY similarity(lower(p."Title"), v_q) DESC, p."TotalPlays" DESC
        LIMIT p_limit OFFSET p_offset
      ) t), '[]'::jsonb),
    'episodes', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT e."PublicId", e."Title", e."Duration", e."PublishedAt", e."PlayCount",
               e."PodcastId", p."PublicId" AS podcast_public_id, p."Title" AS podcast_title
        FROM public.episodes e
        JOIN public.podcasts p ON p."Id" = e."PodcastId"
        WHERE p."Status" = 'published' AND e."IsPublished"
          AND (e."Title" ILIKE v_like OR e."Description" ILIKE v_like
               OR similarity(lower(e."Title"), v_q) >= v_sim)
        ORDER BY similarity(lower(e."Title"), v_q) DESC, e."PublishedAt" DESC
        LIMIT p_limit OFFSET p_offset
      ) t), '[]'::jsonb),
    'creators', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT u.id AS user_id, u.full_name, u.username, u.avatar_url,
               coalesce(cp.is_verified, false) AS is_verified,
               coalesce(creator_stats.followers, 0) AS followers
        FROM public.users u
        LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
        LEFT JOIN (
          SELECT p."CreatorId", sum(p."FollowersCount") AS followers
          FROM public.podcasts p
          WHERE p."Status" = 'published'
          GROUP BY p."CreatorId"
        ) creator_stats ON creator_stats."CreatorId" = u.id
        WHERE u.role = 'creator'
          AND (u.full_name ILIKE v_like OR u.username ILIKE v_like
               OR similarity(lower(u.full_name), v_q) >= v_sim)
        ORDER BY similarity(lower(u.full_name), v_q) DESC, followers DESC
        LIMIT p_limit OFFSET p_offset
      ) t), '[]'::jsonb),
    'hashtags', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT h.tag, h.usage_count, h.trending_score
        FROM public.hashtags h
        WHERE h.tag ILIKE '%' || v_q || '%'
           OR similarity(h.tag, v_q) >= v_sim
        ORDER BY h.trending_score DESC, h.usage_count DESC
        LIMIT p_limit OFFSET p_offset
      ) t), '[]'::jsonb),
    'categories', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT c.slug, c.name, c.description, c.icon, c.color
        FROM public.categories c
        WHERE c.is_active AND (c.name ILIKE v_like OR c.description ILIKE v_like)
        ORDER BY c.sort_order
        LIMIT p_limit OFFSET p_offset
      ) t), '[]'::jsonb)
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.discover_search(text, integer, integer) TO anon, authenticated;

-- ── 6. Categories with live podcast counts ─────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_categories_with_counts()
RETURNS TABLE (
  slug text,
  name text,
  description text,
  icon text,
  color text,
  podcast_count bigint
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT c.slug, c.name, c.description, c.icon, c.color,
         (SELECT count(*) FROM public.podcasts p
           WHERE p."Status" = 'published' AND p."Category" = c.name) AS podcast_count
  FROM public.categories c
  WHERE c.is_active
  ORDER BY c.sort_order, c.name;
$$;

GRANT EXECUTE ON FUNCTION public.get_categories_with_counts() TO anon, authenticated;

-- ── 7. Distinct languages (filter options) ─────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_podcast_languages()
RETURNS TABLE (language text)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT DISTINCT p."Language" AS language
  FROM public.podcasts p
  WHERE p."Status" = 'published' AND p."Language" IS NOT NULL AND p."Language" <> ''
  ORDER BY language;
$$;

GRANT EXECUTE ON FUNCTION public.get_podcast_languages() TO anon, authenticated;

-- ── 8. Featured collections, resolved with podcasts ────────────────────────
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
        -- collection_type is CHECK-constrained to exactly the five known
        -- values, so no extra whitelist is needed here.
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
  ))) INTO result
  FROM public.featured_collections fc
  WHERE fc.is_active
  ORDER BY fc.sort_order, fc.id;

  RETURN COALESCE(result, '[]'::jsonb);
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_featured_collections() TO anon, authenticated;

-- ── 9. Trending hashtags (Trending Topics) ─────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_trending_hashtags(p_limit integer DEFAULT 10)
RETURNS TABLE (tag text, usage_count bigint, trending_score numeric)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT h.tag, h.usage_count, h.trending_score
  FROM public.hashtags h
  ORDER BY h.trending_score DESC, h.usage_count DESC
  LIMIT p_limit;
$$;

GRANT EXECUTE ON FUNCTION public.get_trending_hashtags(integer) TO anon, authenticated;

-- ── 10. Combinable filtered podcast query ──────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_filtered_podcasts(
  p_category text DEFAULT NULL,
  p_language text DEFAULT NULL,
  p_creator_name text DEFAULT NULL,
  p_hashtag text DEFAULT NULL,
  p_min_minutes integer DEFAULT NULL,
  p_max_minutes integer DEFAULT NULL,
  p_from timestamptz DEFAULT NULL,
  p_to timestamptz DEFAULT NULL,
  p_sort text DEFAULT 'popular',
  p_limit integer DEFAULT 30,
  p_offset integer DEFAULT 0
)
RETURNS SETOF public.podcasts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT p.*
  FROM public.podcasts p
  LEFT JOIN public.users u ON u.id = p."CreatorId"
  LEFT JOIN LATERAL (
    SELECT extract(epoch FROM e."Duration") / 60.0 AS minutes
    FROM public.episodes e
    WHERE e."PodcastId" = p."Id" AND e."IsPublished"
    ORDER BY e."PublishedAt" DESC
    LIMIT 1
  ) latest ON true
  WHERE p."Status" = 'published'
    AND (p_category IS NULL OR p."Category" = p_category)
    AND (p_language IS NULL OR p."Language" = p_language)
    AND (p_creator_name IS NULL OR u.full_name = p_creator_name)
    AND (p_hashtag IS NULL OR p_hashtag = ANY(p."Tags"))
    AND (p_min_minutes IS NULL OR latest.minutes IS NULL OR latest.minutes >= p_min_minutes)
    AND (p_max_minutes IS NULL OR latest.minutes IS NULL OR latest.minutes <= p_max_minutes)
    AND (p_from IS NULL OR p."PublishedAt" >= p_from)
    AND (p_to IS NULL OR p."PublishedAt" <= p_to)
  ORDER BY
    CASE WHEN p_sort = 'oldest' THEN extract(epoch FROM p."CreatedAt") END ASC,
    CASE WHEN p_sort = 'newest' THEN extract(epoch FROM p."CreatedAt") END DESC,
    CASE WHEN p_sort = 'popular' THEN p."TotalPlays" END DESC,
    p."TotalPlays" DESC
  LIMIT p_limit OFFSET p_offset;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_filtered_podcasts(text, text, text, text, integer, integer, timestamptz, timestamptz, text, integer, integer) TO anon, authenticated;

-- ── 11. Discovery shelves (newest / trending / popular / editors / recs) ───
CREATE OR REPLACE FUNCTION public.get_discover_shelves()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  result jsonb;
BEGIN
  SELECT jsonb_build_object(
    'newest', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
        ORDER BY p."CreatedAt" DESC
        LIMIT 8
      ) t), '[]'::jsonb),
    'trending', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
        ORDER BY p."TotalPlays" DESC
        LIMIT 8
      ) t), '[]'::jsonb),
    'popular', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
        ORDER BY p."FollowersCount" DESC, p."TotalPlays" DESC
        LIMIT 8
      ) t), '[]'::jsonb),
    'editors', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
        ORDER BY p."TotalPlays" DESC
        LIMIT 8
      ) t), '[]'::jsonb),
    'recommended', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT r.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.get_recommendations(8) r
        LEFT JOIN public.profiles pr ON pr.id = r."CreatorId"
      ) t
    ), '[]'::jsonb)
  ) INTO result;

  RETURN result;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_discover_shelves() TO anon, authenticated;

-- ── 12. Recommendations: add bookmarks + likes affinity ────────────────────
CREATE OR REPLACE FUNCTION public.get_recommendations(p_limit integer DEFAULT 12)
RETURNS SETOF public.podcasts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RETURN QUERY
      SELECT * FROM public.podcasts
      WHERE "Status" = 'published'
      ORDER BY "TotalPlays" DESC
      LIMIT p_limit;
    RETURN;
  END IF;

  RETURN QUERY
  WITH my_categories AS (
    SELECT p."Category" AS cat
    FROM public.listening_history lh
    JOIN public.podcasts p ON p."Id" = lh.podcast_id
    WHERE lh.user_id = v_uid
    UNION
    SELECT p."Category"
    FROM public.podcast_follows pf
    JOIN public.podcasts p ON p."Id" = pf.podcast_id
    WHERE pf.user_id = v_uid
    UNION
    SELECT p."Category"
    FROM public.bookmarks b
    JOIN public.podcasts p ON p."Id" = b.content_id
    WHERE b.user_id = v_uid AND b.content_type = 'podcast'
    UNION
    SELECT p."Category"
    FROM public.likes l
    JOIN public.podcasts p ON p."Id" = l.content_id
    WHERE l.user_id = v_uid AND l.content_type = 'podcast'
  ),
  listened AS (
    SELECT DISTINCT podcast_id FROM public.listening_history WHERE user_id = v_uid
  )
  SELECT p.*
  FROM public.podcasts p
  WHERE p."Status" = 'published'
    AND p."CreatorId" <> v_uid
    AND p."Id" NOT IN (SELECT podcast_id FROM listened)
    AND (
      NOT EXISTS (SELECT 1 FROM my_categories)
      OR p."Category" IN (SELECT cat FROM my_categories)
    )
  ORDER BY p."TotalPlays" DESC
  LIMIT p_limit;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_recommendations(integer) TO authenticated;

-- ── 13. Missing indexes ────────────────────────────────────────────────────
-- Typo-tolerant text search (pg_trgm GIN over lowercased text).
CREATE INDEX IF NOT EXISTS idx_podcasts_title_trgm
  ON public.podcasts USING gin (lower("Title") gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_podcasts_subtitle_trgm
  ON public.podcasts USING gin (lower(coalesce("Subtitle", '')) gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_episodes_title_trgm
  ON public.episodes USING gin (lower("Title") gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_profiles_name_trgm
  ON public.profiles USING gin (lower(display_name) gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_profiles_username_trgm
  ON public.profiles USING gin (lower(coalesce(username, '')) gin_trgm_ops);

-- Filtered feed hot paths.
CREATE INDEX IF NOT EXISTS idx_podcasts_status_language
  ON public.podcasts ("Status", "Language");
CREATE INDEX IF NOT EXISTS idx_podcasts_status_creator
  ON public.podcasts ("Status", "CreatorId");
CREATE INDEX IF NOT EXISTS idx_podcasts_status_created
  ON public.podcasts ("Status", "CreatedAt" DESC);
CREATE INDEX IF NOT EXISTS idx_episodes_podcast_publishedat
  ON public.episodes ("PodcastId", "IsPublished", "PublishedAt" DESC);

-- ── 14. Realtime publication for Discover ──────────────────────────────────
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'hashtags') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.hashtags;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'featured_collections') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.featured_collections;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'categories') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.categories;
    END IF;
  END IF;
END;
$$;
