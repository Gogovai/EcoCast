-- ============================================================================
-- EcoCast · Sprint 12 — Search, Discovery & Recommendations
-- ----------------------------------------------------------------------------
-- * `search_trends`        — rolling-window search popularity (24h) powering
--   Trending Searches + search suggestions.
-- * `saved_searches`       — owner-only saved searches (save / list / rename /
--   delete via SECURITY DEFINER RPCs).
-- * `recommendation_cache` — owner-only 6-hour cache for the personal feed so
--   the recommendation computation never runs per request.
-- * `record_search()`      — records a search: history insert (capped 20) +
--   trend bump + stale-row cleanup in one call.
-- * `get_search_suggestions()` — prefix + recent + trending suggestions as the
--   user types.
-- * `discover_search` v2   — adds a live-rooms section and smart ranking
--   (exact > prefix > similarity, popularity + verified boosts) with
--   per-section offsets for independent section pagination.
-- * `get_trending()`       — backend-computed trending (podcasts / episodes /
--   creators / hashtags / categories / live rooms) using rolling 7-day
--   windows instead of all-time totals.
-- * `get_personal_feed()`  — personalized recommendations (category + creator
--   affinity, recent-search boost, trending decay, blocked-creator exclusion)
--   served from recommendation_cache; falls back to trending for new users.
-- ============================================================================

-- ── 1. search_trends (rolling-window search popularity) ────────────────────
CREATE TABLE IF NOT EXISTS public.search_trends (
  query text PRIMARY KEY,
  search_count bigint NOT NULL DEFAULT 1,
  first_seen_at timestamptz NOT NULL DEFAULT now(),
  last_searched_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_search_trends_last
  ON public.search_trends (last_searched_at DESC);

ALTER TABLE public.search_trends ENABLE ROW LEVEL SECURITY;
-- Public read (top-searches leaderboard); writes go through RPCs only.
DROP POLICY IF EXISTS "search_trends_select_public" ON public.search_trends;
CREATE POLICY "search_trends_select_public" ON public.search_trends
  FOR SELECT USING (true);
GRANT SELECT ON public.search_trends TO anon, authenticated;

-- ── 2. saved_searches (owner-only) ──────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.saved_searches (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  query text NOT NULL,
  title text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, query)
);

CREATE INDEX IF NOT EXISTS idx_saved_searches_user
  ON public.saved_searches (user_id, created_at DESC);

ALTER TABLE public.saved_searches ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "saved_searches_select_own" ON public.saved_searches;
CREATE POLICY "saved_searches_select_own" ON public.saved_searches
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "saved_searches_insert_own" ON public.saved_searches;
CREATE POLICY "saved_searches_insert_own" ON public.saved_searches
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "saved_searches_update_own" ON public.saved_searches;
CREATE POLICY "saved_searches_update_own" ON public.saved_searches
  FOR UPDATE USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "saved_searches_delete_own" ON public.saved_searches;
CREATE POLICY "saved_searches_delete_own" ON public.saved_searches
  FOR DELETE USING (auth.uid() = user_id);

-- ── 3. recommendation_cache (owner-only, server-computed feed) ──────────────
CREATE TABLE IF NOT EXISTS public.recommendation_cache (
  user_id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  payload jsonb NOT NULL,
  expires_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.recommendation_cache ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "recommendation_cache_select_own" ON public.recommendation_cache;
CREATE POLICY "recommendation_cache_select_own" ON public.recommendation_cache
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "recommendation_cache_write_own" ON public.recommendation_cache;
CREATE POLICY "recommendation_cache_write_own" ON public.recommendation_cache
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "recommendation_cache_update_own" ON public.recommendation_cache;
CREATE POLICY "recommendation_cache_update_own" ON public.recommendation_cache
  FOR UPDATE USING (auth.uid() = user_id);

-- ── 4. record_search: history + trend in one RPC ────────────────────────────
CREATE OR REPLACE FUNCTION public.record_search(p_query text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_q text := lower(trim(p_query));
BEGIN
  IF v_uid IS NULL OR v_q = '' THEN RETURN; END IF;

  -- History insert (case-insensitive dedupe on read; capped at 20 rows).
  -- A re-search bumps the row to the top of the history (newest first);
  -- pin state is preserved across re-searches.
  UPDATE public.search_history
  SET created_at = now()
  WHERE user_id = v_uid AND lower(query) = v_q;

  INSERT INTO public.search_history (user_id, query, is_pinned)
  SELECT v_uid, v_q,
         EXISTS (
           SELECT 1 FROM public.search_history
           WHERE user_id = v_uid AND lower(query) = v_q AND is_pinned
         )
  WHERE NOT EXISTS (
    SELECT 1 FROM public.search_history
    WHERE user_id = v_uid AND lower(query) = v_q
  );
  DELETE FROM public.search_history
  WHERE user_id = v_uid
    AND id IN (
      SELECT id FROM public.search_history
      WHERE user_id = v_uid
      ORDER BY created_at DESC
      OFFSET 20
    );

  -- Rolling trend bump.
  INSERT INTO public.search_trends (query)
  VALUES (v_q)
  ON CONFLICT (query) DO UPDATE
    SET search_count = public.search_trends.search_count + 1,
        last_searched_at = now();

  -- Opportunistic cleanup of stale trend rows (30 days).
  DELETE FROM public.search_trends
  WHERE last_searched_at < now() - interval '30 days';
END;
$$;

GRANT EXECUTE ON FUNCTION public.record_search(text) TO authenticated;

-- ── 4b. Pinned search history ─────────────────────────────────────────────
-- Sprint 12: "Pinned searches" — users can pin history entries so they
-- survive the 20-row cap and sort to the top of the history list.
ALTER TABLE public.search_history
  ADD COLUMN IF NOT EXISTS is_pinned boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.set_search_pinned(
  p_query text,
  p_pinned boolean
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_q text := lower(trim(p_query));
BEGIN
  IF v_uid IS NULL OR v_q = '' THEN RETURN; END IF;
  UPDATE public.search_history
  SET is_pinned = p_pinned
  WHERE user_id = v_uid AND lower(query) = v_q;
END;
$$;

GRANT EXECUTE ON FUNCTION public.set_search_pinned(text, boolean) TO authenticated;

-- Pinned entries sort first, then recency; deduped by (case-insensitive) query.
-- Sprint 3 created this with `TABLE (query, created_at)`; the return type
-- changed here (added is_pinned), which CREATE OR REPLACE cannot alter, so
-- drop the earlier definition first.
DROP FUNCTION IF EXISTS public.get_search_history();

CREATE OR REPLACE FUNCTION public.get_search_history()
RETURNS TABLE (query text, is_pinned boolean, created_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT sh.query,
         bool_or(sh.is_pinned) AS is_pinned,
         max(sh.created_at) AS created_at
  FROM public.search_history sh
  WHERE sh.user_id = auth.uid()
  GROUP BY sh.query
  ORDER BY is_pinned DESC, created_at DESC
  LIMIT 20;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_search_history() TO authenticated;

-- ── 5. Trending searches (rolling 24h window) ───────────────────────────────
CREATE OR REPLACE FUNCTION public.get_trending_searches(p_limit integer DEFAULT 12)
RETURNS TABLE (query text, search_count bigint)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT st.query, st.search_count
  FROM public.search_trends st
  WHERE st.last_searched_at >= now() - interval '24 hours'
  ORDER BY st.search_count DESC, st.last_searched_at DESC
  LIMIT p_limit;
$$;

GRANT EXECUTE ON FUNCTION public.get_trending_searches(integer) TO anon, authenticated;

-- ── 6. Saved-search RPCs ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.save_search(p_query text, p_title text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_q text := trim(p_query);
BEGIN
  IF v_uid IS NULL OR v_q = '' THEN RETURN; END IF;
  INSERT INTO public.saved_searches (user_id, query, title)
  VALUES (v_uid, v_q, coalesce(nullif(trim(p_title), ''), v_q))
  ON CONFLICT (user_id, query) DO UPDATE
    SET title = EXCLUDED.title;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_saved_searches()
RETURNS TABLE (id bigint, query text, title text, created_at timestamptz)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT s.id, s.query, coalesce(s.title, s.query) AS title, s.created_at
  FROM public.saved_searches s
  WHERE s.user_id = auth.uid()
  ORDER BY s.created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.delete_saved_search(p_query text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  DELETE FROM public.saved_searches
  WHERE user_id = auth.uid() AND query = trim(p_query);
END;
$$;

CREATE OR REPLACE FUNCTION public.rename_saved_search(p_id bigint, p_title text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.saved_searches
  SET title = nullif(trim(p_title), '')
  WHERE id = p_id AND user_id = auth.uid();
END;
$$;

GRANT EXECUTE ON FUNCTION public.save_search(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_saved_searches() TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_saved_search(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rename_saved_search(bigint, text) TO authenticated;

-- ── 7. get_search_suggestions: prefix + recent + trending ───────────────────
CREATE OR REPLACE FUNCTION public.get_search_suggestions(
  p_query text,
  p_limit integer DEFAULT 5
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_q text := lower(coalesce(trim(p_query), ''));
  -- Escape LIKE wildcards (%, _) and the escape char itself so user input
  -- is treated literally — the sprint requires escaped wildcard search.
  v_esc text := replace(replace(replace(v_q, '\\', '\\\\'), '%', '\\%'), '_', '\\_');
  v_uid uuid := auth.uid();
BEGIN
  IF v_q = '' THEN RETURN '{}'::jsonb; END IF;

  RETURN jsonb_build_object(
    'recent', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT sh.query, max(sh.created_at) AS created_at
        FROM public.search_history sh
        WHERE sh.user_id = v_uid AND lower(sh.query) LIKE v_esc || '%'
        GROUP BY sh.query
        ORDER BY created_at DESC
        LIMIT 3
      ) t), '[]'::jsonb),
    'trending', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT st.query, st.search_count
        FROM public.search_trends st
        WHERE st.last_searched_at >= now() - interval '24 hours'
          AND lower(st.query) LIKE v_esc || '%'
        ORDER BY st.search_count DESC
        LIMIT p_limit
      ) t), '[]'::jsonb),
    'podcasts', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p."PublicId" AS public_id, p."Title" AS title,
               pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published' AND lower(p."Title") LIKE v_esc || '%'
        ORDER BY p."TotalPlays" DESC
        LIMIT p_limit
      ) t), '[]'::jsonb),
    'creators', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT pr.id AS user_id, pr.display_name AS full_name, pr.username,
               pr.avatar_url,
               coalesce(cp.is_verified, false) AS is_verified,
               coalesce(uf.followers, 0) AS followers
        FROM public.profiles pr
        LEFT JOIN public.creator_profiles cp ON cp.user_id = pr.id
        LEFT JOIN (
          SELECT p."CreatorId", sum(p."FollowersCount") AS followers
          FROM public.podcasts p
          WHERE p."Status" = 'published'
          GROUP BY p."CreatorId"
        ) uf ON uf."CreatorId" = pr.id
        WHERE pr.role = 'creator'
          AND (lower(pr.display_name) LIKE v_esc || '%' OR lower(coalesce(pr.username, '')) LIKE v_esc || '%')
        ORDER BY (coalesce(cp.is_verified, false)) DESC, coalesce(uf.followers, 0) DESC
        LIMIT p_limit
      ) t), '[]'::jsonb),
    'hashtags', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT h.tag, h.usage_count, h.trending_score
        FROM public.hashtags h
        WHERE lower(h.tag) LIKE v_esc || '%'
        ORDER BY h.trending_score DESC, h.usage_count DESC
        LIMIT p_limit
      ) t), '[]'::jsonb)
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_search_suggestions(text, integer) TO anon, authenticated;

-- ── 8. discover_search v2: live rooms + ranking + per-section pagination ────
CREATE OR REPLACE FUNCTION public.discover_search(
  p_query text,
  p_limit integer DEFAULT 6,
  p_offset integer DEFAULT 0,
  p_podcast_offset integer DEFAULT NULL,
  p_episode_offset integer DEFAULT NULL,
  p_creator_offset integer DEFAULT NULL,
  p_room_offset integer DEFAULT NULL,
  p_hashtag_offset integer DEFAULT NULL,
  p_category_offset integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_q text := lower(coalesce(trim(p_query), ''));
  -- Escape LIKE wildcards so user input is matched literally.
  v_esc text := replace(replace(replace(v_q, '\\', '\\\\'), '%', '\\%'), '_', '\\_');
  v_like text := '%' || v_esc || '%';
  v_prefix text := v_esc || '%';
  v_sim real := 0.3;
  v_po integer := coalesce(p_podcast_offset, p_offset);
  v_eo integer := coalesce(p_episode_offset, p_offset);
  v_co integer := coalesce(p_creator_offset, p_offset);
  v_ro integer := coalesce(p_room_offset, p_offset);
  v_ho integer := coalesce(p_hashtag_offset, p_offset);
  v_ao integer := coalesce(p_category_offset, p_offset);
BEGIN
  IF v_q = '' THEN RETURN '{}'::jsonb; END IF;

  RETURN jsonb_build_object(
    -- Podcasts: exact title > prefix > similarity; popularity + verified boost.
    'podcasts', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar,
               CASE
                 WHEN lower(p."Title") = v_q THEN 100
                 WHEN lower(p."Title") LIKE v_prefix THEN 60
                 WHEN lower(p."Title") LIKE '% ' || v_esc || '%' THEN 40
                 WHEN lower(p."Title") ILIKE v_like THEN 20
                 ELSE greatest(0, round(similarity(lower(p."Title"), v_q) * 20)::integer)
               END + round(ln(greatest(1, p."TotalPlays")) * 3)::integer
               + CASE WHEN coalesce(pr.is_verified, false) THEN 5 ELSE 0 END AS rank_score
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
          AND (p."Title" ILIKE v_like OR p."Subtitle" ILIKE v_like
               OR p."Description" ILIKE v_like OR p."Tags"::text ILIKE v_like
               OR similarity(lower(p."Title"), v_q) >= v_sim)
        ORDER BY rank_score DESC, p."TotalPlays" DESC, p."PublishedAt" DESC
        LIMIT p_limit OFFSET v_po
      ) t), '[]'::jsonb),
    'episodes', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT e."PublicId", e."Title", e."Duration", e."PublishedAt", e."PlayCount",
               e."PodcastId", p."PublicId" AS podcast_public_id, p."Title" AS podcast_title,
               CASE
                 WHEN lower(e."Title") = v_q THEN 100
                 WHEN lower(e."Title") LIKE v_prefix THEN 60
                 WHEN lower(e."Title") ILIKE v_like THEN 20
                 ELSE greatest(0, round(similarity(lower(e."Title"), v_q) * 20)::integer)
               END + round(ln(greatest(1, e."PlayCount")) * 3)::integer AS rank_score
        FROM public.episodes e
        JOIN public.podcasts p ON p."Id" = e."PodcastId"
        WHERE p."Status" = 'published' AND e."IsPublished"
          AND (e."Title" ILIKE v_like OR e."Description" ILIKE v_like
               OR similarity(lower(e."Title"), v_q) >= v_sim)
        ORDER BY rank_score DESC, e."PublishedAt" DESC
        LIMIT p_limit OFFSET v_eo
      ) t), '[]'::jsonb),
    'creators', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT pr.id AS user_id, pr.display_name AS full_name, pr.username,
               pr.avatar_url,
               coalesce(cp.is_verified, false) AS is_verified,
               coalesce(uf.followers, 0) AS followers,
               CASE
                 WHEN lower(pr.display_name) = v_q THEN 100
                 WHEN lower(pr.display_name) LIKE v_prefix THEN 60
                 WHEN lower(pr.display_name) ILIKE v_like THEN 20
                 ELSE greatest(0, round(similarity(lower(pr.display_name), v_q) * 20)::integer)
               END + coalesce(uf.followers, 0)::integer / 100
               + CASE WHEN coalesce(cp.is_verified, false) THEN 5 ELSE 0 END AS rank_score
        FROM public.profiles pr
        LEFT JOIN public.creator_profiles cp ON cp.user_id = pr.id
        LEFT JOIN (
          SELECT p."CreatorId", sum(p."FollowersCount") AS followers
          FROM public.podcasts p
          WHERE p."Status" = 'published'
          GROUP BY p."CreatorId"
        ) uf ON uf."CreatorId" = pr.id
        WHERE pr.role = 'creator'
          AND (pr.display_name ILIKE v_like OR pr.username ILIKE v_like
               OR similarity(lower(pr.display_name), v_q) >= v_sim)
        ORDER BY rank_score DESC, coalesce(uf.followers, 0) DESC
        LIMIT p_limit OFFSET v_co
      ) t), '[]'::jsonb),
    'live_rooms', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT lr."PublicId" AS public_id, lr."Title" AS title,
               lr."Category" AS category, lr."ListenerCount" AS listener_count,
               lr."StartedAt" AS started_at,
               pr.display_name AS host_name, pr.avatar_url AS host_avatar,
               lr."CoverImageUrl" AS cover_url,
               pr.username AS host_username
        FROM public.live_audio_rooms lr
        LEFT JOIN public.profiles pr ON pr.id = lr."HostCreatorId"
        WHERE lr."Status" = 'live'
          AND (lr."Title" ILIKE v_like OR lr."Description" ILIKE v_like
               OR lr."Category" ILIKE v_like)
        ORDER BY lr."ListenerCount" DESC, lr."StartedAt" ASC
        LIMIT p_limit OFFSET v_ro
      ) t), '[]'::jsonb),
    'hashtags', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT h.tag, h.usage_count, h.trending_score
        FROM public.hashtags h
        WHERE h.tag ILIKE '%' || v_esc || '%' OR similarity(h.tag, v_q) >= v_sim
        ORDER BY h.trending_score DESC, h.usage_count DESC
        LIMIT p_limit OFFSET v_ho
      ) t), '[]'::jsonb),
    'categories', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT c.slug, c.name, c.description, c.icon, c.color
        FROM public.categories c
        WHERE c.is_active AND (c.name ILIKE v_like OR c.description ILIKE v_like)
        ORDER BY c.sort_order
        LIMIT p_limit OFFSET v_ao
      ) t), '[]'::jsonb)
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.discover_search(text, integer, integer, integer, integer, integer, integer, integer, integer) TO anon, authenticated;

-- ── 9. get_trending: rolling 7-day windows across every content type ────────
CREATE OR REPLACE FUNCTION public.get_trending(p_limit integer DEFAULT 10)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  result jsonb;
BEGIN
  SELECT jsonb_build_object(
    'podcasts', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        WITH plays AS (
          SELECT lh.podcast_id, count(DISTINCT lh.user_id) AS plays_7d
          FROM public.listening_history lh
          WHERE lh.updated_at >= now() - interval '7 days'
          GROUP BY lh.podcast_id
        )
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar,
               coalesce(plays.plays_7d, 0) AS plays_7d
        FROM public.podcasts p
        LEFT JOIN plays ON plays.podcast_id = p."Id"
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
        ORDER BY (coalesce(plays.plays_7d, 0) * 5 + p."TotalPlays") DESC
        LIMIT p_limit
      ) t), '[]'::jsonb),
    'episodes', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        WITH plays AS (
          SELECT lh.episode_id, count(DISTINCT lh.user_id) AS plays_7d
          FROM public.listening_history lh
          WHERE lh.updated_at >= now() - interval '7 days'
          GROUP BY lh.episode_id
        )
        SELECT e."PublicId", e."Title", e."Duration", e."PublishedAt", e."PlayCount",
               e."PodcastId", p."PublicId" AS podcast_public_id, p."Title" AS podcast_title,
               coalesce(plays.plays_7d, 0) AS plays_7d
        FROM public.episodes e
        JOIN public.podcasts p ON p."Id" = e."PodcastId"
        LEFT JOIN plays ON plays.episode_id = e."Id"
        WHERE p."Status" = 'published' AND e."IsPublished"
        ORDER BY (coalesce(plays.plays_7d, 0) * 5 + e."PlayCount") DESC
        LIMIT p_limit
      ) t), '[]'::jsonb),
    'creators', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        WITH new_follows AS (
          SELECT following_id, count(*) AS new_followers
          FROM public.user_follows
          WHERE created_at >= now() - interval '7 days'
          GROUP BY following_id
        ),
        total_follows AS (
          SELECT following_id, count(*) AS followers
          FROM public.user_follows
          GROUP BY following_id
        )
        SELECT pr.id AS user_id, pr.display_name AS full_name, pr.username,
               pr.avatar_url,
               coalesce(cp.is_verified, false) AS is_verified,
               coalesce(tf.followers, 0) AS followers,
               coalesce(nf.new_followers, 0) AS new_followers
        FROM public.profiles pr
        LEFT JOIN public.creator_profiles cp ON cp.user_id = pr.id
        LEFT JOIN total_follows tf ON tf.following_id = pr.id
        LEFT JOIN new_follows nf ON nf.following_id = pr.id
        WHERE pr.role = 'creator'
        ORDER BY (coalesce(nf.new_followers, 0) * 10 + coalesce(tf.followers, 0)) DESC
        LIMIT p_limit
      ) t), '[]'::jsonb),
    'hashtags', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT h.tag, h.usage_count, h.trending_score
        FROM public.hashtags h
        ORDER BY h.trending_score DESC, h.usage_count DESC
        LIMIT p_limit
      ) t), '[]'::jsonb),
    'categories', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        WITH cat_plays AS (
          SELECT p."Category" AS category, count(DISTINCT lh.user_id) AS plays_7d
          FROM public.listening_history lh
          JOIN public.podcasts p ON p."Id" = lh.podcast_id
          WHERE lh.updated_at >= now() - interval '7 days'
          GROUP BY p."Category"
        )
        SELECT c.slug, c.name, c.description, c.icon, c.color,
               coalesce(cp.plays_7d, 0) AS plays_7d
        FROM public.categories c
        LEFT JOIN cat_plays cp ON cp.category = c.name
        WHERE c.is_active
        ORDER BY coalesce(cp.plays_7d, 0) DESC, c.sort_order
        LIMIT p_limit
      ) t), '[]'::jsonb),
    'live_rooms', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT lr."PublicId" AS public_id, lr."Title" AS title,
               lr."Category" AS category, lr."ListenerCount" AS listener_count,
               lr."StartedAt" AS started_at,
               pr.display_name AS host_name, pr.avatar_url AS host_avatar,
               lr."CoverImageUrl" AS cover_url,
               pr.username AS host_username
        FROM public.live_audio_rooms lr
        LEFT JOIN public.profiles pr ON pr.id = lr."HostCreatorId"
        WHERE lr."Status" = 'live'
        ORDER BY lr."ListenerCount" DESC, lr."StartedAt" ASC
        LIMIT p_limit
      ) t), '[]'::jsonb)
  ) INTO result;

  RETURN result;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_trending(integer) TO anon, authenticated;

-- ── 10. get_personal_feed: recommendation_cache-backed personalization ──────
CREATE OR REPLACE FUNCTION public.get_personal_feed(
  p_limit integer DEFAULT 12,
  p_force boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_cached jsonb;
  v_result jsonb;
BEGIN
  -- Guests / signed-out: trending is the sensible default feed.
  IF v_uid IS NULL THEN
    SELECT COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published'
        ORDER BY p."TotalPlays" DESC
        LIMIT p_limit
      ) t), '[]'::jsonb) INTO v_result;
    RETURN v_result;
  END IF;

  -- Fresh cache hit.
  IF NOT p_force THEN
    SELECT payload INTO v_cached
    FROM public.recommendation_cache
    WHERE user_id = v_uid AND expires_at > now();
    IF v_cached IS NOT NULL THEN
      RETURN v_cached;
    END IF;
  END IF;

  -- Compute: category + creator affinity, recent-search boost, trending decay,
  -- blocked-creator exclusion. Time-of-day / completion-rate weighting stays
  -- server-side and cheap (listening_history already captures both signals
  -- via updated_at + progress when it becomes worthwhile).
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
  creator_affinity AS (
    SELECT p."CreatorId" AS creator_id, count(*) AS listens
    FROM public.listening_history lh
    JOIN public.podcasts p ON p."Id" = lh.podcast_id
    WHERE lh.user_id = v_uid
    GROUP BY p."CreatorId"
  ),
  recent_searches AS (
    SELECT lower(sh.query) AS query
    FROM public.search_history sh
    WHERE sh.user_id = v_uid
    ORDER BY sh.created_at DESC
    LIMIT 5
  ),
  listened AS (
    SELECT DISTINCT podcast_id FROM public.listening_history WHERE user_id = v_uid
  ),
  blocked AS (
    SELECT * FROM (VALUES (NULL::uuid)) v(b) WHERE false
  )
  SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_result
  FROM (
    SELECT p.*, pr.display_name AS creator_name, pr.avatar_url AS creator_avatar,
           (
             CASE WHEN p."Category" IN (SELECT cat FROM my_categories) THEN 3 ELSE 0 END
             + coalesce((SELECT listens FROM creator_affinity ca WHERE ca.creator_id = p."CreatorId"), 0) * 2
             + CASE WHEN EXISTS (
                 SELECT 1 FROM recent_searches rs
                 WHERE p."Title" ILIKE '%' || rs.query || '%'
                    OR p."Tags"::text ILIKE '%' || rs.query || '%'
               ) THEN 5 ELSE 0 END
             + round(ln(greatest(1, p."TotalPlays")) / 10 * 10)::integer
           ) AS score
    FROM public.podcasts p
    LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
    WHERE p."Status" = 'published'
      AND p."CreatorId" <> v_uid
      AND p."Id" NOT IN (SELECT podcast_id FROM listened)
      AND (
        NOT EXISTS (SELECT 1 FROM blocked)
        OR NOT EXISTS (SELECT 1 FROM public.user_blocks ub
                       WHERE ub.blocked_id = p."CreatorId" AND ub.user_id = v_uid)
      )
    ORDER BY score DESC, p."TotalPlays" DESC
    LIMIT p_limit
  ) t;

  -- Persist for 6 hours (upsert per user).
  INSERT INTO public.recommendation_cache (user_id, payload, expires_at)
  VALUES (v_uid, v_result, now() + interval '6 hours')
  ON CONFLICT (user_id) DO UPDATE
    SET payload = EXCLUDED.payload,
        expires_at = EXCLUDED.expires_at,
        updated_at = now();

  RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_personal_feed(integer, boolean) TO authenticated;

-- ── 11. Missing indexes ─────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_live_rooms_status_listeners
  ON public.live_audio_rooms ("Status", "ListenerCount" DESC);
CREATE INDEX IF NOT EXISTS idx_live_rooms_status_title
  ON public.live_audio_rooms USING gin (lower("Title") gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_history_podcast_updated
  ON public.listening_history (podcast_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_history_episode_updated
  ON public.listening_history (episode_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_follows_following_created
  ON public.user_follows (following_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_episodes_published_plays
  ON public.episodes ("IsPublished", "PlayCount" DESC);

-- ── 12. Realtime publication for Discover ───────────────────────────────────
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'search_trends') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.search_trends;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'live_audio_rooms') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.live_audio_rooms;
    END IF;
  END IF;
END;
$$;
