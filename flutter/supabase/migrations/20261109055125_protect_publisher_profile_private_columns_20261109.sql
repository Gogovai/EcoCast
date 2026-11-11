-- Protect personally identifying fields from broad REST SELECT.
-- Safe public columns remain selectable; owner-only data uses SECURITY DEFINER
-- RPCs that explicitly verify auth.uid(). Do not grant SELECT * back.
REVOKE SELECT ON TABLE public.profiles FROM authenticated;
REVOKE SELECT (contact_email, date_of_birth, age_verified,
               age_verification_method, age_verified_at)
  ON TABLE public.profiles FROM authenticated;
GRANT SELECT (id, display_name, username, bio, avatar_url, cover_url,
              website, country, created_at, updated_at)
  ON TABLE public.profiles TO authenticated;

-- The creator's private publisher details cannot be selected from public
-- published podcast rows, even by another signed-in account.
REVOKE SELECT ON TABLE public.podcasts FROM anon, authenticated;
REVOKE SELECT ("OwnerName", "OwnerEmail") ON TABLE public.podcasts
  FROM anon, authenticated;
GRANT SELECT ("Id", "CreatorId", "Title", "Description", "Category", "Language", "Country", "CoverImageUrl", "BannerImageUrl", "IsPublic", "IsVerified", "FollowersCount", "EpisodeCount", "TotalPlays", "CreatedAt", "UpdatedAt", "PublicId", "Subtitle", "Status", "ScheduledFor", "PublishedAt", "IsExplicit", "Tags", "Author", "Copyright", "Keywords", "is_explicit", "age_rating", "content_warnings")
  ON TABLE public.podcasts TO anon, authenticated;

-- Do not use table SELECT on profiles to fetch private details.
REVOKE ALL ON FUNCTION public.get_my_profile_sensitive() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_profile_sensitive()
  TO authenticated;

CREATE OR REPLACE FUNCTION public.get_my_podcast_owner_details(
  p_public_id bigint
) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT jsonb_build_object(
    'owner_name', p."OwnerName",
    'owner_email', p."OwnerEmail"
  )
  FROM public.podcasts p
  WHERE p."PublicId" = p_public_id
    AND p."CreatorId" = (SELECT auth.uid());
$function$;
REVOKE ALL ON FUNCTION public.get_my_podcast_owner_details(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_podcast_owner_details(bigint)
  TO authenticated;

