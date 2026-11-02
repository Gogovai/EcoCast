-- Public trending-search suggestions must represent aggregated interest, not
-- reveal individual low-volume searches. Group case variants and only return
-- queries with at least three searches in the last 24 hours.
CREATE OR REPLACE FUNCTION public.get_trending_searches(p_limit integer DEFAULT 12)
RETURNS TABLE(query text, search_count bigint)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
  SELECT
    lower(btrim(st.query)) AS query,
    sum(st.search_count)::bigint AS search_count
  FROM public.search_trends AS st
  WHERE st.last_searched_at >= now() - interval '24 hours'
    AND char_length(btrim(st.query)) BETWEEN 2 AND 80
  GROUP BY lower(btrim(st.query))
  HAVING sum(st.search_count) >= 3
  ORDER BY sum(st.search_count) DESC, max(st.last_searched_at) DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 12), 1), 25);
$function$;

REVOKE ALL ON FUNCTION public.get_trending_searches(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_trending_searches(integer) TO anon, authenticated, service_role;
;