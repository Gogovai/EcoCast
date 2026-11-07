# EcoCast Complete Application Audit Report

**Audit date:** 2026-11-07
**Repository:** https://github.com/Gogovai/EcoCast
**Baseline commit:** `7999c3e633412b2692ec1b9c75d72089a00dec7d` (`origin/master`)
**Audit worktree:** `D:\Projects\EcoCast-audit-wt`
**Audit branch:** `audit/ecocast-complete-20261106`
**Supabase project:** `rxhtbajuimtfnjbqhfji` (West EU / Paris)

## 1. Executive Summary

EcoCast is a substantial Flutter application with a broad Supabase backend, LiveKit live audio, Stripe/Paystack monetization, FCM/APNs push and native sharing/deep-link integrations. The Flutter code now passes static analysis and the full local test suite, and the security-critical database paths were reviewed.

The audit found one **critical production payment bug**: the Paystack webhook handler crashed on every success/refund event because of a block-scoped `data` shadowing error. That bug is fixed locally but **not deployed**. The audit also confirmed **high-severity schema/migration drift** (including a missing `super_chats` table), a latent super-chat direct-insert policy, medium-severity public exposure of profile PII columns and live-room/member metadata, and several lower-severity RPC hardening gaps. The release web bundle built and a local Chrome smoke reached onboarding in demo mode; Supabase-dependent behavior was not verified because no staging configuration was supplied.

**Overall production verdict: NOT READY.** The blocker list is actionable and mostly configuration/schema/security work; it is not evidence of a fundamentally unsound application architecture.

## 2. Repository and Environment

| Item | Value |
|---|---|
| Baseline | `7999c3e633412b2692ec1b9c75d72089a00dec7d` |
| Origin/master at audit | Same commit; no newer upstream commit observed |
| Branch | `audit/ecocast-complete-20261106` |
| Flutter | 3.47.6 stable |
| Dart | 3.13.5 |
| Android SDK | 37.0.0 |
| Java | Temurin 21.0.12.1 (JDK missing `jlink`) |
| Supabase CLI | 2.117.0 |
| Deno | 2.9.6 |
| Host | Windows 11 Pro 23H2 |
| Docker | Not available |
| iOS/macOS | Not available |

Local work was preserved in backup branches before synchronization. The audit worktree is isolated from the primary working copy. No production writes, migrations, Edge Function deployments or payment transactions were performed.

## 3. Review Scope

Reviewed in detail:

- All 9 Supabase Edge Function entrypoints and their auth/payment logic.
- All database functions relevant to authentication, live rooms, gifts, wallets, withdrawals, subscriptions and payments.
- Production RLS policies for sensitive tables, live-room tables, profiles, bible cache and storage objects.
- Migration history versus the repository; deployed table inventory.
- Flutter repositories and widgets on security-critical paths: authentication, profile PII access, super chat, live comments, sharing, notifications, uploads and environment configuration.
- The full local test suite and coverage output.
- Build configuration and CI workflows for web/Android/Windows.

The full repository contains 367 Dart files, 113 repo migration files and 9 Edge Functions. The audit did not read every UI file line-by-line; the review prioritised executable backend paths, security boundaries, data access, payments, live audio and build/test gates. Findings are labelled with the evidence class used.

## 4. Architecture Findings

- **Client:** Flutter feature modules (`lib/features/*`), shared widgets/theme, repository layer over `supabase_flutter`.
- **Backend:** PostgreSQL with RLS, SECURITY DEFINER RPCs, Storage buckets and Edge Functions.
- **Live audio:** LiveKit token issuance, role sync, background audio, recording/finalization and participant presence.
- **Payments:** Stripe Checkout and Paystack mobile money; server-side pricing; webhook signature checks; ledger tables and idempotent service-role RPCs.
- **Notifications:** Edge Function routing to FCM and APNs with server-side preference filtering.
- **Sharing:** signed/secure share URL helpers plus native share destinations and deep-link handling.
- **Configuration:** environment-driven Supabase URL/anon key; no service-role key in the client.

No client-side hardcoded service-role key, Stripe secret or Paystack secret was found. `.env.local` contains only `VERCEL_OIDC_TOKEN`; the Supabase anon key is intentionally public.

## 5. Defect Register

| ID | Severity | Area | Defect | Status |
|---|---|---|---|---|
| A-01 | Critical | Payments | Paystack `charge.success`/`refund.processed` webhook threw a TDZ `ReferenceError` due to shadowed `data`, preventing coin credits/refund recording | Fixed locally; deploy + sandbox verify required |
| A-02 | High | Database | 9 tables from applied migration `20260907000000_podbean_feature_parity` are missing in production, including `super_chats` | Unresolved |
| A-03 | High | Database | Production has 120 applied migrations vs 113 repo files; 12 applied names absent from repo, 5 repo migrations unapplied, 3 version mismatches | Unresolved |
| A-04 | High | Live | `send_super_chat` references missing `super_chats`; UI is dead code; migration would allow direct authenticated INSERT | Unresolved |
| A-05 | Medium | Privacy | Anon can SELECT `contact_email` and `date_of_birth` from `profiles` (21 rows; values currently null) | Unresolved |
| A-06 | Medium | Privacy | Anon can read 97 live rooms, 287 membership rows (74 active) and 56 speaker requests, including host/user IDs and recording/background metadata | Unresolved |
| A-07 | Medium | Database | `bible_scripture_cache` INSERT policy has `with_check = true` for `{public}` | Unresolved |
| A-08 | Medium | Live | `send_live_message` accepts arbitrary `p_message_type`; members can spoof `'system'` messages | Unresolved |
| A-09 | Medium | Edge Functions | `mobile-money-checkout`, `push-notify`, `rss-feed` failed `deno check` with 30 type errors | Fixed locally; `deno check` passes |
| A-10 | Low | Payments | `approve_withdrawal`/`reject_withdrawal` read pending status without `FOR UPDATE`; concurrent admins could double-process | Unresolved |
| A-11 | Low | Live | `send_live_reaction` has no rate limit and accepts arbitrary reaction types | Unresolved |
| A-12 | Low | Build | Default `flutter build web --release` fails icon tree-shaking; CI already uses `--no-tree-shake-icons` | Documented |
| A-13 | Low | Tooling | `dart format` gate fails on 267 files | Unresolved |
| A-14 | Environment | Build | Android build blocked by missing `jlink.exe` in configured JDK | Unresolved |
| A-15 | Environment | Build | Windows build blocked by disabled Developer Mode/symlink support | Unresolved |
| A-16 | Medium | Sharing/deep links | Android declares verified HTTPS App Links, but the repository has no `assetlinks.json`; iOS entitlements have no associated domains | Unresolved; deployed-domain verification not performed |

## 6. Verification Evidence

| Check | Result |
|---|---|
| `flutter analyze` | PASS, 0 issues |
| `flutter test` | PASS, 169/169 |
| `flutter test --coverage` | PASS, 169/169; 20.08% line coverage |
| `deno check` (9 functions) | PASS after fixes |
| `dart format --set-exit-if-changed` | FAIL, 267 files |
| `flutter build web --release` | FAIL (icon tree-shaking) |
| `flutter build web --release --no-tree-shake-icons` | PASS, 416.6 s on final audit-worktree run |
| Local Chrome release smoke | PARTIAL; onboarding reached in demo mode; Supabase provider reports unconfigured state |
| `flutter build apk --debug` | FAIL (missing `jlink.exe`) |
| `flutter build windows --release` | FAIL (Developer Mode) |
| Production RLS probes | Sensitive tables protected; PII/live-room exposure confirmed |
| Storage policy review | Owner-scoped writes; premium subscriber canonical-path check PASS |
| Native link association configuration | NOT READY (static); Android association file and iOS associated-domains entitlement are absent |

## 7. Security Summary

**Good:**

- RLS enabled on all 99 public tables.
- Verification documents, payout methods, admin permissions, roles, audit logs, push tokens and secrets deny anon access.
- Premium audio is in a private bucket; subscriber access requires an active premium subscription and a matching published premium episode path.
- Payment and subscription state changes are service-role-only; client refund/purchase RPCs are revoked.
- Stripe webhook signatures are verified; Paystack HMAC SHA-512 verification exists.
- LiveKit token issuance enforces room state, bans, membership, mute and publish permissions.
- No secrets committed in the client.

**Residual risk:**

- Public profile column exposure (PII if populated).
- Broad public SELECT on live rooms/members/speaker requests.
- Public bible-cache INSERT policy.
- Super-chat RPC/table mismatch and unsafe direct-insert policy if restored.
- Message-type spoofing.
- Withdrawal concurrency.
- 136 security advisor warnings, including many executable SECURITY DEFINER functions; review grants and `search_path` hardening.
- Leaked-password protection is not enabled in Supabase Auth.
- Native link verification is incomplete: Android App Links need a deployed `/.well-known/assetlinks.json` with the release signing-certificate fingerprint; iOS Universal Links need an associated-domains entitlement and matching site association file. These were checked in source only; deployed-domain verification and device tests were not performed.

## 8. Fixes Applied in This Audit

1. Critical Paystack webhook TDZ fix (`mobile-money-checkout/index.ts`).
2. `push-notify` type fixes for WebCrypto key inputs and dynamic settings select.
3. `rss-feed` typed query result cast.
4. Six Flutter compile/runtime fixes (missing import, nullable URL return, user-path interpolation, mounted check, composer simplification, bottom-nav overflow).
5. Five test fixes to make the existing suite green without weakening assertions.

See `BUG_FIX_CHANGELOG.md` for details.

## 9. Unresolved Risks and Recommendations

**P0 before production:**

1. Deploy and sandbox-verify the Paystack webhook fix; replay success, duplicate, failed and refund events.
2. Reconcile production migrations and restore the 9 missing tables with reviewed RLS; decide the super-chat fate.
3. Revoke anon column access to profile PII or expose a public view.
4. Restrict public live-room/member/speaker-request SELECT or expose a curated view.
5. Install a full JDK with `jlink` (or fix `JAVA_HOME`) and complete Android debug/release builds.
6. Complete device E2E testing for auth, live audio, payments, push and deep links.

**P1:**

1. Add a `MessageType` allowlist/CHECK and prevent client `'system'` spoofing.
2. Add `FOR UPDATE` to withdrawal approval/rejection.
3. Lock down `bible_scripture_cache` INSERT.
4. Review SECURITY DEFINER grants and `search_path` on all exposed functions.
5. Add rate limiting to live reactions.
6. Enable leaked-password protection.
7. Resolve the `dart format` gate and decide generated Windows plugin files policy.

## 10. Audit Limitations

- No Docker/local Supabase: pgTAP and destructive/adversarial database tests were not run.
- No macOS/Xcode: iOS builds and Universal Links were not tested.
- No Android emulator/device: APK install, permissions, media, push and native share were not tested.
- No Android APK due to the local JDK issue.
- No Windows desktop runtime due to Developer Mode.
- No staging credentials for auth, LiveKit, Stripe, Paystack or FCM/APNs.
- Payment and live E2E flows remain **BLOCKED**, not passed.
