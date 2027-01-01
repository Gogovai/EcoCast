-- Preserve the isolated RPC architecture: update the privileged
-- implementation in rpc_internal and leave the public invoker wrapper intact.
CREATE OR REPLACE FUNCTION rpc_internal.get_profile_stats(p_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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

  WITH visible_episodes AS (
    SELECT e."Id", e."PlayCount"
    FROM public.episodes e
    LEFT JOIN public.podcasts p ON p."Id" = e."PodcastId"
    WHERE ((e."PodcastId" IS NULL AND e."CreatorId" = p_user_id)
           OR p."CreatorId" = p_user_id)
      AND e."IsPublished"
      AND (v_is_owner OR (
        e."Status" = 'published'
        AND (e."PodcastId" IS NULL OR (p."Status" = 'published' AND p."IsPublic"))
      ))
  )
  SELECT count(*), coalesce(sum("PlayCount"), 0),
         (SELECT count(*) FROM public.likes l
          JOIN visible_episodes liked ON liked."Id" = l.content_id
          WHERE l.content_type = 'episode')
    INTO v_episodes_published, v_plays, v_likes
  FROM visible_episodes;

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

  SELECT v_likes + count(*) INTO v_likes
  FROM public.likes l
  JOIN public.podcasts p ON p."Id" = l.content_id
  WHERE l.content_type = 'podcast' AND p."CreatorId" = p_user_id
    AND p."Status" = 'published' AND (v_is_owner OR p."IsPublic");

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
$function$;

REVOKE ALL ON FUNCTION rpc_internal.get_profile_stats(uuid) FROM public, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION rpc_internal.get_profile_stats(uuid) TO anon, authenticated, service_role;
