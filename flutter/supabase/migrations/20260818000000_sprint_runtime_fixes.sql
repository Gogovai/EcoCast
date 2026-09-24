-- ============================================================================
-- EcoCast · Sprint Runtime Fixes (found during on-device testing)
-- ----------------------------------------------------------------------------
-- The app was driven end-to-end on a physical device against the cloud DB and
-- four real backend bugs surfaced:
--
--   1. get_profile_stats   – episodes use "PlayCount", not "TotalPlays".
--   2. get_search_suggestions – `pr.role` referenced the `profiles` table,
--      which has no `role` column (it lives on `users`).  The creators
--      section now joins `users`.
--   3. discover_search     – same `pr.role` bug in the creators section plus
--      `pr.is_verified` in the podcasts section (`is_verified` lives on
--      `creator_profiles`).  The sprint-3 three-parameter overload is also
--      dropped so PostgREST can never resolve to the stale definition.
--   4. get_trending        – `pr.role` bug in the creators section.
--
-- Plus two operational fixes surfaced by the drive:
--
--   5. end_stale_rooms     – stale window widened 3 → 30 minutes so a crashed
--      host's room is not killed mid "network recovery", and the pg_cron job
--      is rescheduled with the new interval.
--   6. Seeded demo rooms   – the six seed rooms had already been auto-ended
--      by the old 3-minute cleanup (no host process heartbeats them), leaving
--      the Live tab empty in a fresh DB.  They are restored to `live`.
-- ============================================================================

-- ── 1. get_profile_stats: episodes count plays via "PlayCount" ────────────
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

  SELECT coalesce(sum(e."PlayCount"), 0) INTO v_plays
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

-- ── 2. get_search_suggestions: role comes from users, not profiles ────────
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
  v_esc text := replace(replace(replace(v_q, '\', '\\'), '%', '\%'), '_', '\_');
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
        JOIN public.users u ON u.id = pr.id
        LEFT JOIN public.creator_profiles cp ON cp.user_id = pr.id
        LEFT JOIN (
          SELECT p."CreatorId", sum(p."FollowersCount") AS followers
          FROM public.podcasts p
          WHERE p."Status" = 'published'
          GROUP BY p."CreatorId"
        ) uf ON uf."CreatorId" = pr.id
        WHERE u.role = 'creator'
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

-- ── 3. discover_search: drop stale sprint-3 overload, fix role/verified ────
DROP FUNCTION IF EXISTS public.discover_search(text, integer, integer);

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
  v_esc text := replace(replace(replace(v_q, '\', '\\'), '%', '\%'), '_', '\_');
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
               + CASE WHEN coalesce(cp.is_verified, false) THEN 5 ELSE 0 END AS rank_score
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        LEFT JOIN public.creator_profiles cp ON cp.user_id = p."CreatorId"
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
        JOIN public.users u ON u.id = pr.id
        LEFT JOIN public.creator_profiles cp ON cp.user_id = pr.id
        LEFT JOIN (
          SELECT p."CreatorId", sum(p."FollowersCount") AS followers
          FROM public.podcasts p
          WHERE p."Status" = 'published'
          GROUP BY p."CreatorId"
        ) uf ON uf."CreatorId" = pr.id
        WHERE u.role = 'creator'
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

-- ── 4. get_trending: role comes from users, not profiles ──────────────────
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
        JOIN public.users u ON u.id = pr.id
        LEFT JOIN public.creator_profiles cp ON cp.user_id = pr.id
        LEFT JOIN total_follows tf ON tf.following_id = pr.id
        LEFT JOIN new_follows nf ON nf.following_id = pr.id
        WHERE u.role = 'creator'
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

-- ── 5. end_stale_rooms: 30-minute crash window (supports network recovery) ─
CREATE OR REPLACE FUNCTION public.end_stale_rooms(p_max_age interval DEFAULT interval '30 minutes')
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer := 0;
  v_room record;
BEGIN
  FOR v_room IN
    SELECT "Id" FROM public.live_audio_rooms
    WHERE "Status" = 'live'
      AND "LastHeartbeatAt" < now() - p_max_age
  LOOP
    UPDATE public.live_audio_rooms
    SET "Status" = 'ended', "EndedAt" = now(), "UpdatedAt" = now()
    WHERE "Id" = v_room."Id";

    DELETE FROM public.live_room_presence WHERE "RoomId" = v_room."Id";

    UPDATE public.live_room_analytics
    SET "CurrentListeners" = 0, "UpdatedAt" = now()
    WHERE "RoomId" = v_room."Id";

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

GRANT EXECUTE ON FUNCTION public.end_stale_rooms(interval) TO authenticated;

-- Reschedule the cleanup job with the wider window (guarded: local setups may
-- lack pg_cron).
DO $$
DECLARE
  v_job bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    SELECT jobid INTO v_job FROM cron.job WHERE jobname = 'ecocast-end-stale-live-rooms';
    IF v_job IS NOT NULL THEN
      PERFORM cron.unschedule(v_job);
    END IF;
    PERFORM cron.schedule(
      'ecocast-end-stale-live-rooms',
      '* * * * *',
      $cron$SELECT public.end_stale_rooms(interval '30 minutes')$cron$
    );
  END IF;
END;
$$;

-- ── 6. Restore the six seeded demo rooms to `live` ─────────────────────────
UPDATE public.live_audio_rooms
SET "Status" = 'live',
    "StartedAt" = now() - interval '30 minutes',
    "LastHeartbeatAt" = now(),
    "UpdatedAt" = now()
WHERE "Id" IN (
  '50000000-0000-0000-0000-000000000001',
  '50000000-0000-0000-0000-000000000002',
  '50000000-0000-0000-0000-000000000003',
  '50000000-0000-0000-0000-000000000004',
  '50000000-0000-0000-0000-000000000005',
  '50000000-0000-0000-0000-000000000006'
);
