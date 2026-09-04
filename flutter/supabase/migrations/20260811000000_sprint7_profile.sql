-- EcoCast Sprint 7: Profile (Listener & Creator).
--
-- Adds the server-side operations the Profile module needs that were missing:
--   • user_blocks / user_reports  – block & report another user (owner-scoped)
--   • get_profile_stats           – one-call backend stats for any profile
--   • search_profiles             – username / display-name search with counts
--   • get_followers / get_following – paginated profile lists for the sheets
-- plus the missing indexes and grants. `user_follows` realtime was already
-- published in Sprint 2; `profiles` / `creator_profiles` are public-read.

-- ── 1. user_blocks ───────────────────────────────────────────────────────
-- Blocking is one-directional and private: the blocker inserts/deletes their
-- own rows; a blocked user may read that they were blocked (so the app can
-- show the "blocked" state and stop following that person).
CREATE TABLE IF NOT EXISTS public.user_blocks (
  blocker_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  blocked_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);

CREATE INDEX IF NOT EXISTS idx_user_blocks_blocker
  ON public.user_blocks (blocker_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked
  ON public.user_blocks (blocked_id);

ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_blocks_select_blocker" ON public.user_blocks;
CREATE POLICY "user_blocks_select_blocker" ON public.user_blocks
  FOR SELECT TO authenticated
  USING (blocker_id = auth.uid());
DROP POLICY IF EXISTS "user_blocks_select_blocked" ON public.user_blocks;
CREATE POLICY "user_blocks_select_blocked" ON public.user_blocks
  FOR SELECT TO authenticated
  USING (blocked_id = auth.uid());
DROP POLICY IF EXISTS "user_blocks_insert_own" ON public.user_blocks;
CREATE POLICY "user_blocks_insert_own" ON public.user_blocks
  FOR INSERT TO authenticated
  WITH CHECK (blocker_id = auth.uid());
DROP POLICY IF EXISTS "user_blocks_delete_own" ON public.user_blocks;
CREATE POLICY "user_blocks_delete_own" ON public.user_blocks
  FOR DELETE TO authenticated
  USING (blocker_id = auth.uid());

GRANT SELECT, INSERT, DELETE ON public.user_blocks TO authenticated;
GRANT ALL ON public.user_blocks TO service_role;

-- ── 2. user_reports ──────────────────────────────────────────────────────
-- One report per (reporter, reported) pair; reporters can see their own
-- submissions. No self-reports.
CREATE TABLE IF NOT EXISTS public.user_reports (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  reporter_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  reported_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  reason text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (reporter_id, reported_id),
  CHECK (reporter_id <> reported_id)
);

CREATE INDEX IF NOT EXISTS idx_user_reports_reported
  ON public.user_reports (reported_id, created_at DESC);

ALTER TABLE public.user_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_reports_select_own" ON public.user_reports;
CREATE POLICY "user_reports_select_own" ON public.user_reports
  FOR SELECT TO authenticated USING (reporter_id = auth.uid());
DROP POLICY IF EXISTS "user_reports_insert_own" ON public.user_reports;
CREATE POLICY "user_reports_insert_own" ON public.user_reports
  FOR INSERT TO authenticated
  WITH CHECK (reporter_id = auth.uid());

GRANT SELECT, INSERT ON public.user_reports TO authenticated;
GRANT ALL ON public.user_reports TO service_role;

-- ── 3. get_profile_stats ────────────────────────────────────────────────
-- Returns the full stat set for a profile (its owner or any public viewer):
--   followers / following          – from user_follows
--   podcasts / episodes_published / plays / likes / live_sessions – creator
--   hours_listened / episodes_played – listening history (owner-visible)
--   playlists                      – public + private count (counts only)
CREATE OR REPLACE FUNCTION public.get_profile_stats(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_followers int;
  v_following int;
  v_podcasts int;
  v_episodes_published int;
  v_plays bigint;
  v_hours_listened bigint;
  v_playlists int;
  v_likes int;
  v_live_sessions int;
  v_episodes_played int;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT count(*) INTO v_followers
  FROM public.user_follows WHERE following_id = p_user_id;

  SELECT count(*) INTO v_following
  FROM public.user_follows WHERE follower_id = p_user_id;

  SELECT count(*) INTO v_podcasts
  FROM public.podcasts
  WHERE "CreatorId" = p_user_id AND "Status" = 'published';

  SELECT count(*) INTO v_episodes_published
  FROM public.episodes e
  JOIN public.podcasts p ON p."Id" = e."PodcastId"
  WHERE p."CreatorId" = p_user_id AND e."IsPublished" = true;

  SELECT coalesce(sum(e."TotalPlays"), 0) INTO v_plays
  FROM public.episodes e
  JOIN public.podcasts p ON p."Id" = e."PodcastId"
  WHERE p."CreatorId" = p_user_id AND e."IsPublished" = true;

  -- Listening stats are private: only the profile owner may read them.
  -- (SECURITY DEFINER bypasses RLS, so this is enforced explicitly.)
  IF p_user_id = auth.uid() THEN
    SELECT coalesce(sum(duration_seconds) / 60, 0) INTO v_hours_listened
    FROM public.listening_history
    WHERE user_id = p_user_id;

    SELECT count(*) INTO v_episodes_played
    FROM public.listening_history WHERE user_id = p_user_id;
  ELSE
    v_hours_listened := 0;
    v_episodes_played := 0;
  END IF;

  SELECT count(*) INTO v_playlists
  FROM public.playlists WHERE user_id = p_user_id;

  -- Likes received on the creator's published episodes and podcasts.
  SELECT count(*) INTO v_likes
  FROM public.likes l
  WHERE
    (l.content_type = 'episode' AND EXISTS (
      SELECT 1 FROM public.episodes e
      JOIN public.podcasts p ON p."Id" = e."PodcastId"
      WHERE e."Id" = l.content_id
        AND p."CreatorId" = p_user_id
        AND e."IsPublished" = true
    ))
    OR
    (l.content_type = 'podcast' AND EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = l.content_id
        AND p."CreatorId" = p_user_id
        AND p."Status" = 'published'
    ));

  SELECT count(*) INTO v_live_sessions
  FROM public.live_audio_rooms
  WHERE "HostCreatorId" = p_user_id;

  RETURN jsonb_build_object(
    'followers', v_followers,
    'following', v_following,
    'podcasts', v_podcasts,
    'episodes_published', v_episodes_published,
    'plays', v_plays,
    'hours_listened', v_hours_listened,
    'episodes_played', v_episodes_played,
    'playlists', v_playlists,
    'likes', v_likes,
    'live_sessions', v_live_sessions
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_profile_stats(uuid) FROM public;
GRANT EXECUTE ON FUNCTION public.get_profile_stats(uuid) TO authenticated, anon;

-- ── 4. search_profiles ───────────────────────────────────────────────────
-- Username / display-name search over the public profile surface. Returns
-- identity + role + verified + follower count, ordered by popularity.
CREATE OR REPLACE FUNCTION public.search_profiles(p_query text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_query text;
  v_pattern text;
  v_result jsonb;
BEGIN
  IF p_query IS NULL OR btrim(p_query) = '' THEN
    RETURN '[]'::jsonb;
  END IF;

  -- Escape LIKE wildcards in the RAW query first (backslash, then '%' and
  -- '_'), then wrap with the boundary wildcards. Escaping after wrapping
  -- would leave a literal '%' in the query as a wildcard (a search for '%'
  -- would match everything) and corrupt the delimiters.
  v_query := lower(btrim(p_query));
  v_query := replace(replace(replace(v_query, '\\', '\\\\'), '%', '\\%'), '_', '\\_');
  v_pattern := '%' || v_query || '%';

  SELECT coalesce(jsonb_agg(row_to_json(t)::jsonb), '[]'::jsonb) INTO v_result
  FROM (
    SELECT
      u.id AS user_id,
      coalesce(p.display_name, u.full_name, '') AS display_name,
      coalesce(p.username, u.username, '') AS username,
      coalesce(p.avatar_url, u.avatar_url, '') AS avatar_url,
      coalesce(p.cover_url, '') AS cover_url,
      coalesce(p.bio, '') AS bio,
      u.role,
      coalesce(cp.is_verified, false) AS verified,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.following_id = u.id) AS followers
    FROM public.users u
    LEFT JOIN public.profiles p ON p.id = u.id
    LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
    WHERE u.id <> coalesce(auth.uid(), '00000000-0000-0000-0000-000000000000')
      AND (
        lower(coalesce(p.username, u.username, '')) LIKE v_pattern
        OR lower(coalesce(p.display_name, u.full_name, '')) LIKE v_pattern
      )
    ORDER BY followers DESC, u.created_at DESC
    LIMIT 20
  ) t;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.search_profiles(text) FROM public;
GRANT EXECUTE ON FUNCTION public.search_profiles(text) TO authenticated, anon;

-- ── 5. get_followers / get_following ─────────────────────────────────────
-- Paginated profile lists for the followers / following sheets. Both
-- directions return the same profile shape so the client renders one row
-- widget.
CREATE OR REPLACE FUNCTION public.get_followers(
  p_user_id uuid,
  p_limit int DEFAULT 25,
  p_offset int DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result jsonb;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT coalesce(jsonb_agg(row_to_json(t)::jsonb), '[]'::jsonb) INTO v_result
  FROM (
    SELECT
      u.id AS user_id,
      coalesce(p.display_name, u.full_name, '') AS display_name,
      coalesce(p.username, u.username, '') AS username,
      coalesce(p.avatar_url, u.avatar_url, '') AS avatar_url,
      coalesce(p.bio, '') AS bio,
      u.role,
      coalesce(cp.is_verified, false) AS verified,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.following_id = u.id) AS followers,
      f.created_at AS followed_at
    FROM public.user_follows f
    JOIN public.users u ON u.id = f.follower_id
    LEFT JOIN public.profiles p ON p.id = u.id
    LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
    WHERE f.following_id = p_user_id
    ORDER BY f.created_at DESC
    LIMIT least(greatest(p_limit, 1), 100) OFFSET greatest(p_offset, 0)
  ) t;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_following(
  p_user_id uuid,
  p_limit int DEFAULT 25,
  p_offset int DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result jsonb;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT coalesce(jsonb_agg(row_to_json(t)::jsonb), '[]'::jsonb) INTO v_result
  FROM (
    SELECT
      u.id AS user_id,
      coalesce(p.display_name, u.full_name, '') AS display_name,
      coalesce(p.username, u.username, '') AS username,
      coalesce(p.avatar_url, u.avatar_url, '') AS avatar_url,
      coalesce(p.bio, '') AS bio,
      u.role,
      coalesce(cp.is_verified, false) AS verified,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.following_id = u.id) AS followers,
      f.created_at AS followed_at
    FROM public.user_follows f
    JOIN public.users u ON u.id = f.following_id
    LEFT JOIN public.profiles p ON p.id = u.id
    LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
    WHERE f.follower_id = p_user_id
    ORDER BY f.created_at DESC
    LIMIT least(greatest(p_limit, 1), 100) OFFSET greatest(p_offset, 0)
  ) t;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_followers(uuid, int, int) FROM public;
GRANT EXECUTE ON FUNCTION public.get_followers(uuid, int, int) TO authenticated, anon;
REVOKE ALL ON FUNCTION public.get_following(uuid, int, int) FROM public;
GRANT EXECUTE ON FUNCTION public.get_following(uuid, int, int) TO authenticated, anon;
