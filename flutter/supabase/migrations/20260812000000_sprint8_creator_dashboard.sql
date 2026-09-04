-- ═════════════════════════════════════════════════════════════════════
-- Sprint 8 — Creator Dashboard
--
--   • get_creator_dashboard rewritten to respect p_range (week / month /
--     year / all) — totals and series are range-filtered, and the payload
--     gains audience analytics (daily / weekly / monthly listeners, avg
--     listening time) plus live hours / average listeners so the analytics
--     page's empty sections become real.
--   • get_creator_comments  — comments left on the creator's episodes
--     (episode title, author name/avatar, likes) for moderation.
--   • delete_episode_comment — ownership-checked delete (creator may only
--     remove comments on their own episodes).
--   • Index for the moderation query + grants.
-- ═════════════════════════════════════════════════════════════════════

-- ── 1. Range-aware get_creator_dashboard ───────────────────────────────
CREATE OR REPLACE FUNCTION public.get_creator_dashboard(p_range text DEFAULT 'month')
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_wallet_id uuid;
  v_range text := COALESCE(p_range, 'month');
  v_from timestamptz;
  -- Series window: charts display the last N buckets — even for the
  -- unbounded 'all' range the series clamp to 12 months (totals stay full
  -- lifetime).
  v_series_from timestamptz;
  v_total_plays bigint;
  v_followers integer;
  v_revenue_total numeric;
  v_sessions integer;
  v_peak integer;
  v_reactions bigint;
  v_live_hours numeric;
  v_avg_listeners numeric;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  PERFORM public.ensure_wallet();
  SELECT "Id" INTO v_wallet_id FROM public.creator_wallets WHERE "CreatorId" = v_uid;

  v_from := CASE v_range
    WHEN 'week'  THEN now() - interval '7 days'
    WHEN 'month' THEN now() - interval '30 days'
    WHEN 'year'  THEN now() - interval '12 months'
    ELSE 'epoch'::timestamptz
  END;
  v_series_from := CASE v_range
    WHEN 'week'  THEN now() - interval '7 days'
    WHEN 'month' THEN now() - interval '30 days'
    ELSE now() - interval '12 months'
  END;

  -- Range-filtered plays (episodes published within the window; all = total).
  IF v_range = 'all' THEN
    SELECT COALESCE(sum(e."PlayCount"), 0) INTO v_total_plays
    FROM public.episodes e JOIN public.podcasts p ON p."Id" = e."PodcastId"
    WHERE p."CreatorId" = v_uid;
  ELSE
    SELECT COALESCE(sum(e."PlayCount"), 0) INTO v_total_plays
    FROM public.episodes e JOIN public.podcasts p ON p."Id" = e."PodcastId"
    WHERE p."CreatorId" = v_uid AND e."PublishedAt" >= v_from;
  END IF;

  -- Followers is a snapshot (total), not a windowed metric.
  SELECT count(*) INTO v_followers FROM public.user_follows WHERE following_id = v_uid;

  -- Revenue earned within the window (positive wallet transactions), or the
  -- lifetime wallet total for the "all" range.
  IF v_range = 'all' THEN
    SELECT COALESCE("LifetimeEarnings", 0) INTO v_revenue_total
    FROM public.creator_wallets WHERE "CreatorId" = v_uid;
  ELSE
    SELECT COALESCE(sum(w."Amount"), 0) INTO v_revenue_total
    FROM public.wallet_transactions w
    WHERE w."WalletId" = v_wallet_id AND w."Amount" > 0 AND w."CreatedAt" >= v_from;
  END IF;

  SELECT count(*) INTO v_sessions
  FROM public.live_audio_rooms
  WHERE "HostCreatorId" = v_uid
    AND (v_range = 'all' OR "StartedAt" >= v_from);

  SELECT COALESCE(max(a."PeakListeners"), 0) INTO v_peak
  FROM public.live_room_analytics a
  JOIN public.live_audio_rooms r ON r."Id" = a."RoomId"
  WHERE r."HostCreatorId" = v_uid
    AND (v_range = 'all' OR r."StartedAt" >= v_from);

  SELECT COALESCE(sum(a."TotalReactions"), 0) INTO v_reactions
  FROM public.live_room_analytics a
  JOIN public.live_audio_rooms r ON r."Id" = a."RoomId"
  WHERE r."HostCreatorId" = v_uid
    AND (v_range = 'all' OR r."StartedAt" >= v_from);

  -- Live hours (RoomDuration, seconds) + average peak listeners across the
  -- creator's rooms in the window.
  SELECT COALESCE(sum(a."RoomDuration") / 3600.0, 0) INTO v_live_hours
  FROM public.live_room_analytics a
  JOIN public.live_audio_rooms r ON r."Id" = a."RoomId"
  WHERE r."HostCreatorId" = v_uid
    AND (v_range = 'all' OR r."StartedAt" >= v_from);

  SELECT COALESCE(avg(a."PeakListeners"), 0) INTO v_avg_listeners
  FROM public.live_room_analytics a
  JOIN public.live_audio_rooms r ON r."Id" = a."RoomId"
  WHERE r."HostCreatorId" = v_uid
    AND (v_range = 'all' OR r."StartedAt" >= v_from);

  RETURN jsonb_build_object(
    'total_plays', v_total_plays,
    'followers', v_followers,
    'revenue_total', v_revenue_total,
    'sessions', v_sessions,
    'peak_listeners', v_peak,
    'total_reactions', v_reactions,
    'live_hours', round(v_live_hours::numeric, 1),
    'avg_listeners', round(v_avg_listeners::numeric, 1),
    -- Revenue series: daily buckets (unique date labels) for week/month,
    -- monthly for year; 'all' clamps to the last 12 months.
    'revenue_series', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', lbl, 'value', total) ORDER BY m)
      FROM (
        SELECT
          CASE
            WHEN v_range IN ('week', 'month') THEN date_trunc('day', w."CreatedAt")
            ELSE date_trunc('month', w."CreatedAt")
          END AS m,
          CASE
            WHEN v_range = 'week' THEN to_char(w."CreatedAt", 'Dy')
            WHEN v_range = 'month' THEN to_char(w."CreatedAt", 'DD Mon')
            WHEN v_range = 'year' THEN to_char(w."CreatedAt", 'Mon')
            ELSE to_char(w."CreatedAt", 'Mon YY')
          END AS lbl,
          sum(w."Amount") AS total
        FROM public.wallet_transactions w
        WHERE w."WalletId" = v_wallet_id AND w."Amount" > 0
          AND w."CreatedAt" >= v_series_from
        GROUP BY 1, 2
      ) s
    ), '[]'::jsonb),
    -- Followers series: daily buckets for week/month, monthly for year;
    -- 'all' clamps to the last 12 months.
    'followers_series', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', lbl, 'value', cnt) ORDER BY wk)
      FROM (
        SELECT
          CASE
            WHEN v_range IN ('week', 'month') THEN date_trunc('day', f.created_at)
            ELSE date_trunc('month', f.created_at)
          END AS wk,
          CASE
            WHEN v_range = 'week' THEN to_char(f.created_at, 'Dy')
            WHEN v_range = 'month' THEN to_char(f.created_at, 'DD Mon')
            WHEN v_range = 'year' THEN to_char(f.created_at, 'Mon')
            ELSE to_char(f.created_at, 'Mon YY')
          END AS lbl,
          count(*) AS cnt
        FROM public.user_follows f
        WHERE f.following_id = v_uid AND f.created_at >= v_series_from
        GROUP BY 1, 2
      ) s
    ), '[]'::jsonb),
    'top_episodes', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('rank', rn, 'title', title, 'podcast', podcast, 'plays', plays) ORDER BY plays DESC)
      FROM (
        SELECT row_number() OVER (ORDER BY e."PlayCount" DESC) AS rn,
               e."Title" AS title, p."Title" AS podcast, e."PlayCount" AS plays
        FROM public.episodes e JOIN public.podcasts p ON p."Id" = e."PodcastId"
        WHERE p."CreatorId" = v_uid AND e."PlayCount" > 0
          AND (v_range = 'all' OR e."PublishedAt" >= v_from)
        ORDER BY e."PlayCount" DESC LIMIT 5
      ) s
    ), '[]'::jsonb),
    'podcast_performance', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', "Title", 'value', "TotalPlays"))
      FROM (
        SELECT "Title", "TotalPlays" FROM public.podcasts
        WHERE "CreatorId" = v_uid ORDER BY "TotalPlays" DESC LIMIT 5
      ) sp
    ), '[]'::jsonb),
    -- ── Audience analytics (from listening_history over the creator's
    --    episodes) ─────────────────────────────────────────────────
    'daily_listeners', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', lbl, 'value', cnt) ORDER BY h)
      FROM (
        SELECT date_trunc('hour', lh.updated_at) AS h,
               to_char(lh.updated_at, 'HH12 AM') AS lbl,
               count(DISTINCT lh.user_id) AS cnt
        FROM public.listening_history lh
        JOIN public.episodes e ON e."Id" = lh.episode_id
        JOIN public.podcasts p ON p."Id" = e."PodcastId"
        WHERE p."CreatorId" = v_uid AND lh.updated_at >= now() - interval '24 hours'
        GROUP BY 1, 2
      ) s
    ), '[]'::jsonb),
    'weekly_listeners', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', lbl, 'value', cnt) ORDER BY w)
      FROM (
        SELECT date_trunc('day', lh.updated_at) AS w,
               to_char(lh.updated_at, 'Dy') AS lbl,
               count(DISTINCT lh.user_id) AS cnt
        FROM public.listening_history lh
        JOIN public.episodes e ON e."Id" = lh.episode_id
        JOIN public.podcasts p ON p."Id" = e."PodcastId"
        WHERE p."CreatorId" = v_uid AND lh.updated_at >= now() - interval '7 days'
        GROUP BY 1, 2
      ) s
    ), '[]'::jsonb),
    'monthly_listeners', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', lbl, 'value', cnt) ORDER BY m)
      FROM (
        SELECT date_trunc('month', lh.updated_at) AS m,
               to_char(lh.updated_at, 'Mon') AS lbl,
               count(DISTINCT lh.user_id) AS cnt
        FROM public.listening_history lh
        JOIN public.episodes e ON e."Id" = lh.episode_id
        JOIN public.podcasts p ON p."Id" = e."PodcastId"
        WHERE p."CreatorId" = v_uid AND lh.updated_at >= now() - interval '12 months'
        GROUP BY 1, 2
      ) s
    ), '[]'::jsonb),
    'avg_listening_time', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('label', lbl, 'value', mins) ORDER BY d)
      FROM (
        SELECT date_trunc('day', lh.updated_at) AS d,
               to_char(lh.updated_at, 'Dy') AS lbl,
               round(avg(lh.duration_seconds) / 60.0, 1) AS mins
        FROM public.listening_history lh
        JOIN public.episodes e ON e."Id" = lh.episode_id
        JOIN public.podcasts p ON p."Id" = e."PodcastId"
        WHERE p."CreatorId" = v_uid AND lh.updated_at >= now() - interval '14 days'
        GROUP BY 1, 2
      ) s
    ), '[]'::jsonb),
    'top_supporters', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('rank', rn, 'name', name, 'value', total) ORDER BY total DESC)
      FROM (
        SELECT row_number() OVER (ORDER BY sum(g."CreatorShare") DESC) AS rn,
               u.full_name AS name, sum(g."CreatorShare") AS total
        FROM public.gift_transactions g JOIN public.users u ON u.id = g."FromUserId"
        WHERE g."CreatorId" = v_uid
          AND (v_range = 'all' OR g."CreatedAt" >= v_from)
        GROUP BY u.id, u.full_name
        ORDER BY total DESC LIMIT 5
      ) s
    ), '[]'::jsonb)
  );
END;
$$;

-- ── 2. Comment moderation ──────────────────────────────────────────────

-- Comments left on the creator's episodes (newest first), with the episode
-- title and author display info for the moderation screen.
CREATE OR REPLACE FUNCTION public.get_creator_comments(p_limit integer DEFAULT 50)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  RETURN COALESCE((
    SELECT jsonb_agg(jsonb_build_object(
      'id', c.id,
      'episode_public_id', e."PublicId",
      'episode_title', e."Title",
      'body', c.body,
      'likes', c.likes_count,
      'created_at', c.created_at,
      'author_name', u.full_name,
      'author_avatar', u.avatar_url
    ) ORDER BY c.created_at DESC)
    FROM public.comments c
    JOIN public.episodes e ON e."Id" = c.episode_id
    JOIN public.podcasts p ON p."Id" = e."PodcastId"
    JOIN public.users u ON u.id = c.user_id
    WHERE p."CreatorId" = v_uid
    LIMIT GREATEST(LEAST(p_limit, 100), 1)
  ), '[]'::jsonb);
END;
$$;

-- Ownership-checked delete: the caller may only remove comments that live on
-- their own episodes. Returns true when a row was removed.
CREATE OR REPLACE FUNCTION public.delete_episode_comment(p_comment_id bigint)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  DELETE FROM public.comments c
  USING public.episodes e, public.podcasts p
  WHERE c.id = p_comment_id
    AND e."Id" = c.episode_id
    AND p."Id" = e."PodcastId"
    AND p."CreatorId" = v_uid;
  RETURN FOUND;
END;
$$;

-- ── 3. Indexes ─────────────────────────────────────────────────────────

-- Moderation query scans comments by episode (JOIN episodes → podcasts).
CREATE INDEX IF NOT EXISTS idx_comments_episode ON public.comments (episode_id);

-- ── 4. Grants ──────────────────────────────────────────────────────────

GRANT EXECUTE ON FUNCTION public.get_creator_dashboard(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_creator_comments(integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_episode_comment(bigint) TO authenticated;
