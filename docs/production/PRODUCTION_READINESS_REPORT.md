# EcoCast Production Readiness Report

**Audit date:** 2026-11-07
**Baseline:** `7999c3e633412b2692ec1b9c75d72089a00dec7d`
**Audit branch:** `audit/ecocast-complete-20261106`
**Verdict:** **NOT PRODUCTION-READY**

This report supersedes the earlier production-readiness report at this path. It reflects the current audit evidence and does not claim any unexecuted test as passed.

## 1. Readiness Matrix

| Area | Status | Evidence |
|---|---|---|
| Dart static analysis | **PASS** | `flutter analyze`: 0 issues |
| Flutter automated tests | **PASS** | 169/169 passed |
| Test coverage | **PARTIAL** | 20.08% line coverage; mostly unit/widget |
| Formatting gate | **FAIL** | 267 files would change |
| Edge Function type check | **PASS** | `deno check` exit 0 after fixes |
| Edge Function lint | **FAIL (style)** | 25 problems; no repo lint config |
| Web release build | **PASS with CI flag** | `--no-tree-shake-icons`, 416.6 s on final audit-worktree run |
| Web runtime smoke | **PARTIAL** | Chrome reached onboarding in demo mode; Supabase-dependent behavior unverified |
| Default web command | **FAIL** | Dynamic `IconData` tree-shaking |
| Android debug/release build | **BLOCKED** | Missing `jlink.exe` in configured JDK |
| Windows release build | **BLOCKED** | Developer Mode/symlink support disabled |
| iOS/macOS build | **NOT RUN** | Windows host |
| Device/E2E testing | **BLOCKED** | No emulator/device, no staging credentials |
| Native App Links / Universal Links | **NOT READY** | Android association file and iOS associated-domains entitlement are absent from the repository |
| RLS coverage | **PASS** | 99 tables, 0 without RLS |
| Sensitive table isolation | **PASS** | Verification/payout/admin/roles/audit/push/secrets protected |
| Profile privacy | **FAIL (medium)** | Anon can read PII columns; currently null |
| Live-room privacy | **FAIL (medium)** | Anon reads rooms, member IDs and speaker requests |
| Storage policies | **PASS** | Owner-scoped writes; private premium bucket checks |
| Payment idempotency | **PASS (review)** | FOR UPDATE + unique session IDs |
| Payment webhook runtime | **FAIL until fix deployed** | Critical TDZ crash fixed locally, not deployed |
| Schema/migration reproducibility | **FAIL (high)** | 9 missing tables; history diverged |
| Super chat | **FAIL (high)** | RPC references missing table; unsafe latent insert policy |
| Live message integrity | **FAIL (medium)** | `message_type` spoofing possible |

## 2. Release Blockers (P0)

1. **Deploy and verify the Paystack webhook fix.**
   The fix removes a `ReferenceError` that prevented mobile-money success/refund events from being processed. Until deployed, a paid mobile-money purchase may not credit coins.
   Required evidence: staging webhook replay for success, duplicate success, failed charge and refund.

2. **Reconcile Supabase migration history and restore missing schema.**
   Production is missing 9 tables from an applied migration, including `super_chats`. The repo contains 5 unapplied migrations and 12 applied migrations absent from the repo, with 3 version mismatches. Fresh environments cannot reproduce production.

3. **Remove anon access to profile PII columns.**
   `contact_email` and `date_of_birth` are selectable by anon; current values are null, so this is a latent disclosure. Use column privileges, a public view or a private PII table.

4. **Reduce public live-room metadata exposure.**
   Anon can enumerate hosts, member user IDs and speaker requests. Use a curated public room view and restrict base tables.

5. **Fix the Android build environment.**
   The configured JDK lacks `jlink.exe`; `flutter build apk` fails at Gradle `JdkImageTransform`. Install a full JDK 21 and point Flutter at it.

6. **Complete device E2E testing.**
   Authentication, LiveKit, payment callbacks, push, native sharing and deep links were not executed on a device. These remain BLOCKED, not passed.

7. **Configure native deep-link association before release.**
   Android declares `autoVerify` for seven `ecocast.vercel.app` path prefixes, but the repository contains no `assetlinks.json`; verification requires the release signing-certificate SHA-256. The iOS debug/release entitlements contain push settings only and no associated domains. Add the Android/iOS site association configuration using the actual release identifiers, then verify both domains and cold/warm links on devices. The live domain was not checked.

## 3. P1 Hardening Before Scale

1. Add a `MessageType` CHECK/allowlist and reject client `'system'` messages.
2. Add `FOR UPDATE` to `approve_withdrawal`/`reject_withdrawal`.
3. Remove the `with_check = true` INSERT policy on `bible_scripture_cache`.
4. Review all authenticated/anon-executable `SECURITY DEFINER` functions; set safe `search_path` and least-privilege grants.
5. Add rate limiting to `send_live_reaction`.
6. Enable Supabase leaked-password protection.
7. Resolve the formatting gate or explicitly exempt it in CI.
8. Run a staging-configured Chrome smoke test; the local demo-mode smoke reached onboarding but logged that Supabase was not configured.
9. Configure and verify Android App Links and iOS Universal Links with release signing/team identifiers and device tests.

## 4. P2 Quality and Operations

1. Refactor the icon token abstraction to const `IconData` so default web release tree-shaking works (or keep the documented CI flag).
2. Replace the dead super-chat UI or wire it to a corrected RPC/table.
3. Add integration tests for payment webhook event handling and RPC authorization.
4. Add tests for profile PII column access and live-room public views.
5. Address advisor performance warnings (`auth_rls_initplan`, duplicate permissive policies) after functional blockers.
6. Add a staging E2E pipeline with seeded users, LiveKit rooms and payment sandbox event replay.

## 5. Go/No-Go Checklist

- [ ] Critical Paystack fix deployed and verified in staging
- [ ] Migration history reconciled; missing tables restored with RLS
- [ ] PII column access restricted
- [ ] Live-room public exposure restricted
- [ ] Super-chat table/RPC/UI decision implemented
- [ ] Android debug and release APKs built on a complete JDK
- [ ] Web release built with the approved CI command
- [ ] Windows build validated or explicitly out of scope
- [ ] Android `assetlinks.json` and iOS associated-domains entitlement deployed and verified
- [ ] Device E2E: auth, playback, live audio, payments, push, sharing/deep links
- [ ] Security advisor critical/high findings triaged
- [ ] Formatting/lint gates agreed with the team

## 6. Sign-off Statement

The application code is analyzable, testable and largely well-structured, and the critical backend security boundaries are in better shape than the raw advisor counts suggest. However, the combination of an undeployed critical payment fix, divergent production schema, latent PII/live-room exposure and unexecuted device E2E means EcoCast should not be declared production-ready today.

Recommended decision: **HOLD production release** until the P0 list is closed, then re-run this audit's automated gates and the blocked E2E matrix in staging.
