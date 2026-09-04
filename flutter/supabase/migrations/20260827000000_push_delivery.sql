-- ═════════════════════════════════════════════════════════════════════
-- Push delivery — the authoritative trigger → push-notify bridge
--
-- Completes the notification chain that Sprint 11 left open:
--
--   DB event → notify_user → notifications row
--        ↓ (THIS migration)
--   AFTER INSERT trigger → pg_net (async HTTP) → push-notify
--        ↓
--   FCM / APNs → user device
--
-- Security model (unchanged, enforced here):
--   • Users CANNOT invoke push-notify. The endpoint is unauthenticated
--     (webhook-style, verify_jwt=false) and push-notify itself rejects
--     anything that is not `Authorization: Bearer <service-role key>`
--     or `Authorization: Bearer <PUSH_NOTIFY_SECRET>` (the dedicated,
--     limited-scope credential the trigger uses — the database never
--     needs to hold the service-role key).
--   • The push secret lives in `app_secrets` — RLS enabled, no policies,
--     and an explicit REVOKE of the default privileges that Supabase
--     grants anon/authenticated on every new table. Only service_role
--     and postgres (SECURITY DEFINER trigger) can read it.
--   • Delivery is best-effort: the trigger never blocks or fails the
--     notification insert (EXCEPTION swallow) and no-ops cleanly until
--     `push_notify_url` / `push_notify_key` are provisioned in
--     `app_secrets` (one-time ops step, not committed to the repo).
--
-- NOTE on pg_net hardening: pg_net's `net.http_post` ships with EXECUTE
-- granted to PUBLIC (its functions and the `net` schema are owned by
-- supabase_admin, the managed extension owner). REVOKE'ing that is NOT
-- possible from this migration — the migration runs as `postgres`, which
-- is not the grantor/owner — so it is intentionally not attempted here.
-- The push-notify endpoint is still protected by its function-level
-- secret check; removing PUBLIC execute on net.http_post is an optional
-- hardening step that must run with superuser privileges (documented at
-- the bottom of this file).
-- ═════════════════════════════════════════════════════════════════════

-- ── 1. pg_net — async HTTP from Postgres (idempotent install) ──────────
CREATE EXTENSION IF NOT EXISTS pg_net;

-- ── 2. app_secrets — deployment secrets, deny-all RLS ───────────────────
-- Supabase's default privileges grant anon/authenticated full access to
-- every new table, so RLS alone is not enough — the grants must be
-- revoked explicitly. After this, PostgREST returns 42501 for any client
-- touching the table; only service_role and postgres can read it.
CREATE TABLE IF NOT EXISTS public.app_secrets (
  name  text PRIMARY KEY,
  value text NOT NULL
);

ALTER TABLE public.app_secrets ENABLE ROW LEVEL SECURITY;

-- Explicitly strip the default-privilege grants from clients (this works
-- because the default grants come from postgres, the migration role).
REVOKE ALL ON TABLE public.app_secrets FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.app_secrets TO service_role;

COMMENT ON TABLE public.app_secrets IS
  'Deployment secrets readable only by service_role and postgres (used by '
  'the push-delivery trigger). Never grant access to anon or authenticated.';

-- ── 3. get_app_secret — postgres-only reader ────────────────────────────
-- SECURITY DEFINER so the trigger can read the secret; not exposed to
-- clients (no grant to anon/authenticated).
CREATE OR REPLACE FUNCTION public.get_app_secret(p_name text)
RETURNS text
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT value FROM public.app_secrets WHERE name = p_name;
$$;

REVOKE ALL ON FUNCTION public.get_app_secret(text) FROM PUBLIC, anon, authenticated;

-- ── 4. The trigger — notifications row → push-notify ────────────────────
CREATE OR REPLACE FUNCTION public.fn_notify_push()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_url text;
  v_key text;
  v_body jsonb;
BEGIN
  v_url := public.get_app_secret('push_notify_url');
  v_key := public.get_app_secret('push_notify_key');

  -- Not provisioned yet: the in-app feed still works; pushes are just
  -- not sent. Provision by inserting both rows into app_secrets.
  IF v_url IS NULL OR v_key IS NULL THEN
    RETURN NEW;
  END IF;

  v_body := jsonb_build_object(
    'user_id', NEW.user_id,
    'type',    COALESCE(NEW.type, 'system'),
    'channel', COALESCE(NEW.channel, 'general'),
    'title',   COALESCE(NEW.title, ''),
    'body',    COALESCE(NEW.body, ''),
    'data',    COALESCE(NEW.metadata, '{}'::jsonb)
  );

  BEGIN
    PERFORM net.http_post(
      url     := v_url,
      body    := v_body,
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || v_key
      ),
      timeout_milliseconds := 5000
    );
  EXCEPTION WHEN OTHERS THEN
    NULL; -- best-effort: never break the notification insert
  END;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_push ON public.notifications;
CREATE TRIGGER trg_notify_push
AFTER INSERT ON public.notifications
FOR EACH ROW EXECUTE FUNCTION public.fn_notify_push();

-- ── 5. Optional hardening (superuser, not run here) ─────────────────────
-- pg_net's `net.http_post` is executable by every role by default. The
-- push-notify endpoint already rejects unauthenticated callers, but if
-- you want to stop clients from firing arbitrary HTTP from the database,
-- run the following with superuser privileges (e.g. via Supabase
-- support / a privileged migration runner):
--
--   REVOKE ALL ON FUNCTION net.http_post(text, jsonb, jsonb, jsonb, integer)
--     FROM PUBLIC, anon, authenticated;
--   REVOKE USAGE ON SCHEMA net FROM anon, authenticated;
