-- Exact SQL captured from the migration recorded in production Supabase.
-- Canonical version: 20261104151353; recorded name: fix_profile_follow_counts.
-- Keep both public relationship counters accurate in profile lists and search.
-- Counts are derived from the canonical user_follows relation (not cached UI state).

CREATE OR REPLACE FUNCTION public.search_profiles(p_query text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_query text;
  v_pattern text;
  v_result jsonb;
BEGIN
  IF p_query IS NULL OR btrim(p_query) = '' THEN
    RETURN '[]'::jsonb;
  END IF;

  v_query := lower(btrim(p_query));
  v_query := replace(replace(replace(v_query, E'\\', E'\\\\'), '%', E'\\%'), '_', E'\\_');
  v_pattern := '%' || v_query || '%';

  SELECT coalesce(jsonb_agg(row_to_json(t)::jsonb), '[]'::jsonb)
    INTO v_result
  FROM (
    SELECT
      u.id AS user_id,
      coalesce(p.display_name, u.full_name, '') AS display_name,
      coalesce(p.username, u.username, '') AS username,
      coalesce(p.avatar_url, u.avatar_url, '') AS avatar_url,
      coalesce(p.cover_url, '') AS cover_url,
      coalesce(p.bio, '') AS bio,
      u.role,
      coalesce(cp.is_verified, false) AS verified,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.following_id = u.id) AS followers,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.follower_id = u.id) AS following
    FROM public.users u
    LEFT JOIN public.profiles p ON p.id = u.id
    LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
    WHERE u.id <> coalesce(auth.uid(), '00000000-0000-0000-0000-000000000000')
      AND (
        lower(coalesce(p.username, u.username, '')) LIKE v_pattern
        OR lower(coalesce(p.display_name, u.full_name, '')) LIKE v_pattern
      )
    ORDER BY followers DESC, u.created_at DESC
    LIMIT 20
  ) t;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_followers(
  p_user_id uuid,
  p_limit int DEFAULT 25,
  p_offset int DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result jsonb;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT coalesce(jsonb_agg(row_to_json(t)::jsonb), '[]'::jsonb)
    INTO v_result
  FROM (
    SELECT
      u.id AS user_id,
      coalesce(p.display_name, u.full_name, '') AS display_name,
      coalesce(p.username, u.username, '') AS username,
      coalesce(p.avatar_url, u.avatar_url, '') AS avatar_url,
      coalesce(p.bio, '') AS bio,
      u.role,
      coalesce(cp.is_verified, false) AS verified,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.following_id = u.id) AS followers,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.follower_id = u.id) AS following,
      f.created_at AS followed_at
    FROM public.user_follows f
    JOIN public.users u ON u.id = f.follower_id
    LEFT JOIN public.profiles p ON p.id = u.id
    LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
    WHERE f.following_id = p_user_id
    ORDER BY f.created_at DESC
    LIMIT least(greatest(p_limit, 1), 100) OFFSET greatest(p_offset, 0)
  ) t;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_following(
  p_user_id uuid,
  p_limit int DEFAULT 25,
  p_offset int DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result jsonb;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT coalesce(jsonb_agg(row_to_json(t)::jsonb), '[]'::jsonb)
    INTO v_result
  FROM (
    SELECT
      u.id AS user_id,
      coalesce(p.display_name, u.full_name, '') AS display_name,
      coalesce(p.username, u.username, '') AS username,
      coalesce(p.avatar_url, u.avatar_url, '') AS avatar_url,
      coalesce(p.bio, '') AS bio,
      u.role,
      coalesce(cp.is_verified, false) AS verified,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.following_id = u.id) AS followers,
      (SELECT count(*) FROM public.user_follows f
        WHERE f.follower_id = u.id) AS following,
      f.created_at AS followed_at
    FROM public.user_follows f
    JOIN public.users u ON u.id = f.following_id
    LEFT JOIN public.profiles p ON p.id = u.id
    LEFT JOIN public.creator_profiles cp ON cp.user_id = u.id
    WHERE f.follower_id = p_user_id
    ORDER BY f.created_at DESC
    LIMIT least(greatest(p_limit, 1), 100) OFFSET greatest(p_offset, 0)
  ) t;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.search_profiles(text) FROM public;
GRANT EXECUTE ON FUNCTION public.search_profiles(text) TO authenticated, anon;
REVOKE ALL ON FUNCTION public.get_followers(uuid, int, int) FROM public;
GRANT EXECUTE ON FUNCTION public.get_followers(uuid, int, int) TO authenticated, anon;
REVOKE ALL ON FUNCTION public.get_following(uuid, int, int) FROM public;
GRANT EXECUTE ON FUNCTION public.get_following(uuid, int, int) TO authenticated, anon;

