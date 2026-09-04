-- ============================================================================
-- EcoCast · Sprint 2 — Home Dashboard backend support
-- ----------------------------------------------------------------------------
-- * `get_popular_creators`  — real creator ranking (followers / plays / likes /
--   recency) for the Home "Popular Creators" section. SECURITY DEFINER because
--   `users` RLS is owner-only; public identity fields are exposed via the
--   profiles table but ranking needs the creator rows themselves.
-- * `get_recommendations`   — personalized feed built from the listener's own
--   listening history + followed podcasts (category affinity), excluding what
--   they already listened to. Falls back to trending for new users.
-- * Missing indexes for the Home hot paths (notifications badge, continue
--   listening, trending, live rooms, follows).
-- * Adds the Home-relevant tables to the `supabase_realtime` publication so
--   the app receives live updates (unread badge, live rooms, continue
--   listening).
-- ============================================================================

-- ── 1. Popular creators ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_popular_creators(p_limit integer DEFAULT 12)
RETURNS TABLE (
  user_id uuid,
  full_name text,
  username text,
  avatar_url text,
  is_verified boolean,
  podcast_count bigint,
  total_plays bigint,
  followers bigint,
  likes bigint,
  last_activity timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  WITH creator_stats AS (
    SELECT p."CreatorId" AS creator_id,
           count(DISTINCT p."Id")::bigint AS podcast_count,
           coalesce(sum(p."TotalPlays"), 0)::bigint AS total_plays,
           coalesce(sum(p."FollowersCount"), 0)::bigint AS followers
    FROM public.podcasts p
    WHERE p."Status" = 'published'
    GROUP BY p."CreatorId"
  ),
  creator_likes AS (
    SELECT p."CreatorId" AS creator_id, count(l.id)::bigint AS likes
    FROM public.likes l
    JOIN public.podcasts p ON p."Id" = l.content_id
    WHERE l.content_type = 'podcast'
    GROUP BY p."CreatorId"
  )
  SELECT u.id,
         u.full_name,
         u.username,
         u.avatar_url,
         coalesce(cp.is_verified, false),
         cs.podcast_count,
         cs.total_plays,
         cs.followers,
         coalesce(cl.likes, 0),
         (SELECT max(e."PublishedAt")
            FROM public.episodes e
            JOIN public.podcasts pp ON pp."Id" = e."PodcastId"
           WHERE pp."CreatorId" = u.id)
  FROM public.users u
  JOIN creator_stats cs ON cs.creator_id = u.id
  LEFT JOIN creator_likes cl ON cl.creator_id = u.id
  LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
  WHERE u.role = 'creator'
  ORDER BY cs.followers DESC, cs.total_plays DESC, cs.podcast_count DESC
  LIMIT p_limit;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_popular_creators(integer) TO anon, authenticated;

-- ── 2. Personalized recommendations ────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_recommendations(p_limit integer DEFAULT 12)
RETURNS SETOF public.podcasts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  -- New / anonymous users get the trending feed as a sensible default.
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
    -- Categories the listener actually engages with (history + followed).
    SELECT p."Category" AS cat
    FROM public.listening_history lh
    JOIN public.podcasts p ON p."Id" = lh.podcast_id
    WHERE lh.user_id = v_uid
    UNION
    SELECT p."Category"
    FROM public.podcast_follows pf
    JOIN public.podcasts p ON p."Id" = pf.podcast_id
    WHERE pf.user_id = v_uid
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

-- ── 3. Missing indexes for Home hot paths ──────────────────────────────────
-- Notifications unread badge.
CREATE INDEX IF NOT EXISTS idx_notifications_user_unread
  ON public.notifications (user_id, is_read DESC, created_at DESC);

-- Continue-listening range query (progress BETWEEN 0 AND 1).
CREATE INDEX IF NOT EXISTS idx_history_user_progress
  ON public.listening_history (user_id, progress);

-- Trending / category browse.
CREATE INDEX IF NOT EXISTS idx_podcasts_status_plays
  ON public.podcasts ("Status", "TotalPlays" DESC);
CREATE INDEX IF NOT EXISTS idx_podcasts_status_category
  ON public.podcasts ("Status", "Category");

-- Live Now ordering.
CREATE INDEX IF NOT EXISTS idx_rooms_status_listeners
  ON public.live_audio_rooms ("Status", "ListenerCount" DESC);

-- Episodes per podcast (continue-listening hydration).
CREATE INDEX IF NOT EXISTS idx_episodes_podcast_published
  ON public.episodes ("PodcastId", "IsPublished", "PublishedAt" DESC);

-- Follow graph lookups (popularity counts + following feeds).
CREATE INDEX IF NOT EXISTS idx_user_follows_follower
  ON public.user_follows (follower_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_user_follows_following
  ON public.user_follows (following_id);

-- ── 4. Realtime publication for Home ───────────────────────────────────────
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'notifications') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'live_audio_rooms') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.live_audio_rooms;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'listening_history') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.listening_history;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables
                   WHERE pubname = 'supabase_realtime' AND tablename = 'user_follows') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.user_follows;
    END IF;
  END IF;
END;
$$;
