-- Never derive application administrator privileges from user-editable
-- Supabase Auth user_metadata. Only the trusted public.users.role field is
-- authoritative for administrator checks.
CREATE OR REPLACE FUNCTION public.is_admin(user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT
    auth.uid() IS NOT NULL
    AND (user_id = auth.uid() OR public.is_admin())
    AND EXISTS (
      SELECT 1
      FROM public.users
      WHERE id = user_id
        AND role IN ('admin', 'super_admin')
    );
$function$;
