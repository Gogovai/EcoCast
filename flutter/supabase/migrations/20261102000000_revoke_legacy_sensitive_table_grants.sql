-- Defense in depth for legacy administrative and authentication tables.
-- RLS with no policies already denies client rows, but broad table ACLs leave
-- these tables unnecessarily exposed if a policy is ever added accidentally.
-- Revoke direct client privileges while preserving owner/service_role access.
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
      EXECUTE format(
        'REVOKE ALL PRIVILEGES ON TABLE public.%I FROM PUBLIC, anon, authenticated',
        table_name
      );
    END IF;
  END LOOP;
END
$$;
