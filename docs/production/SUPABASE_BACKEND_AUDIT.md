# EcoCast Supabase Backend Audit

**Audit date:** 2026-11-07
**Project:** `rxhtbajuimtfnjbqhfji` (West EU / Paris)
**Baseline:** `7999c3e633412b2692ec1b9c75d72089a00dec7d`
**Mode:** Read-only production inspection through the Supabase Management API; no writes, migrations, grants or deployments were performed.

## 1. Executive Summary

The backend has broad RLS coverage and the most sensitive tables deny anon access. However, production is not in a clean migration state, several public-read surfaces expose more data than necessary, and one payment webhook crashed before this audit's fix.

| Area | Verdict |
|---|---|
| RLS enabled | PASS: 99 public tables, 0 without RLS |
| Sensitive tables | PASS: verification, payouts, admin, roles, audit, push tokens, secrets protected |
| Public profile PII | MEDIUM: columns readable by anon; current values null |
| Live-room public read | MEDIUM: rooms, members and speaker requests broadly readable |
| Bible cache writes | MEDIUM latent: public INSERT policy |
| Super chat | HIGH: RPC references a missing table; direct insert policy would be unsafe |
| Schema/migration drift | HIGH: 9 applied-migration tables missing; history diverged |
| Payment idempotency | PASS with one critical webhook bug fixed locally |
| Withdrawal concurrency | LOW: missing row lock |
| Storage policies | PASS: owner-scoped writes, private premium bucket, canonical path check |
| Edge Functions | PASS after type fixes; manual-auth webhooks reviewed |
| Advisors | 136 security WARN, 279 performance WARN |

## 2. Database Inventory and RLS

- 99 tables in `public`; all have RLS enabled.
- Sensitive-table anon probes returned zero rows or HTTP 401:

| Table | Rows | Anon visibility |
|---|---:|---|
| `verification_documents` | 0 | 0 |
| `creator_verification_submissions` | 0 | 0 |
| `payout_methods` | 2 | 0 |
| `admin_permissions` | 1 | 0 |
| `user_roles` | 24 | 0 |
| `audit_logs` | 1 | 0 |
| `push_tokens` | 6 | 0 |
| `app_secrets` | - | HTTP 401 |
| `coins` | - | 0 |
| `creator_wallets` | - | 0 |
| `wallet_transactions` | - | 0 |
| `withdrawals` | 2 | 0 |
| `gift_transactions` | 4 | 0 |

Advisors reported 136 security WARNs (115 `SECURITY DEFINER` functions executable by authenticated, 19 by anon, leaked-password protection warning, extension in public) and 279 performance WARNs (151 `auth_rls_initplan`, 128 multiple permissive policies). These are hardening items, not proof of exploitability.

## 3. Confirmed Findings

### 3.1 MEDIUM (latent): profile PII columns exposed to anon

`profiles_select_public` uses `qual = true` and exposes the table to anon. An anon PostgREST probe successfully selected:

```
GET /rest/v1/profiles?select=id,contact_email,date_of_birth
HTTP 206, 21 rows readable
```

Current data exposure is limited because all 21 rows have `contact_email = NULL`, `date_of_birth = NULL`, `age_verified = false/0`, and no verification method. The columns are nevertheless readable if populated later.

**Impact:** future PII disclosure (email and date of birth) to unauthenticated clients.
**Recommendation:** revoke column-level `SELECT` on PII fields from `anon`, expose a public view with only public profile fields, or move PII to a private table. Keep self-access through an authenticated view/RPC.

### 3.2 MEDIUM: live-room metadata and membership publicly readable

Anon REST probes returned:

- `live_audio_rooms`: 97 rows, including `HostCreatorId`, `RecordingMetadata`, `BackgroundAudioUrl`.
- 2 rooms have recording metadata; 2 have background audio.
- Both observed background audio URLs are public storage URLs; 0 premium-audio paths and 0 signed/auth URLs were observed.
- `live_room_members`: 287 rows, 74 active, including `UserId` and role (host/listener/moderator/speaker).
- `live_speaker_requests`: 56 rows.
- `live_room_presence`: 0 rows at inspection time.

**Impact:** unauthenticated enumeration of hosts, participants and live-room metadata; privacy and targeting risk. The current public audio URLs are not premium content, but the schema permits metadata leakage.
**Recommendation:** restrict base-table SELECT to room members/participants where possible, or expose a curated public view without `HostCreatorId`, member IDs and recording metadata. Ensure any public room list uses a security-barrier view.

### 3.3 MEDIUM (latent): `bible_scripture_cache` accepts public inserts

Policies observed:

- INSERT `"Hosts can insert scriptures"`: `with_check = true`, roles `{public}`.
- SELECT `"Room members can read cached scriptures"`: `qual = true`.

The table currently has 0 rows, but any client with the anon key could insert rows if the table is populated/used. **Recommendation:** require an authenticated host role and a room-scoped check; remove `true` checks.

### 3.4 HIGH (latent): super-chat RPC references a missing table

`send_super_chat(p_room_id bigint, p_message text, p_amount integer)` exists and references `public.super_chats`, but `super_chats` is missing from every production schema. The RPC would fail at runtime. `super_chat_repository.dart` calls it, but `showSuperChatSheet`/`SuperChatBanner` have no callers, so the feature is effectively dead code.

The repo migration that creates `super_chats` also defines a direct authenticated INSERT policy (`auth.uid() = user_id`) and public SELECT. If the table were restored without policy review, users could insert super-chat rows directly without the coin debit performed by the RPC.

**Recommendation:** reconcile the migration, recreate the table with no direct client INSERT (RPC-only), and either wire or remove the dead UI.

### 3.5 HIGH: schema and migration-history drift

Production applied a migration named `20260907000000_podbean_feature_parity`, but the following tables it should create are absent:

`episode_chapters`, `fan_clubs`, `podcast_comments`, `podcast_folder_items`, `podcast_folders`, `podcast_reviews`, `podcast_user_settings`, `recordings`, `super_chats`.

Migration history comparison:

- Production: 120 applied migrations.
- Repository: 113 migration files.
- 12 applied names absent from repo, including `fix_live_audio_rooms_id_default`, `tighten_storage_owner_update_policies`, `optimize_episode_owner_rls_auth_initplans`, `protect_private_podcasts_and_optimize_owner_rls`, `optimize_profile_owner_rls`, `restrict_profile_table_ddl_privileges`, `create_private_premium_audio_storage`, `enforce_private_premium_audio_and_subscriber_storage_access`, `require_unexpired_premium_subscription_period`, `require_canonical_creator_owned_premium_audio_paths`, `restrict_subscriber_premium_audio_to_canonical_paths`, `synchronize_creator_premium_badge_with_valid_subscription_status`.
- 5 repo migrations not applied: `legacy_schema_baseline`, `fix_live_audio_rooms_defaults`, `index_stage_invitation_inviter`, `premium_audio_security_reproducible`, `sync_premium_creator_badges`.
- 3 version mismatches: `fix_profile_follow_counts` (repo `20261104090000` / db `20261104151353`), `full_app_audit_repairs` (repo `20261104120000` / db `20261104151359`), `live_stage_invitations_acceptance_flow` (repo `20261105130000` / db `20261105142204`).

**Impact:** fresh environments cannot reproduce production; the super-chat and feature-parity tables are missing; future migrations may fail or silently diverge.
**Recommendation:** take a production schema snapshot, generate a baseline/reconciliation migration, restore missing tables with reviewed RLS, and align repo filenames/versions with `supabase_migrations.schema_migrations`. Do not apply to production without approval and a rollback plan.

## 4. RPC and Privilege Review

| Function | Finding |
|---|---|
| `send_gift` | Auth required, 40/min rate limit, gift enabled/active checks, atomic guarded debit. `p_quantity` is unbounded; only overflow errors stop abuse. |
| `send_super_chat` | Auth, validation and 20/min rate limit, but missing table makes it non-functional. |
| `request_withdrawal` | Auth, minimum 10, creator/admin role check, atomic debit. `p_method` is stored as a note only; document this. |
| `set_member_role` | Host-only, role allowlist, speaker-slot checks. Good. |
| `invite_speaker` | Delegates to `create_stage_invitation`; host-only, live-room, banned and listener checks. Good. |
| `approve_speaker_request` | Host/co-host check. Good. |
| `start_live_room` | Creator/admin check. Good. |
| `join_live_room` | Ban, live, locked and followers-only checks. Good. |
| `send_live_message` | Membership/ban/slow-mode checks, but accepts arbitrary `p_message_type`; any member can spoof `'system'`. The client renders `type == 'system'` as a system message (`comment_repository.dart:294,332`). No CHECK constraint and no direct INSERT policy. **MEDIUM.** Add an allowlist/CHECK. |
| `send_live_reaction` | No rate limit and arbitrary reaction type. **LOW.** |
| `delete_account` | `SECURITY DEFINER`, `search_path = auth`, deletes only the caller's `auth.users` row. Good. |
| `is_admin` / `has_admin_permission` | Role checks; recursion-safe. Good. |
| `admin_set_role` | Requires `has_admin_permission('admin')`; only listener/creator targets; no self-demotion; no escalation path found. |
| `approve_withdrawal` / `reject_withdrawal` | Require `is_admin()`, guard `Status = 'pending'`, but read without `FOR UPDATE`. Two concurrent admins could both see pending and double-decrement the pending balance / insert transactions. **LOW.** Add `FOR UPDATE`. |
| `record_stripe_coin_purchase` | Idempotent via unique session ID + `FOR UPDATE`; validates provider/user/amount. Good. |
| `complete_paystack_charge` | `FOR UPDATE`, amount and ownership validation, idempotent. Good. |
| `refund_stripe_coin_purchase` / `refund_paystack_charge` | `FOR UPDATE`, status guard, `greatest(balance - amount, 0)`. Clamping means a refund after spending may not fully reverse value; document the policy. |
| `purchase_coins` | Service-role only (`auth_exec = false`); not client-exploitable. |
| `get_wallet_snapshot`, `ensure_wallet` | Scoped to the caller's UID. Good. |
| `grant_premium`, `sync_subscription`, `revoke_premium_by_subscription`, `record_paystack_charge`, `record_coin_purchase_payment_intent`, refunds | Service-role only (`auth_exec = false`). Good. |

## 5. Edge Functions

| Function | Auth posture | Verdict |
|---|---|---|
| `stripe-checkout` | `verify_jwt = false`; CREATE manually validates JWT; webhook verifies Stripe signature; prices from `coin_package_prices`; credits via service-role RPCs | PASS |
| `mobile-money-checkout` | `verify_jwt = false`; CREATE validates JWT, server-side GHS price, pending ledger row; STATUS enforces purchase ownership; WEBHOOK verifies Paystack HMAC SHA-512 | PASS after critical TDZ fix; HMAC comparison is not constant-time (LOW) |
| `livekit-token` | `verify_jwt = true`; auth, room live/locked/followers-only, ban, membership, mute, publish checks; 30-minute TTL | PASS |
| `livekit-sync-participant-role` | JWT; host can sync anyone, non-host only self; DB role is source of truth | PASS |
| `livekit-background-audio` | JWT; host-only; public audio bucket allowlist; volume bounds | PASS |
| `livekit-room-recording` | JWT; host-only; egress control token; start checks room live | PASS (end deletes room before status check; minor ordering issue) |
| `finalize-live-recording` | JWT; host-only; storage path exactly two segments and must start with user ID or egress ID; service role only after checks | PASS |
| `push-notify` | `verify_jwt = false`, but requires service-role key or `PUSH_NOTIFY_SECRET`; preference filtering | PASS |
| `rss-feed` | Public anon client; published shows and published non-premium episodes only; includes owner email by design | PASS |

`deno check` initially failed with 30 errors in `mobile-money-checkout`, `push-notify` and `rss-feed`; all were fixed and the current check exits 0. The critical mobile-money TDZ bug is documented in `BUG_FIX_CHANGELOG.md`.

## 6. Storage Policies

Buckets: `audio` (public, 314,572,800 bytes), `avatars`, `banners`, `covers`, `thumbnails` (public), `premium-audio` (private, 209,715,200 bytes), `verification` (private).

Verified policies:

- Public buckets: SELECT allowed for `{anon, authenticated}`; INSERT/UPDATE/DELETE restricted to `authenticated` where `storage.foldername(name)[1] = auth.uid()::text`.
- `premium-audio`: owner-folder INSERT/UPDATE/DELETE/SELECT; subscriber SELECT requires `has_active_premium()` **and** an `episodes` row with `IsPremium = true`, `IsPublished = true`, `Status = 'published'`, and `AudioUrl = 'premium-audio/' || name`. Canonical-path enforcement is present.
- `verification`: owner folder ALL; `{authenticated}` reviewers with `has_admin_permission('moderator') OR is_admin()` can SELECT.
- No anon INSERT/UPDATE/DELETE policies were observed on any bucket.

**Residual risk:** public `audio` bucket SELECT is broad by design; any premium file accidentally uploaded there becomes public. Client upload code must always use `premium-audio` for premium episodes. `episodes` currently has 0 rows, so premium RLS could not be tested with real data.

## 7. Data and Test Limitations

- Production inspection was read-only; no role-switch SQL (`SET LOCAL ROLE anon` failed with `SQLSTATE 28P01`), so anon behavior was tested through PostgREST.
- pgTAP suites were not run: Docker is unavailable and no local Postgres/Supabase stack exists.
- `episodes` is empty, so premium episode RLS was reviewed statically but not exercised.
- Realtime authorization was not tested.
- Payment sandbox E2E was not possible without credentials and a public webhook URL.

## 8. Evidence

The live read-only production inspection and PostgREST probes were completed in
the earlier audit pass. They were not repeated during final local re-verification
on 2026-11-07; that pass had no configured staging integration credentials.
Production observations below are retained from the recorded inspection evidence,
while local migration/function review and Flutter/Deno checks were revalidated
separately. No production writes, migrations, permission changes or deployments
were performed.

- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\applied_migrations.json`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\deployed_tables.json`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\fn_sql\*.sql`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\storage_policies_names.json`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\storage_policies_detail.json`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\advisors_security.json`
- `C:\Users\GOGOVAI\AppData\Local\Temp\opencode\advisors_performance.json`
