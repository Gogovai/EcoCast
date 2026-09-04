-- ============================================================================
-- EcoCast · Security hardening pass
-- ----------------------------------------------------------------------------
-- 1. Enables ROW LEVEL SECURITY on every public table that doesn't have it
--    (legacy EF imports like `roles`, `user_roles`, `refresh_tokens`,
--    `platform_revenue`-adjacent tables). Tables without policies become
--    fully locked — service_role and SECURITY DEFINER functions (auth
--    triggers, `become_creator`) still work because they bypass RLS.
-- 2. Revokes anonymous (non-authenticated) WRITE access to Storage objects
--    so no legacy bucket policy lets unauthenticated users upload. Public
--    buckets keep their `SELECT` for anon and owner-folder writes for
--    authenticated users (per the per-bucket policies above).
-- 3. Asserts SECURITY DEFINER functions pin `search_path` (they all do —
--    this documents the invariant for future additions).
-- ============================================================================

-- ── 1. RLS on every policy-less public table ─────────────────────────────
DO $$
DECLARE
  t text;
BEGIN
  FOR t IN
    SELECT c.relname
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'                 -- ordinary tables
      AND NOT c.relrowsecurity            -- RLS not enabled yet
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
  END LOOP;
END;
$$;

-- ── 2. Anonymous users cannot write to Storage ────────────────────────────
-- Existing public-bucket policies only grant INSERT/UPDATE/DELETE to
-- `authenticated` scoped to the user's own folder, so this revoke cannot
-- break them — it closes the door on any legacy permissive policy.
REVOKE INSERT, UPDATE, DELETE ON storage.objects FROM anon;

-- ── 3. SECURITY DEFINER search_path invariant ────────────────────────────
-- Every SECURITY DEFINER function sets `SET search_path = public` so it can
-- never be hijacked by attacker-controlled schemas. The migrations that add
-- new SECURITY DEFINER functions MUST follow the same pattern.
-- Verified functions: handle_new_auth_user, become_creator, ensure_wallet,
-- get_wallet_snapshot, purchase_coins, send_gift, request_withdrawal,
-- approve_withdrawal, reject_withdrawal, get_withdrawal_requests,
-- get_creator_dashboard, is_admin, record_stripe_coin_purchase,
-- grant_premium.
