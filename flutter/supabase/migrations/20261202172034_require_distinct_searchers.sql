CREATE OR REPLACE FUNCTION public.get_search_suggestions(p_query text, p_limit integer DEFAULT 5)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
        SELECT lower(btrim(st.query)) AS query, count(distinct st.user_id)::bigint AS search_count
        FROM public.search_history st
        WHERE st.created_at >= now() - interval '24 hours'
          AND char_length(btrim(st.query)) BETWEEN 2 AND 80
          AND lower(btrim(st.query)) LIKE v_esc || '%'
        GROUP BY lower(btrim(st.query))
        HAVING count(distinct st.user_id) >= 3
        ORDER BY count(distinct st.user_id) DESC, max(st.created_at) DESC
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
$function$;

CREATE OR REPLACE FUNCTION public.get_trending_searches(p_limit integer DEFAULT 12)
 RETURNS TABLE(query text, search_count bigint)
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT
    lower(btrim(st.query)) AS query,
    count(distinct st.user_id)::bigint AS search_count
  FROM public.search_history AS st
  WHERE st.created_at >= now() - interval '24 hours'
    AND char_length(btrim(st.query)) BETWEEN 2 AND 80
  GROUP BY lower(btrim(st.query))
  HAVING count(distinct st.user_id) >= 3
  ORDER BY count(distinct st.user_id) DESC, max(st.created_at) DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 12), 1), 25);
$function$;
