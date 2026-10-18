CREATE OR REPLACE FUNCTION public.get_episode_stats(p_episode_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_row public.episodes%ROWTYPE;
  v_creator_id uuid;
  v_likes bigint;
  v_comments bigint;
  v_downloads bigint;
  v_bookmarks bigint;
BEGIN
  SELECT * INTO v_row
  FROM public.episodes
  WHERE "Id" = p_episode_id;

  IF v_row."Id" IS NULL THEN
    RETURN NULL;
  END IF;

  -- Published episode stats are public. Draft/unpublished episodes are only
  -- visible to their owning creator or a trusted administrator.
  IF NOT (
    COALESCE(v_row."IsPublished", false)
    AND v_row."Status" = 'published'
    AND EXISTS (
      SELECT 1
      FROM public.podcasts p
      WHERE p."Id" = v_row."PodcastId"
        AND p."Status" = 'published'
    )
  ) THEN
    SELECT p."CreatorId"
      INTO v_creator_id
    FROM public.podcasts p
    WHERE p."Id" = v_row."PodcastId";

    IF auth.uid() IS NULL
       OR (auth.uid() IS DISTINCT FROM v_creator_id
           AND NOT public.is_admin(auth.uid())) THEN
      RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
    END IF;
  END IF;

  SELECT count(*) INTO v_likes
  FROM public.likes
  WHERE content_type = 'episode' AND content_id = p_episode_id;

  SELECT count(*) INTO v_comments
  FROM public.comments
  WHERE episode_id = p_episode_id;

  SELECT count(*) INTO v_downloads
  FROM public.episode_downloads
  WHERE episode_id = p_episode_id;

  SELECT count(*) INTO v_bookmarks
  FROM public.bookmarks
  WHERE content_type = 'episode' AND content_id = p_episode_id;

  RETURN jsonb_build_object(
    'episode_id', v_row."Id",
    'public_id', v_row."PublicId",
    'title', v_row."Title",
    'plays', v_row."PlayCount",
    'likes', v_likes,
    'comments', v_comments,
    'downloads', v_downloads,
    'bookmarks', v_bookmarks,
    'duration_seconds', extract(epoch from v_row."Duration")::int,
    'published_at', v_row."PublishedAt",
    'status', v_row."Status"
  );
END;
$function$;
