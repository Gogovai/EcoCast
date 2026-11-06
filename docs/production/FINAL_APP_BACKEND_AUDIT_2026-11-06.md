# EcoCast app + Supabase audit — 2026-11-06

## Scope and evidence
- Repository: Gogovai/EcoCast master, inspected via GitHub API (913 tracked files, 333 Flutter lib Dart files, 114 SQL migration files, 34 Flutter test files).
- Live Supabase project: rxhtbajuimtfnjbqhfji. Queried database catalog and ran security/performance advisors. Checked deployed Edge Function inventory.
- This is a **static / database-metadata audit**, not an exhaustive code-by-code review, penetration test, payment settlement test, or end-to-end mobile verification. No Flutter, Dart, Android or iOS SDK runtime tests were available.
- Changes in this PR: native share dismissal and unavailable statuses are no longer reported as successful shares.

## Verified Supabase inventory
- 99 public tables; **0 without RLS enabled**.
- 211 public RLS policies.
- 149 SECURITY DEFINER functions in public schema. This is an attack-surface review priority, not proof of an exploit.
- Security advisor flagged 19 anonymous-callable and 115 authenticated-callable SECURITY DEFINER function occurrences. Some are intentionally public reads; each must be reviewed before changing EXECUTE grants.
- Security advisor flagged pg_net installed in public schema.
- Performance advisor flagged 151 auth RLS initialization-plan warnings. Optimize policy predicates carefully after measuring plans.
- Deployed Edge Functions include mobile-money-checkout (verify_jwt=false), push-notify (false), stripe-checkout (false), rss-feed (false), livekit-token (true), livekit-background-audio (true), livekit-room-recording (true), livekit-sync-participant-role (true), finalize-live-recording (true). Payment endpoints deliberately allow unsigned webhook requests but must validate provider signatures; never change verify_jwt without preserving webhook flows.
- Sensitive RPC sample reviewed: admin_set_role and admin_review_withdrawal contain has_admin_permission checks; get_wallet_snapshot scopes by auth.uid; request_withdrawal uses an atomic wallet UPDATE. These samples do **not** establish safety of all RPCs.

## Findings / priorities

### P0 — Required before claiming production secure
1. Audit all 149 SECURITY DEFINER bodies and EXECUTE grants, particularly 19 anon-callable ones. Confirm public-only data, ownership predicates, immutable authorization inputs and fixed search_path. Supabase advisor: https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable
2. Independently verify Stripe and Paystack webhook signatures, replay/idempotency, amount/currency ownership and refund paths against deployed function code. verify_jwt=false alone is not a vulnerability for signed webhooks, but unsigned creation/status requests must verify caller identity.
3. Validate Supabase RLS with anon, unrelated authenticated user, creator and admin test identities, especially wallets, payments, private messages, moderation, room bans and recordings. Enabled RLS is not evidence that every policy is correct.
4. Verify LiveKit authorization and Egress recording with real tokens/devices. Test room join, host privileges, audience promotion, bans, background audio, recording completion and permissions.

### P1 — Reliability and functional completion
5. Share/deep-link deployment: Android assetlinks.json, iOS AASA and signed entitlements, route parity for episode/post/audiobook, and safe browser fallback. See SECURE_DEEP_LINKS.md.
6. Flutter static analysis, unit/widget tests, Android and iOS builds, sign-in/out, payments in sandbox, push notifications, audio backgrounding and accessibility. CI previously could not execute jobs reliably; a green build is not established.
7. Review all four verify_jwt=false Edge Functions against their deployed versions and ensure webhook secrets, push secret and rate limiting are enforced.
8. Add regression tests for share dismissal and unavailable outcomes using a mockable share adapter. This change was reviewed statically only.

### P2 — Performance and maintenance
9. Review 151 auth RLS initialization-plan warnings, rewriting safe policy expressions from auth.uid() to (select auth.uid()) where semantically equivalent. Supabase advisor: https://supabase.com/docs/guides/database/database-linter?lint=0003_auth_rls_initplan
10. Review pg_net schema relocation after assessing dependent objects and migrations. Supabase advisor: https://supabase.com/docs/guides/database/database-linter?lint=0014_extension_in_public
11. Reconcile migration history and drift, document function version deployments and add release gates for RLS, RPC privileges, and app-link verification.

## Changes and verification
- **Fixed:** native share chooser dismiss/unavailable result is no longer counted as a successful share in core share service.
- **Not changed:** production RLS, financial RPC permissions, payments, function deployments and extensions. Broad automatic edits here would be high-risk without isolated tests and rollback plans.
- **Verification status:** GitHub changes committed; Flutter runtime tests, physical-device tests, payment sandbox tests, and security penetration testing not run. No claim of complete app certification.
