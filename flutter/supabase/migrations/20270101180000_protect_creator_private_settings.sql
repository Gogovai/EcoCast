-- Creator-facing profile metadata is public, but account privacy settings and
-- premium subscription timestamps are not. Keep safe public columns readable,
-- and expose the private settings only through an authenticated self-service RPC.
REVOKE SELECT ON TABLE public.creator_profiles FROM anon, authenticated;
REVOKE SELECT (followers_settings, visibility_settings, premium_verified, premium_until)
  ON TABLE public.creator_profiles FROM anon, authenticated;

GRANT SELECT (user_id, categories, languages, social_links, donation_links,
  podcast_links, is_verified, created_at, updated_at)
  ON TABLE public.creator_profiles TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_my_creator_private_settings()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT jsonb_build_object(
    'followers_settings', cp.followers_settings,
    'visibility_settings', cp.visibility_settings
  )
  FROM public.creator_profiles cp
  WHERE cp.user_id = auth.uid()
  LIMIT 1;
$function$;

REVOKE ALL ON FUNCTION public.get_my_creator_private_settings() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_creator_private_settings() TO authenticated;
