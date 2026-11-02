-- Return only discovery fields from the privileged room-list RPC.
-- Preserve the existing argument signature so current Flutter clients continue
-- to work, but never expose recording metadata or internal audio-control fields.

DROP FUNCTION public.get_live_rooms(text, text, uuid, integer, integer);

CREATE FUNCTION public.get_live_rooms(
  p_category text DEFAULT NULL,
  p_search text DEFAULT NULL,
  p_viewer_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS TABLE (
  "PublicId" bigint,
  "HostCreatorId" uuid,
  "Title" character varying,
  "Description" character varying,
  "Category" character varying,
  "Language" character varying,
  "CoverImageUrl" character varying,
  "Status" character varying,
  "ListenerCount" integer,
  "StartedAt" timestamp with time zone,
  "IsLocked" boolean,
  "FollowersOnly" boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
DECLARE
  v_search text := NULLIF(left(trim(COALESCE(p_search, '')), 120), '');
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_offset integer := LEAST(GREATEST(COALESCE(p_offset, 0), 0), 1000000);
BEGIN
  -- Lazy self-heal: never return a stale room.
  PERFORM public.end_stale_rooms();

  RETURN QUERY
  SELECT
    r."PublicId",
    r."HostCreatorId",
    r."Title",
    r."Description",
    r."Category",
    r."Language",
    r."CoverImageUrl",
    r."Status",
    r."ListenerCount",
    r."StartedAt",
    r."IsLocked",
    r."FollowersOnly"
  FROM public.live_audio_rooms AS r
  LEFT JOIN public.user_follows AS f
    ON f.follower_id = auth.uid()
   AND f.following_id = r."HostCreatorId"
  WHERE r."Status" = 'live'
    AND (p_category IS NULL OR r."Category" = p_category)
    AND (
      v_search IS NULL
      OR r."Title" ILIKE '%' || v_search || '%'
      OR r."Description" ILIKE '%' || v_search || '%'
    )
  ORDER BY
    (f.following_id IS NOT NULL) DESC,
    r."ListenerCount" DESC,
    r."StartedAt" DESC
  LIMIT v_limit
  OFFSET v_offset;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_live_rooms(text, text, uuid, integer, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_live_rooms(text, text, uuid, integer, integer)
  TO anon, authenticated, service_role;
;