-- Applied to Supabase project rxhtbajuimtfnjbqhfji as 20261107052218.
-- Owner-scoped private-profile read used before restricting broad profile SELECT.
-- Do not grant EXECUTE to PUBLIC or anon; row is always derived from auth.uid().
CREATE OR REPLACE FUNCTION public.get_my_profile_sensitive()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT jsonb_build_object(
    'contact_email', p.contact_email,
    'date_of_birth', p.date_of_birth,
    'age_verified', p.age_verified,
    'age_verification_method', p.age_verification_method,
    'age_verified_at', p.age_verified_at
  )
  FROM public.profiles AS p
  WHERE p.id = (SELECT auth.uid());
$function$;

REVOKE ALL ON FUNCTION public.get_my_profile_sensitive() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_profile_sensitive() TO authenticated;
