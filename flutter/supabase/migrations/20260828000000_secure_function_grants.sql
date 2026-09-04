-- ═════════════════════════════════════════════════════════════════════
-- Secure function grants — closes the default-privilege leak
--
-- Why this exists (found live 2026-08-16 while writing security tests):
-- Supabase's default privileges auto-grant EXECUTE on every new function
-- to anon / authenticated / service_role, and PostgreSQL's
-- CREATE OR REPLACE FUNCTION re-applies those defaults — so the REVOKEs
-- in earlier migrations (e.g. `record_stripe_coin_purchase`,
-- `grant_premium` in 20260805050000) were silently undone whenever a
-- function was redefined (e.g. sprint9's CREATE OR REPLACE). The live
-- ACLs showed anon=X / authenticated=X on EVERY public function,
-- including the webhook-only credit RPCs — anyone could mint free coins
-- (record_stripe_coin_purchase / complete_paystack_charge) or
-- self-grant premium (grant_premium).
--
-- This migration:
--   1. Fixes the default privileges so future functions (and future
--      CREATE OR REPLACE) start with NO auto-grants — explicit GRANTs
--      are required, matching the project's convention.
--   2. Revokes PUBLIC + anon EXECUTE from every project-owned function
--      in the public schema (extension functions such as pgTAP are
--      untouched). App RPCs keep the authenticated EXECUTE the
--      migrations granted; the owner always retains access.
--   3. Revokes authenticated EXECUTE from the webhook-only / privileged
--      RPCs and re-grants them to service_role — restoring the
--      documented intent of the original migrations.
-- ═════════════════════════════════════════════════════════════════════

-- ── 1. Default privileges: no auto-grants to client roles ───────────────
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated;
-- (FUNCTIONS covers both functions and procedures; there are no
--  procedures in this project, so no separate PROCEDURES clause.)

-- ── 2. Revoke PUBLIC + anon EXECUTE from every project function ────────
DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.proname,
           pg_get_function_identity_arguments(p.oid) AS args
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prokind IN ('f', 'p')
      AND NOT EXISTS (
        SELECT 1 FROM pg_depend d
        WHERE d.objid = p.oid AND d.deptype = 'e'
      )
  LOOP
    EXECUTE format(
      'REVOKE ALL ON FUNCTION %s(%s) FROM PUBLIC, anon',
      'public.' || quote_ident(r.proname), r.args
    );
  END LOOP;
END $$;

-- ── 3. Webhook-only / privileged RPCs: service_role ONLY ───────────────
-- (the app never calls these — verified against the Flutter client)
DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'record_stripe_coin_purchase(uuid,integer,text)',
    'grant_premium(uuid,text,text,timestamptz)',
    'record_paystack_charge(uuid,integer,text,integer)',
    'complete_paystack_charge(text,integer)',
    'refund_paystack_charge(text)',
    'refund_stripe_coin_purchase(text)',
    'record_coin_purchase_payment_intent(text,text)',
    'purchase_coins(integer)',
    'bootstrap_admin(text)',
    'log_admin_action(text,text,text,jsonb)'
  ] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION public.%s FROM PUBLIC, anon, authenticated', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION public.%s TO service_role', f);
  END LOOP;
END $$;
