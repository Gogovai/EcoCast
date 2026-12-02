-- Bound each public discovery page, including requests with explicit NULL limits.
CREATE OR REPLACE FUNCTION public.discover_search(p_query text, p_limit integer DEFAULT 6, p_offset integer DEFAULT 0, p_podcast_offset integer DEFAULT NULL::integer, p_episode_offset integer DEFAULT NULL::integer, p_creator_offset integer DEFAULT NULL::integer, p_room_offset integer DEFAULT NULL::integer, p_hashtag_offset integer DEFAULT NULL::integer, p_category_offset integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'extensions'
AS $function$
DECLARE
  v_q text := lower(coalesce(trim(p_query), ''));
  -- Escape LIKE wildcards so user input is matched literally.
  v_esc text := replace(replace(replace(v_q, '\', '\\'), '%', '\%'), '_', '\_');
  v_like text := '%' || v_esc || '%';
  v_prefix text := v_esc || '%';
  v_sim real := 0.3;
  v_po integer := least(1000000, greatest(0, coalesce(p_podcast_offset, p_offset, 0)));
  v_eo integer := least(1000000, greatest(0, coalesce(p_episode_offset, p_offset, 0)));
  v_co integer := least(1000000, greatest(0, coalesce(p_creator_offset, p_offset, 0)));
  v_ro integer := least(1000000, greatest(0, coalesce(p_room_offset, p_offset, 0)));
  v_ho integer := least(1000000, greatest(0, coalesce(p_hashtag_offset, p_offset, 0)));
  v_ao integer := least(1000000, greatest(0, coalesce(p_category_offset, p_offset, 0)));
BEGIN
  p_limit := least(100, greatest(0, coalesce(p_limit, 6)));
  IF v_q = '' THEN RETURN '{}'::jsonb; END IF;

  RETURN jsonb_build_object(
    -- Podcasts: exact title > prefix > similarity; popularity + verified boost.
    'podcasts', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p."Id", p."CreatorId", p."Title", p."Description", p."Category", p."Language", p."Country", p."CoverImageUrl", p."BannerImageUrl", p."IsPublic", p."IsVerified", p."FollowersCount", p."EpisodeCount", p."TotalPlays", p."CreatedAt", p."UpdatedAt", p."PublicId", p."Subtitle", p."Status", p."ScheduledFor", p."PublishedAt", p."IsExplicit", p."Tags", p."Author", p."Copyright", p."Keywords", p."is_explicit", p."age_rating", p."content_warnings", pr.display_name AS creator_name, pr.avatar_url AS creator_avatar,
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
        WHERE p."Status" = 'published' AND p."IsPublic" = true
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
        WHERE p."Status" = 'published' AND p."IsPublic" = true AND e."IsPublished"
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
          WHERE p."Status" = 'published' AND p."IsPublic" = true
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
$function$;

CREATE OR REPLACE FUNCTION public.get_filtered_podcasts(p_category text DEFAULT NULL::text, p_language text DEFAULT NULL::text, p_creator_name text DEFAULT NULL::text, p_hashtag text DEFAULT NULL::text, p_min_minutes integer DEFAULT NULL::integer, p_max_minutes integer DEFAULT NULL::integer, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_sort text DEFAULT 'popular'::text, p_limit integer DEFAULT 30, p_offset integer DEFAULT 0)
 RETURNS SETOF podcasts
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  p_limit := least(100, greatest(0, coalesce(p_limit, 30)));
  p_offset := least(1000000, greatest(0, coalesce(p_offset, 0)));
  RETURN QUERY
  SELECT (jsonb_populate_record(NULL::public.podcasts, to_jsonb(p) - 'OwnerName' - 'OwnerEmail')).*
  FROM public.podcasts p
  LEFT JOIN public.users u ON u.id = p."CreatorId"
  LEFT JOIN LATERAL (
    SELECT extract(epoch FROM e."Duration") / 60.0 AS minutes
    FROM public.episodes e
    WHERE e."PodcastId" = p."Id" AND e."IsPublished"
    ORDER BY e."PublishedAt" DESC
    LIMIT 1
  ) latest ON true
  WHERE p."Status" = 'published' AND p."IsPublic" = true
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
$function$;

CREATE OR REPLACE FUNCTION public.get_trending(p_limit integer DEFAULT 10)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  result jsonb;
BEGIN
  p_limit := least(100, greatest(0, coalesce(p_limit, 10)));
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
        SELECT p."Id", p."CreatorId", p."Title", p."Description", p."Category", p."Language", p."Country", p."CoverImageUrl", p."BannerImageUrl", p."IsPublic", p."IsVerified", p."FollowersCount", p."EpisodeCount", p."TotalPlays", p."CreatedAt", p."UpdatedAt", p."PublicId", p."Subtitle", p."Status", p."ScheduledFor", p."PublishedAt", p."IsExplicit", p."Tags", p."Author", p."Copyright", p."Keywords", p."is_explicit", p."age_rating", p."content_warnings", pr.display_name AS creator_name, pr.avatar_url AS creator_avatar,
               coalesce(plays.plays_7d, 0) AS plays_7d
        FROM public.podcasts p
        LEFT JOIN plays ON plays.podcast_id = p."Id"
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published' AND p."IsPublic" = true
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
        WHERE p."Status" = 'published' AND p."IsPublic" = true AND e."IsPublished"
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
$function$;
