-- An access JWT can remain cryptographically valid after delete_account()
-- removes auth.users. Folder ownership alone must not authorize that stale
-- identity to read private files or create/mutate orphaned objects.
-- This helper reports only the caller's continued existence. Keeping it in
-- an unexposed schema avoids adding an Auth-table lookup to the public API.
CREATE SCHEMA IF NOT EXISTS ecocast_private;
REVOKE ALL ON SCHEMA ecocast_private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA ecocast_private TO authenticated;

CREATE OR REPLACE FUNCTION ecocast_private.has_current_auth_user()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
  SELECT EXISTS (
    SELECT 1 FROM auth.users
    WHERE id = (SELECT auth.uid())
  );
$$;
REVOKE ALL ON FUNCTION ecocast_private.has_current_auth_user() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION ecocast_private.has_current_auth_user() TO authenticated;

-- Restrictive policies are ANDed with the existing owner/reviewer/subscriber
-- policies. Valid accounts still need those existing permissions; this adds
-- one common liveness check without duplicating or broadening any of them.
-- The scalar subqueries let PostgreSQL evaluate the lookup once per query.
DROP POLICY IF EXISTS storage_requires_current_auth_user ON storage.objects;
CREATE POLICY storage_requires_current_auth_user
  ON storage.objects AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT ecocast_private.has_current_auth_user()))
  WITH CHECK ((SELECT ecocast_private.has_current_auth_user()));

