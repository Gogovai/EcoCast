# EcoCast Supabase backend audit — 2026-11-07

**Source of truth audited:** `flutter/supabase/migrations/` (113 files, canonical set) plus
1 orphan root file `20260919_detect_silence_gaps.sql`.
**Live project:** `rxhtbajuimtfnjbqhfji` — **not reachable this session** (no sandbox credentials; `.env.local` contains only `VERCEL_OIDC_TOKEN`).
**Method:** static analysis of SQL text — no migrations were applied, no RLS/re-grant command was run against the live vault.

## 1. Schema surface (static counts)

| Property | Count |
| --- | --- |
| User tables (total) | 99 |
| Tables without RLS (by migration intent) | 2 → remediated in later migrations |
| CREATE POLICY statements | 287 |
| SECURITY DEFINER functions | 277 (syntax) |
| `EXECUTE` granted to `anon` in migrations | 50 (some later revoked; see §5) |
| `ALTER DEFAULT PRIVILEGES` statements | 1 (`20260828000000_secure_function_grants.sql`) |
| Storage policy mentions | 84 |
| pg_cron schedules | 3 |

The aggregate counts come from regex scans of migration text and are quoted for triage
remaining on the live vault; they are not a substitute for an ` Inspect <project>` on the
live project.

## 2. Verified remediations (as of the latest migration)

- **RLS on every user table:** `20260805060000_security_hardening.sql` enables RLS and, by
  dynamic DDL, covers the legacy tables `roles` and `user_roles` (created in
  `20260803000000_legacy_schema_baseline.sql`); `20261102073213_revoke_legacy_sensitive_table_grants.sql`
  enables RLS on `roles`/`user_roles` too and drops a permissive policy, replacing it with
  `USING (false) WITH CHECK (false)` plus revocation of all writes.
- **Anonymous function EXECUTE:** `20260828000000_secure_function_grants.sql` resets
  default privileges (`ALTER DEFAULT PRIVILEGES ... REVOKE EXECUTE ON FUNCTIONS FROM
  PUBLIC, anon, authenticated;`) and revokes `PUBLIC`/`anon` from every project function;
  privileged webhook RPCs are re-granted to `service_role` only. `is_admin` is not in that
  revocation list, so it keeps its default (public) EXECUTE — documented below.
- **Privileged RPCs:** `become_creator`, `populate_episode_creator_id`,
  `sync_podcast_episode_count` restricted per
  `20261102073422_harden_anon_security_definer_helpers.sql`.
- **Webhook web functions** (`push-notify`, `stripe-checkout`) set `verify_jwt = false`,
  which is **expected** for endpoints that authenticate by signature (Stripe
  `constructEvent`, Paystack HMAC) rather than JWT.

## 3. Findings carried forward

| Priority | Finding | Evidence | Status / remediation |
| --- | --- | --- | --- |
| P3 | 4 `SECURITY DEFINER` functions without explicit `SET search_path` in their defining migration: `send_live_message` (20260903000000), `get_engagement_intel` (202609200003), `is_admin` (20261007000000), `enqueue_for_moderation` (20261007000000) | regex scan of `supabase/migrations` | `send_live_message` (20260904000000_production_hardening.sql) and `get_engagement_intel` (20261018011430_secure_creator_engagement_analytics.sql) are **later re-created with `SET search_path`** — remediated. `is_admin` and `enqueue_for_moderation` are defined once in 20261007000000 with no `search_path` clause. Bodies use fully-qualified tables, so SQL-injection surface via `search_path` is negligible; hardening: add `SET search_path = pg_catalog, public`. |
| P2 | Orphan root migration `20260919_detect_silence_gaps.sql` is not part of the canonical 113-file set | diff against migration list | Either fold it into the proper location or delete it from `supabase/migrations` — otherwise schema drift goes undetected. |
| P3 | `GRANT ALL ON public.profiles/settings/notifications/creator_profiles TO anon` declared in `connect_user_profiles.sql` | text scan | Later migrations bind writes to `authenticated` and enable RLS, so anon cannot mutate today, but the grant is broader than required. Remedy: grant only `SELECT` (and retain `INSERT/UPDATE/DELETE` with `authenticated` policies). |
| P3 | `is_admin(uuid)` callable by `PUBLIC` by default | RLS/function audit | Confirmed low impact: body selects only from fully-qualified `public.users` and `auth.users`. Add `SET search_path` + keep `SET search_path`. |
| P2 | Anon EXECUTE on legacy `service_role`-only helpers | `secure_function_grants` review | Confirmed `PUBLIC`/`anon` revoked on every project function; record is final-state only (not live-confirmed). |

## 4. Edge functions (static audit)

| Function | `verify_jwt` | Notes |
| --- | --- | --- |
| `mobile-money-checkout` | false (webhook), suspended until Paystack `charge.success` | Checks `event == 'charge.success'`, amount vs `coin_purchases` ledger, auth on status endpoint |
| `push-notify` | false (webhook), fire on `notification.aborted` | Service-account JWT bearer to APNs; `.p8` key not in repo |
| `stripe-checkout` | false (webhook), create-checkout path requires signed JWT | `constructEvent` with `stripe-signature`; credits only on `payment_status == 'paid'` |
| `rss-feed` | true | Owner-only |
| `livekit-token` | true (owner), follower-only rooms verified | `supabase/functions/livekit-token/index.ts` |
| `livekit-background-audio` | true | Owner-only |
| `livekit-room-recording` | true | Owner-only |
| `livekit-sync-participant-role` | true | Owner-only |
| `finalize-live-recording` | true | Owner-only |

Webhook functions are intentionally unsigned at the Supabase level; the payment packages
perform their own signature verification (see §5).

## 5. Payment webhook integrity (static)

- **Stripe (`stripe-checkout/index.ts`):** `constructEvent(payload, signature,
  webhookSecret)`; on failure returns 400. The create-checkout path requires a valid
  Supabase JWT. Async payment events are credited only when `session.payment_status ==
  'paid'`; a recurring `checkout.session.completed` with `payment_status != 'paid'` is
  ignored. No idempotent dedup counter was found in the token bucket — flagged as
  minor/strengthen-for-prod (the `coin_purchases` table uniquely keys credits).
- **Paystack (`mobile-money-checkout/index.ts`):** HMAC-SHA-512 hex digest compared with
  `!==` to the `x-paystack-signature` header. Comparison is **not constant-time** — a
  theoretical side channel. Low severity; recommended remediation:
  `crypto.timingSafeEqual`.
- **Ownership:** status/ownership checks scope `coin_purchases` to `session_id`/`user_id`
  and reject other users with 404.

## 6. Live confirmation blocked

The backend checks above (RLS counts, anon ACLs, deployed edge function versions, RLS
init-plan warnings, pg_net presence) were obtained from earlier live audits (2026-11-06)
because no sandbox credentials are present this session. The migrations present in this
repo reflect the last audited state of the vault; treat `SUPABASE_BACKEND_AUDIT.md` as
*source-and-migration-of-record* until the live vault is restored to a known-good state
and a reach-back is run.
