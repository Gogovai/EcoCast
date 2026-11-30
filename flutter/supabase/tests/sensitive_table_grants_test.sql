BEGIN;
SELECT plan(24);

SELECT ok(
  CASE WHEN to_regclass('public."__EFMigrationsHistory"') IS NULL THEN true ELSE NOT (
    has_table_privilege('anon', 'public."__EFMigrationsHistory"', 'INSERT') OR
    has_table_privilege('anon', 'public."__EFMigrationsHistory"', 'UPDATE') OR
    has_table_privilege('anon', 'public."__EFMigrationsHistory"', 'DELETE') OR
    has_table_privilege('anon', 'public."__EFMigrationsHistory"', 'TRUNCATE') OR
    has_table_privilege('anon', 'public."__EFMigrationsHistory"', 'REFERENCES') OR
    has_table_privilege('anon', 'public."__EFMigrationsHistory"', 'TRIGGER')
  ) END,
  'anon has no write privileges on __EFMigrationsHistory'
);

SELECT ok(
  CASE WHEN to_regclass('public."__EFMigrationsHistory"') IS NULL THEN true ELSE NOT (
    has_table_privilege('authenticated', 'public."__EFMigrationsHistory"', 'INSERT') OR
    has_table_privilege('authenticated', 'public."__EFMigrationsHistory"', 'UPDATE') OR
    has_table_privilege('authenticated', 'public."__EFMigrationsHistory"', 'DELETE') OR
    has_table_privilege('authenticated', 'public."__EFMigrationsHistory"', 'TRUNCATE') OR
    has_table_privilege('authenticated', 'public."__EFMigrationsHistory"', 'REFERENCES') OR
    has_table_privilege('authenticated', 'public."__EFMigrationsHistory"', 'TRIGGER')
  ) END,
  'authenticated has no write privileges on __EFMigrationsHistory'
);

SELECT ok(
  CASE WHEN to_regclass('public.admin_permissions') IS NULL THEN true ELSE NOT (
    has_table_privilege('anon', 'public.admin_permissions', 'INSERT') OR
    has_table_privilege('anon', 'public.admin_permissions', 'UPDATE') OR
    has_table_privilege('anon', 'public.admin_permissions', 'DELETE') OR
    has_table_privilege('anon', 'public.admin_permissions', 'TRUNCATE') OR
    has_table_privilege('anon', 'public.admin_permissions', 'REFERENCES') OR
    has_table_privilege('anon', 'public.admin_permissions', 'TRIGGER')
  ) END,
  'anon has no write privileges on admin_permissions'
);

SELECT ok(
  CASE WHEN to_regclass('public.admin_permissions') IS NULL THEN true ELSE NOT (
    has_table_privilege('authenticated', 'public.admin_permissions', 'INSERT') OR
    has_table_privilege('authenticated', 'public.admin_permissions', 'UPDATE') OR
    has_table_privilege('authenticated', 'public.admin_permissions', 'DELETE') OR
    has_table_privilege('authenticated', 'public.admin_permissions', 'TRUNCATE') OR
    has_table_privilege('authenticated', 'public.admin_permissions', 'REFERENCES') OR
    has_table_privilege('authenticated', 'public.admin_permissions', 'TRIGGER')
  ) END,
  'authenticated has no write privileges on admin_permissions'
);

SELECT ok(
  CASE WHEN to_regclass('public.app_secrets') IS NULL THEN true ELSE NOT (
    has_table_privilege('anon', 'public.app_secrets', 'INSERT') OR
    has_table_privilege('anon', 'public.app_secrets', 'UPDATE') OR
    has_table_privilege('anon', 'public.app_secrets', 'DELETE') OR
    has_table_privilege('anon', 'public.app_secrets', 'TRUNCATE') OR
    has_table_privilege('anon', 'public.app_secrets', 'REFERENCES') OR
    has_table_privilege('anon', 'public.app_secrets', 'TRIGGER')
  ) END,
  'anon has no write privileges on app_secrets'
);

SELECT ok(
  CASE WHEN to_regclass('public.app_secrets') IS NULL THEN true ELSE NOT (
    has_table_privilege('authenticated', 'public.app_secrets', 'INSERT') OR
    has_table_privilege('authenticated', 'public.app_secrets', 'UPDATE') OR
    has_table_privilege('authenticated', 'public.app_secrets', 'DELETE') OR
    has_table_privilege('authenticated', 'public.app_secrets', 'TRUNCATE') OR
    has_table_privilege('authenticated', 'public.app_secrets', 'REFERENCES') OR
    has_table_privilege('authenticated', 'public.app_secrets', 'TRIGGER')
  ) END,
  'authenticated has no write privileges on app_secrets'
);

SELECT ok(
  CASE WHEN to_regclass('public.audit_logs') IS NULL THEN true ELSE NOT (
    has_table_privilege('anon', 'public.audit_logs', 'INSERT') OR
    has_table_privilege('anon', 'public.audit_logs', 'UPDATE') OR
    has_table_privilege('anon', 'public.audit_logs', 'DELETE') OR
    has_table_privilege('anon', 'public.audit_logs', 'TRUNCATE') OR
    has_table_privilege('anon', 'public.audit_logs', 'REFERENCES') OR
    has_table_privilege('anon', 'public.audit_logs', 'TRIGGER')
  ) END,
  'anon has no write privileges on audit_logs'
);

SELECT ok(
  CASE WHEN to_regclass('public.audit_logs') IS NULL THEN true ELSE NOT (
    has_table_privilege('authenticated', 'public.audit_logs', 'INSERT') OR
    has_table_privilege('authenticated', 'public.audit_logs', 'UPDATE') OR
    has_table_privilege('authenticated', 'public.audit_logs', 'DELETE') OR
    has_table_privilege('authenticated', 'public.audit_logs', 'TRUNCATE') OR
    has_table_privilege('authenticated', 'public.audit_logs', 'REFERENCES') OR
    has_table_privilege('authenticated', 'public.audit_logs', 'TRIGGER')
  ) END,
  'authenticated has no write privileges on audit_logs'
);

SELECT ok(
  CASE WHEN to_regclass('public.refresh_tokens') IS NULL THEN true ELSE NOT (
    has_table_privilege('anon', 'public.refresh_tokens', 'INSERT') OR
    has_table_privilege('anon', 'public.refresh_tokens', 'UPDATE') OR
    has_table_privilege('anon', 'public.refresh_tokens', 'DELETE') OR
    has_table_privilege('anon', 'public.refresh_tokens', 'TRUNCATE') OR
    has_table_privilege('anon', 'public.refresh_tokens', 'REFERENCES') OR
    has_table_privilege('anon', 'public.refresh_tokens', 'TRIGGER')
  ) END,
  'anon has no write privileges on refresh_tokens'
);

SELECT ok(
  CASE WHEN to_regclass('public.refresh_tokens') IS NULL THEN true ELSE NOT (
    has_table_privilege('authenticated', 'public.refresh_tokens', 'INSERT') OR
    has_table_privilege('authenticated', 'public.refresh_tokens', 'UPDATE') OR
    has_table_privilege('authenticated', 'public.refresh_tokens', 'DELETE') OR
    has_table_privilege('authenticated', 'public.refresh_tokens', 'TRUNCATE') OR
    has_table_privilege('authenticated', 'public.refresh_tokens', 'REFERENCES') OR
    has_table_privilege('authenticated', 'public.refresh_tokens', 'TRIGGER')
  ) END,
  'authenticated has no write privileges on refresh_tokens'
);

SELECT ok(
  CASE WHEN to_regclass('public.roles') IS NULL THEN true ELSE NOT (
    has_table_privilege('anon', 'public.roles', 'INSERT') OR
    has_table_privilege('anon', 'public.roles', 'UPDATE') OR
    has_table_privilege('anon', 'public.roles', 'DELETE') OR
    has_table_privilege('anon', 'public.roles', 'TRUNCATE') OR
    has_table_privilege('anon', 'public.roles', 'REFERENCES') OR
    has_table_privilege('anon', 'public.roles', 'TRIGGER')
  ) END,
  'anon has no write privileges on roles'
);

SELECT ok(
  CASE WHEN to_regclass('public.roles') IS NULL THEN true ELSE NOT (
    has_table_privilege('authenticated', 'public.roles', 'INSERT') OR
    has_table_privilege('authenticated', 'public.roles', 'UPDATE') OR
    has_table_privilege('authenticated', 'public.roles', 'DELETE') OR
    has_table_privilege('authenticated', 'public.roles', 'TRUNCATE') OR
    has_table_privilege('authenticated', 'public.roles', 'REFERENCES') OR
    has_table_privilege('authenticated', 'public.roles', 'TRIGGER')
  ) END,
  'authenticated has no write privileges on roles'
);

SELECT ok(
  CASE WHEN to_regclass('public.user_roles') IS NULL THEN true ELSE NOT (
    has_table_privilege('anon', 'public.user_roles', 'INSERT') OR
    has_table_privilege('anon', 'public.user_roles', 'UPDATE') OR
    has_table_privilege('anon', 'public.user_roles', 'DELETE') OR
    has_table_privilege('anon', 'public.user_roles', 'TRUNCATE') OR
    has_table_privilege('anon', 'public.user_roles', 'REFERENCES') OR
    has_table_privilege('anon', 'public.user_roles', 'TRIGGER')
  ) END,
  'anon has no write privileges on user_roles'
);

SELECT ok(
  CASE WHEN to_regclass('public.user_roles') IS NULL THEN true ELSE NOT (
    has_table_privilege('authenticated', 'public.user_roles', 'INSERT') OR
    has_table_privilege('authenticated', 'public.user_roles', 'UPDATE') OR
    has_table_privilege('authenticated', 'public.user_roles', 'DELETE') OR
    has_table_privilege('authenticated', 'public.user_roles', 'TRUNCATE') OR
    has_table_privilege('authenticated', 'public.user_roles', 'REFERENCES') OR
    has_table_privilege('authenticated', 'public.user_roles', 'TRIGGER')
  ) END,
  'authenticated has no write privileges on user_roles'
);

SELECT ok(
  CASE WHEN to_regclass('public."__EFMigrationsHistory"') IS NULL THEN true ELSE EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = '__EFMigrationsHistory'
      AND policyname = 'client_access_denied'
      AND cmd = 'ALL'
      AND permissive = 'RESTRICTIVE'
      AND qual = 'false'
      AND with_check = 'false'
  ) END,
  '__EFMigrationsHistory has an explicit deny-all client policy'
);

SELECT ok(
  CASE WHEN to_regclass('public.admin_permissions') IS NULL THEN true ELSE EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'admin_permissions'
      AND policyname = 'client_access_denied'
      AND cmd = 'ALL'
      AND qual = 'false'
      AND with_check = 'false'
  ) END,
  'admin_permissions has an explicit deny-all client policy'
);

SELECT ok(
  CASE WHEN to_regclass('public.app_secrets') IS NULL THEN true ELSE EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'app_secrets'
      AND policyname = 'client_access_denied'
      AND cmd = 'ALL'
      AND qual = 'false'
      AND with_check = 'false'
  ) END,
  'app_secrets has an explicit deny-all client policy'
);

SELECT ok(
  CASE WHEN to_regclass('public.audit_logs') IS NULL THEN true ELSE EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'audit_logs'
      AND policyname = 'client_access_denied'
      AND cmd = 'ALL'
      AND qual = 'false'
      AND with_check = 'false'
  ) END,
  'audit_logs has an explicit deny-all client policy'
);

SELECT ok(
  CASE WHEN to_regclass('public.refresh_tokens') IS NULL THEN true ELSE EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'refresh_tokens'
      AND policyname = 'client_access_denied'
      AND cmd = 'ALL'
      AND qual = 'false'
      AND with_check = 'false'
  ) END,
  'refresh_tokens has an explicit deny-all client policy'
);

SELECT ok(
  CASE WHEN to_regclass('public.roles') IS NULL THEN true ELSE EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'roles'
      AND policyname = 'client_access_denied'
      AND cmd = 'ALL'
      AND qual = 'false'
      AND with_check = 'false'
  ) END,
  'roles has an explicit deny-all client policy'
);

SELECT ok(
  CASE WHEN to_regclass('public.user_roles') IS NULL THEN true ELSE EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_roles'
      AND policyname = 'client_access_denied'
      AND cmd = 'ALL'
      AND qual = 'false'
      AND with_check = 'false'
  ) END,
  'user_roles has an explicit deny-all client policy'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM (VALUES ('anon'), ('authenticated')) AS client(role_name)
    WHERE has_any_column_privilege(role_name, 'public.bible_scripture_cache', 'INSERT, UPDATE')
      OR has_table_privilege(role_name, 'public.bible_scripture_cache', 'DELETE, TRUNCATE')
  ),
  'clients cannot modify shared scripture cache entries'
);

SELECT ok(
  has_table_privilege('anon', 'public.bible_scripture_cache', 'SELECT')
  AND has_table_privilege('authenticated', 'public.bible_scripture_cache', 'SELECT')
  AND has_table_privilege('service_role', 'public.bible_scripture_cache', 'INSERT'),
  'shared cache reads and backend population remain available'
);

SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'bible_scripture_cache'
      AND cmd = 'INSERT' AND roles = ARRAY['service_role']::name[]
  ),
  'shared cache insert policy is restricted to the backend'
);

SELECT * FROM finish();
ROLLBACK;
