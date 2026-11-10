-- EcoCast security: RLS does not guard TRUNCATE or table DDL privileges.
-- Neither anonymous nor signed-in clients require these powers. The
-- backend service role and migration owner retain their privileges.
--
-- A 2026-11-09 production audit found authenticated had TRUNCATE on 90
-- public tables and anon on 85; restrict every public table rather than
-- relying on individual RLS policies.
REVOKE TRUNCATE, REFERENCES, TRIGGER ON ALL TABLES IN SCHEMA public
  FROM anon, authenticated, PUBLIC;

-- Tables created by the migration owner should not inherit these powers.
ALTER DEFAULT PRIVILEGES IN SCHEMA public
  REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLES
  FROM anon, authenticated, PUBLIC;
