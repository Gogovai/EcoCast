-- Defense in depth for legacy administrative and authentication tables.
-- Keep SELECT grants so callers receive an empty RLS-filtered result (rather
-- than a permission error); explicitly deny client rows and remove all writes.
-- This preserves the existing app contract while preventing direct mutation.
DO $$
DECLARE
  table_name text;
  protected_tables text[] := ARRAY[
    '__EFMigrationsHistory',
    'admin_permissions',
    'app_secrets',
    'audit_logs',
    'refresh_tokens',
    'roles',
    'user_roles'
  ];
BEGIN
  FOREACH table_name IN ARRAY protected_tables LOOP
    IF to_regclass(format('public.%I', table_name)) IS NOT NULL THEN
      EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', table_name);
      EXECUTE format(
        'DROP POLICY IF EXISTS client_access_denied ON public.%I',
        table_name
      );
      EXECUTE format(
        'CREATE POLICY client_access_denied ON public.%I AS RESTRICTIVE FOR ALL TO anon, authenticated USING (false) WITH CHECK (false)',
        table_name
      );
      EXECUTE format(
        'REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER ON TABLE public.%I FROM PUBLIC, anon, authenticated',
        table_name
      );
    END IF;
  END LOOP;
END
$$;
