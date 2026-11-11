-- Public recommendations must enforce current visibility on every read, including
-- cache hits. Cache only ranking IDs/scores; never expose raw stored payloads.
-- Existing entries may contain private publisher contact data or private shows.
REVOKE ALL ON TABLE public.recommendation_cache FROM PUBLIC, anon, authenticated;
DELETE FROM public.recommendation_cache;

CREATE OR REPLACE FUNCTION public.get_personal_feed(
  p_limit integer DEFAULT 12,
  p_force boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 12), 0), 50);
  v_ranked jsonb;
  v_result jsonb;
BEGIN
  IF v_limit = 0 THEN RETURN '[]'::jsonb; END IF;

  IF v_uid IS NOT NULL AND NOT coalesce(p_force, false) THEN
    SELECT rc.payload INTO v_ranked
    FROM public.recommendation_cache rc
    WHERE rc.user_id = v_uid AND rc.expires_at > now();
  END IF;

  IF v_ranked IS NULL OR jsonb_typeof(v_ranked) <> 'array' THEN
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
    ), creator_affinity AS (
      SELECT p."CreatorId" AS creator_id, count(*) AS listens
      FROM public.listening_history lh
      JOIN public.podcasts p ON p."Id" = lh.podcast_id
      WHERE lh.user_id = v_uid
      GROUP BY p."CreatorId"
    ), recent_searches AS (
      SELECT lower(sh.query) AS query
      FROM public.search_history sh
      WHERE sh.user_id = v_uid
      ORDER BY sh.created_at DESC
      LIMIT 5
    )
    SELECT coalesce(jsonb_agg(jsonb_build_object('Id', ranked."Id", 'score', ranked.score)
                             ORDER BY ranked.score DESC, ranked."TotalPlays" DESC, ranked."Id"), '[]'::jsonb)
    INTO v_ranked
    FROM (
      SELECT p."Id", p."TotalPlays",
        CASE WHEN p."Category" IN (SELECT cat FROM my_categories) THEN 3 ELSE 0 END
        + coalesce((SELECT ca.listens FROM creator_affinity ca WHERE ca.creator_id = p."CreatorId"), 0) * 2
        + CASE WHEN EXISTS (
            SELECT 1 FROM recent_searches rs
            WHERE p."Title" ILIKE '%' || rs.query || '%'
               OR p."Tags"::text ILIKE '%' || rs.query || '%'
          ) THEN 5 ELSE 0 END
        + round(ln(greatest(1, p."TotalPlays")))::bigint AS score
      FROM public.podcasts p
      WHERE p."Status" = 'published' AND p."IsPublic" = true
        AND (v_uid IS NULL OR p."CreatorId" <> v_uid)
        AND NOT EXISTS (
          SELECT 1 FROM public.listening_history lh
          WHERE lh.user_id = v_uid AND lh.podcast_id = p."Id"
        )
        AND NOT EXISTS (
          SELECT 1 FROM public.user_blocks ub
          WHERE ub.blocker_id = v_uid AND ub.blocked_id = p."CreatorId"
        )
      ORDER BY score DESC, p."TotalPlays" DESC, p."Id"
      LIMIT 50
    ) ranked;

    IF v_uid IS NOT NULL THEN
      INSERT INTO public.recommendation_cache (user_id, payload, expires_at)
      VALUES (v_uid, v_ranked, now() + interval '6 hours')
      ON CONFLICT (user_id) DO UPDATE
        SET payload = EXCLUDED.payload, expires_at = EXCLUDED.expires_at, updated_at = now();
    END IF;
  END IF;

  -- Rehydrate from live rows with a fixed public projection. Never trust cached
  -- visibility, publisher fields, display names, or client-supplied JSON fields.
  SELECT coalesce(jsonb_agg(to_jsonb(result) - 'cache_order' ORDER BY result.cache_order), '[]'::jsonb)
  INTO v_result
  FROM (
    SELECT p."Id", p."CreatorId", p."Title", p."Description", p."Category", p."Language", p."Country", p."CoverImageUrl", p."BannerImageUrl", p."IsPublic", p."IsVerified", p."FollowersCount", p."EpisodeCount", p."TotalPlays", p."CreatedAt", p."UpdatedAt", p."PublicId", p."Subtitle", p."Status", p."ScheduledFor", p."PublishedAt", p."IsExplicit", p."Tags", p."Author", p."Copyright", p."Keywords", p."is_explicit", p."age_rating", p."content_warnings",
           pr.display_name AS creator_name, pr.avatar_url AS creator_avatar,
           coalesce(cached.item -> 'score', '0'::jsonb) AS score,
           cached.ordinality AS cache_order
    FROM jsonb_array_elements(v_ranked) WITH ORDINALITY cached(item, ordinality)
    JOIN public.podcasts p ON p."Id" = CASE
      WHEN (cached.item ->> 'Id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      THEN (cached.item ->> 'Id')::uuid END
    LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
    WHERE p."Status" = 'published' AND p."IsPublic" = true
      AND (v_uid IS NULL OR p."CreatorId" <> v_uid)
      AND NOT EXISTS (
        SELECT 1 FROM public.listening_history lh
        WHERE lh.user_id = v_uid AND lh.podcast_id = p."Id"
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.user_blocks ub
        WHERE ub.blocker_id = v_uid AND ub.blocked_id = p."CreatorId"
      )
    ORDER BY cached.ordinality
    LIMIT v_limit
  ) result;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_personal_feed(integer, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_personal_feed(integer, boolean) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.get_categories_with_counts()
RETURNS TABLE(slug text, name text, description text, icon text, color text, podcast_count bigint)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT c.slug, c.name, c.description, c.icon, c.color,
    (SELECT count(*) FROM public.podcasts p
     WHERE p."Status" = 'published' AND p."IsPublic" = true AND p."Category" = c.name)
  FROM public.categories c
  WHERE c.is_active
  ORDER BY c.sort_order, c.name;
$function$;

CREATE OR REPLACE FUNCTION public.get_podcast_languages()
RETURNS TABLE(language text)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT DISTINCT p."Language"::text
  FROM public.podcasts p
  WHERE p."Status" = 'published' AND p."IsPublic" = true
    AND p."Language" IS NOT NULL AND p."Language" <> ''
  ORDER BY 1;
$function$;

CREATE OR REPLACE FUNCTION public.get_popular_creators(p_limit integer DEFAULT 12)
RETURNS TABLE(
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
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
  WITH creator_stats AS (
    SELECT
      p."CreatorId" AS creator_id,
      count(DISTINCT p."Id")::bigint AS podcast_count,
      coalesce(sum(p."TotalPlays"), 0)::bigint AS total_plays
    FROM public.podcasts p
    WHERE p."Status" = 'published' AND p."IsPublic" = true
    GROUP BY p."CreatorId"
  ),
  creator_followers AS (
    SELECT f.following_id AS creator_id, count(*)::bigint AS followers
    FROM public.user_follows f
    GROUP BY f.following_id
  ),
  creator_likes AS (
    SELECT p."CreatorId" AS creator_id, count(l.id)::bigint AS likes
    FROM public.likes l
    JOIN public.podcasts p ON p."Id" = l.content_id
    WHERE l.content_type = 'podcast'
      AND p."Status" = 'published' AND p."IsPublic" = true
    GROUP BY p."CreatorId"
  )
  SELECT
    u.id,
    coalesce(nullif(btrim(p.display_name), ''), u.full_name, ''),
    coalesce(p.username, u.username, ''),
    coalesce(p.avatar_url, u.avatar_url, ''),
    coalesce(cp.is_verified, false),
    cs.podcast_count,
    cs.total_plays,
    coalesce(cf.followers, 0),
    coalesce(cl.likes, 0),
    (SELECT max(e."PublishedAt")
       FROM public.episodes e
       JOIN public.podcasts pp ON pp."Id" = e."PodcastId"
      WHERE pp."CreatorId" = u.id
        AND pp."Status" = 'published' AND pp."IsPublic" = true
        AND e."IsPublished" = true)
  FROM public.users u
  JOIN creator_stats cs ON cs.creator_id = u.id
  LEFT JOIN public.profiles p ON p.id = u.id
  LEFT JOIN creator_followers cf ON cf.creator_id = u.id
  LEFT JOIN creator_likes cl ON cl.creator_id = u.id
  LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
  WHERE u.role = 'creator'
  ORDER BY coalesce(cf.followers, 0) DESC, cs.total_plays DESC, cs.podcast_count DESC
  LIMIT least(greatest(coalesce(p_limit, 12), 1), 50);
$$;

REVOKE ALL ON FUNCTION public.get_categories_with_counts() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_podcast_languages() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_popular_creators(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_categories_with_counts() TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_podcast_languages() TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_popular_creators(integer) TO anon, authenticated, service_role;

-- Prefix suggestions follow the same visibility and aggregation boundaries.
CREATE OR REPLACE FUNCTION public.get_search_suggestions(
  p_query text,
  p_limit integer DEFAULT 5
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
  v_q text := lower(coalesce(trim(p_query), ''));
  -- Escape LIKE wildcards (%, _) and the escape char itself so user input
  -- is treated literally — the sprint requires escaped wildcard search.
  v_esc text := replace(replace(replace(v_q, chr(92), chr(92)||chr(92)), '%', chr(92)||'%'), '_', chr(92)||'_');
  v_uid uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 5), 0), 25);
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
        SELECT lower(btrim(st.query)) AS query, sum(st.search_count)::bigint AS search_count
        FROM public.search_trends st
        WHERE st.last_searched_at >= now() - interval '24 hours'
          AND char_length(btrim(st.query)) BETWEEN 2 AND 80
          AND lower(btrim(st.query)) LIKE v_esc || '%'
        GROUP BY lower(btrim(st.query))
        HAVING sum(st.search_count) >= 3
        ORDER BY sum(st.search_count) DESC, max(st.last_searched_at) DESC
        LIMIT v_limit
      ) t), '[]'::jsonb),
    'podcasts', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT p."PublicId" AS public_id, p."Title" AS title,
               pr.display_name AS creator_name, pr.avatar_url AS creator_avatar
        FROM public.podcasts p
        LEFT JOIN public.profiles pr ON pr.id = p."CreatorId"
        WHERE p."Status" = 'published' AND p."IsPublic" = true AND lower(p."Title") LIKE v_esc || '%'
        ORDER BY p."TotalPlays" DESC
        LIMIT v_limit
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
          WHERE p."Status" = 'published' AND p."IsPublic" = true
          GROUP BY p."CreatorId"
        ) uf ON uf."CreatorId" = pr.id
        WHERE u.role = 'creator'
          AND (lower(pr.display_name) LIKE v_esc || '%' OR lower(coalesce(pr.username, '')) LIKE v_esc || '%')
        ORDER BY (coalesce(cp.is_verified, false)) DESC, coalesce(uf.followers, 0) DESC
        LIMIT v_limit
      ) t), '[]'::jsonb),
    'hashtags', COALESCE((
      SELECT jsonb_agg(row_to_json(t))
      FROM (
        SELECT h.tag, h.usage_count, h.trending_score
        FROM public.hashtags h
        WHERE lower(h.tag) LIKE v_esc || '%'
        ORDER BY h.trending_score DESC, h.usage_count DESC
        LIMIT v_limit
      ) t), '[]'::jsonb)
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_search_suggestions(text, integer) TO anon, authenticated;


-- Owners retain their own private statistics; public profiles expose public totals.
CREATE OR REPLACE FUNCTION public.get_profile_stats(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
  v_is_owner boolean := coalesce(p_user_id = auth.uid(), false);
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
  WHERE "CreatorId" = p_user_id AND "Status" = 'published'
    AND (v_is_owner OR "IsPublic" = true);

  SELECT count(*) INTO v_episodes_published
  FROM public.episodes e
  JOIN public.podcasts p ON p."Id" = e."PodcastId"
  WHERE p."CreatorId" = p_user_id AND e."IsPublished" = true
    AND (v_is_owner OR (p."Status" = 'published' AND p."IsPublic" = true));

  SELECT coalesce(sum(e."PlayCount"), 0) INTO v_plays
  FROM public.episodes e
  JOIN public.podcasts p ON p."Id" = e."PodcastId"
  WHERE p."CreatorId" = p_user_id AND e."IsPublished" = true
    AND (v_is_owner OR (p."Status" = 'published' AND p."IsPublic" = true));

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
  FROM public.playlists WHERE user_id = p_user_id AND (v_is_owner OR is_public = true);

  -- Likes received on the creator's published episodes and podcasts.
  SELECT count(*) INTO v_likes
  FROM public.likes l
  WHERE
    (l.content_type = 'episode' AND EXISTS (
      SELECT 1 FROM public.episodes e
      JOIN public.podcasts p ON p."Id" = e."PodcastId"
      WHERE e."Id" = l.content_id
        AND p."CreatorId" = p_user_id
        AND (v_is_owner OR (p."Status" = 'published' AND p."IsPublic" = true))
        AND e."IsPublished" = true
    ))
    OR
    (l.content_type = 'podcast' AND EXISTS (
      SELECT 1 FROM public.podcasts p
      WHERE p."Id" = l.content_id
        AND p."CreatorId" = p_user_id
        AND (v_is_owner OR (p."Status" = 'published' AND p."IsPublic" = true))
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


-- Explicit projection keeps invoker collections compatible with contact-column revocations.
create or replace function public.get_featured_collections()
returns jsonb
language plpgsql
security invoker
set search_path = pg_catalog
as $function$
declare
  result jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', fc.id,
    'slug', fc.slug,
    'title', fc.title,
    'description', fc.description,
    'accent', fc.accent,
    'cover_url', fc.cover_url,
    'collection_type', fc.collection_type,
    'category', fc.category,
    'podcasts', coalesce((
      select jsonb_agg(row_to_json(t))
      from (
        select p."Id", p."CreatorId", p."Title", p."Description", p."Category", p."Language", p."Country", p."CoverImageUrl", p."BannerImageUrl", p."IsPublic", p."IsVerified", p."FollowersCount", p."EpisodeCount", p."TotalPlays", p."CreatedAt", p."UpdatedAt", p."PublicId", p."Subtitle", p."Status", p."ScheduledFor", p."PublishedAt", p."IsExplicit", p."Tags", p."Author", p."Copyright", p."Keywords", p."is_explicit", p."age_rating", p."content_warnings", pr.display_name as creator_name, pr.avatar_url as creator_avatar
        from public.podcasts p
        left join public.profiles pr on pr.id = p."CreatorId"
        where p."Status" = 'published' and p."IsPublic" = true
          and (fc.collection_type <> 'category' or p."Category" = fc.category)
          and (fc.collection_type <> 'new_releases' or p."PublishedAt" >= now() - interval '30 days')
        order by case fc.collection_type
                   when 'editor_picks' then p."TotalPlays"
                   when 'trending_week' then p."TotalPlays"
                   when 'most_shared' then p."FollowersCount"
                   when 'new_releases' then extract(epoch from p."PublishedAt")
                   else p."TotalPlays"
                 end desc, p."TotalPlays" desc
        limit 6
      ) t), '[]'::jsonb)
    ) order by fc.sort_order, fc.id)) into result
  from public.featured_collections fc
  where fc.is_active;

  return coalesce(result, '[]'::jsonb);
end;
$function$;

REVOKE ALL ON FUNCTION public.get_search_suggestions(text,integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_featured_collections() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_search_suggestions(text,integer) TO anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_featured_collections() TO anon,authenticated,service_role;

