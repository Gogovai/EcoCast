-- Episode ownership also applies to standalone episodes. Resolve public author
-- presentation from profiles, and bound the rows before aggregating the feed.
CREATE OR REPLACE FUNCTION public.get_creator_comments(p_limit integer DEFAULT 50)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;
  RETURN COALESCE((
    SELECT jsonb_agg(to_jsonb(comment_row) ORDER BY comment_row.created_at DESC, comment_row.id DESC)
    FROM (
      SELECT c.id, e."PublicId" AS episode_public_id, e."Title" AS episode_title,
        c.body, c.likes_count AS likes, c.created_at,
        COALESCE(NULLIF(btrim(pr.display_name), ''), 'Listener') AS author_name,
        COALESCE(pr.avatar_url, '') AS author_avatar
      FROM public.comments c
      JOIN public.episodes e ON e."Id" = c.episode_id
      LEFT JOIN public.podcasts p ON p."Id" = e."PodcastId"
      LEFT JOIN public.profiles pr ON pr.id = c.user_id
      WHERE COALESCE(e."CreatorId", p."CreatorId") = v_uid
      ORDER BY c.created_at DESC, c.id DESC
      LIMIT GREATEST(LEAST(COALESCE(p_limit, 50), 100), 1)
    ) AS comment_row
  ), '[]'::jsonb);
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_episode_comment(p_comment_id bigint)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.comments c
  WHERE c.id = p_comment_id
    AND EXISTS (
      SELECT 1
      FROM public.episodes e
      LEFT JOIN public.podcasts p ON p."Id" = e."PodcastId"
      WHERE e."Id" = c.episode_id
        AND COALESCE(e."CreatorId", p."CreatorId") = v_uid
    );
  RETURN FOUND;
END;
$$;

-- These are authenticated moderation entry points, not anonymous APIs.
REVOKE EXECUTE ON FUNCTION public.get_creator_comments(integer) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.delete_episode_comment(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_creator_comments(integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_episode_comment(bigint) TO authenticated;
