# EcoCast — Current Production Forensic Audit

**Date:** 2026-09-04
**Auditor:** Implementation/audit agent (read-only phase — no application code, migrations, or database were modified)
**Scope:** Live tree of `Gogovai/EcoCast` @ commit `1be3f71` (the only commit) plus git history (identical — single commit).
**Commands executed:** `flutter analyze` (6 minor issues), `flutter test` (170/170 pass), `flutter test --coverage` (31.2% line), `dotnet build` (backend builds clean), `flutter build web --release` (succeeded earlier in session). Not executable here: `flutter build apk --release` (Android/gradle not warmed on this machine), any iOS build (Windows host), and the pgTAP SQL suites (require a live Supabase/Postgres with pgTAP).

---

## 1. Executive summary

EcoCast is much further along than a typical "alpha": the **Supabase backend is the real, hardened architecture** — ~50 ordered migrations, broad RLS, SECURITY DEFINER RPCs with role checks, pgTAP security tests, and four well-built Edge Functions (Stripe, Paystack/MoMo, LiveKit, push). The Flutter client is a clean, environment-gated app whose demo mode never touches production. Prior P0 findings visible in older audit documents (gift-split math, free-coin RPC, dual themes, dead legacy pages) **have been fixed** in this tree.

What still blocks a real production launch:

1. **Financial-integrity hole (P0):** `coins` and `creator_wallets` are `GRANT UPDATE` to `authenticated` with own-row RLS update policies and no balance CHECK constraints — a malicious client can mint coins / inflate its own wallet directly via PostgREST, then convert to withdrawable creator earnings. The SQL security suite never tests self-write tampering.
2. **Android/web push is dead end-to-end (P1):** `push-notify` calls the retired FCM **legacy** endpoint (`fcm.googleapis.com/fcm/send`, `key=` auth), discontinued June 2024; and there is no `google-services.json` in `android/`. APNs is implemented correctly but depends on uncommitted `.p8`/env secrets.
3. **Demo/fake content is baked into the authoritative migration set (P1):** seeded podcasts, six demo live rooms, demo users/creators, wallet/gift/withdrawal fixtures, and an exempt-from-cleanup "demo rooms keep-alive" migration that keeps fake rooms live **in every environment** including production.
4. **`end_stale_rooms` is granted EXECUTE to `authenticated` (P1):** any signed-in client can call `end_stale_rooms(interval '0')` and end every live room (server only needs it via pg_cron).
5. **`start_live_room` is not server-role-gated (P1/P2):** any authenticated listener can start/host a live room directly via the RPC (UI hides it for listeners only).
6. **Duplicate/legacy architecture is committed (P2 cleanup):** a full .NET backend (`backend/EcoCast.API`, 214 files, builds clean, **zero callers**), a conflicting legacy migration directory (`database/supabase/migrations/`), `infrastructure/Dockerfile.api`, and 353 QA artifacts (Playwright scripts, screenshots, debug dumps) committed inside `flutter/.qa`.

Overall classification: **Backend/database: GREEN-ISH (needs the P0/P1 fixes above). Client feature layer: GREEN for core flows with a YELLOW belt of verification gaps (push, premium lifecycle, some creator-route server authz). Repository hygiene: RED for production (dead backend + QA junk committed).**

---

## 2. Actual architecture (traced from source, not documents)

```
Flutter app (lib/, 214 files; Riverpod 3 + go_router)
  ├─ lib/screens/*        → five-tab shell (MainShell) + primary detail screens
  ├─ lib/features/*       → feature pages (Admin, Creator Studio/Uploads/Wallet, Live rooms,
  │                         Settings subpages) + providers; registered routes in app_router.dart
  ├─ lib/repositories/*   → 27 repositories; Supabase-backed when a client is configured
  │                         (SupabaseConfig.tryResolveClient), mock/demo only when unconfigured
  ├─ offline cache (Hive) → metadata + search history mirror; connectivity_plus sync coordinator
  └─ Auth: Supabase Auth (email/password + Google/Apple OAuth, PKCE)
        ↓
Supabase (PostgREST / RLS / Realtime / Storage)
  ├─ ~50 migrations in supabase/migrations/ (authoritative, Aug–Sep 2026)
  ├─ Postgres RPCs (SECURITY DEFINER, role-checked) ← client `.rpc()` calls
  ├─ Realtime publication: coins, creator_wallets, wallet_transactions, live_audio_rooms,
  │   live_room_messages, notifications, playlists, playlist_items, user_follows, bookmarks,
  │   listening_history, episode_downloads, search_trends, hashtags, categories, featured_collections
  ├─ Storage buckets: avatars (public), covers/banners/thumbnails (public),
  │   audio (private), verification (private, 15 MB, image/pdf only)
  └─ Edge Functions: stripe-checkout, mobile-money-checkout, livekit-token, push-notify
        ↓
Stripe (checkout + webhooks) · Paystack/MoMo (GHS) · LiveKit (voice) · FCM/APNs (push)
```

**Backend status determination (EcoCast.API):** the prompt asks A/B/C/D. Evidence is unambiguous: **D — duplicate/legacy architecture, unused by any client.**
- `grep -rn "EcoCast.API\|localhost\|10.0.2.2\|baseUrl" flutter/lib` → **zero matches**; pubspec has no HTTP client dependency.
- The only Dart→server path is `supabase_flutter` (PostgREST + Edge Functions).
- No CI, no `.github`, no deployment reference invokes it; `infrastructure/Dockerfile.api` exists but nothing consumes it.
- It compiles (0 warnings/errors, .NET 10) and is internally complete (Clean Architecture + MediatR + EF/Npgsql + JWT + its own controllers for auth/payments/live/etc.), i.e. a full parallel backend that duplicates the Supabase domain model (it even has its own `SendGiftCommand` accepting **client-supplied `CoinCost` and `PlatformCommissionRate`** — a payments-trust violation that only matters if this code is ever resurrected).
- It is an orphan: keep for reference or delete; never deploy.

---

## 3. Repository / Git status

| Item | State |
|---|---|
| Branch | `master` only (local + `origin/master`); default branch master |
| History | **1 commit** `1be3f71` "Initial commit" — history == current tree for secret scanning |
| Working tree | Clean (nothing uncommitted) |
| Remote | `origin https://github.com/Gogovai/EcoCast.git` (public) |
| Structure | root: `flutter/` (app + supabase + backend + docs artifacts), `docs/`, `FORENSIC_AUDIT_REPORT.md` (older audit), `.gitignore` |

**Repository hygiene findings (all current tree):**

| # | Finding | Path | Severity |
|---|---|---|---|
| R1 | Whole `.NET` solution committed incl. `obj/`-free source but no consumer | `backend/` (214 .cs, `.sln`, 7 projects), `infrastructure/Dockerfile.api`, `backend/AddCreatorEconomy.sql` | P2 (cleanup) |
| R2 | **353 QA artifacts committed**: Playwright `.mjs` debug scripts, `*_out*.txt` dumps, 180+ screenshots, nested `.qa/flutter/.qa/…` duplication | `flutter/.qa/**` (353 tracked files) | P2 (cleanup; public repo) |
| R3 | Legacy migration directory conflicts with authoritative one (both create the same entities; authoritative `20260804000000` **drops** what `database/…20260801000001` creates) | `database/supabase/migrations/` (2 files) vs `supabase/migrations/` (~50) | P1 (confusion/conflict risk) |
| R4 | Older forensic report committed at repo root (stale, describes pre-git state) | `FORENSIC_AUDIT_REPORT.md` | P3 |
| R5 | `screenshot.js` stray script | `flutter/screenshot.js` | P3 |
| R6 | `.gitignore` only excludes `.qa/pw_chrome_profile_*/`; the rest of `.qa` remains tracked | `flutter/.gitignore` | P2 |
| R7 | Local (untracked) Supabase CLI state exists on disk (`supabase/.temp/linked-project.json`, `project-ref`, pooler url) — not committed (`.temp` excluded) — but confirms the prod project is linked locally | `flutter/supabase/.temp/` | Info |

---

## 4. Secret / security findings (current tree AND git history — identical, 1 commit)

Full scan: filename patterns (`*.env`, `*secret*`, `*credential*`, `*.pem|pfx|p12|key`, `appsettings*`, `google-services*`, `firebase*`, `token*`), content patterns (JWTs, `sk_live_`/`sk_test_`, `service_role`, private keys, session JSON), plus the entire `.qa` dump.

**No live/high-value secrets found.** Detail:

| File/path | Secret type | Tree/History | Severity | Remediation |
|---|---|---|---|---|
| `lib/core/config/supabase_config.dart:33` | Supabase **anon (publishable)** JWT for prod project | Both | Info — anon keys are designed to ship; RLS is the boundary. Verified no `service_role` key in client. | None; keep behind RLS |
| `backend/EcoCast.API/appsettings.json` | Placeholders only (`Password=change-me-local-only`, `Jwt.Secret=replace-with-…`, empty Supabase keys) | Both | Info — not real secrets; never replace with live values in this file | Keep placeholders; use env overrides |
| `supabase/.temp/*` (on disk, untracked) | Project ref/URL of linked prod project | Neither (untracked) | Info | Ensure `.temp` stays ignored |
| Android/iOS Firebase configs | **Absent** (`google-services.json` / `GoogleService-Info.plist` not committed — required for FCM production) | N/A | P1 | Add at release-build time; never commit real ones, or use Firebase `google-services` plugin with CI secrets |
| Edge-function secrets (STRIPE/PAYSTACK/LIVEKIT/APNs/FCM/PUSH_NOTIFY) | Read from `Deno.env` only; no values in repo | Both | None | Provision via `supabase secrets set` |

No `.env` committed, no private keys, no service-account JSON, no token-extraction scripts, no session exports. The `session_export.json`/token-extraction scripts named in the older audit are gone from this tree.

---

## 5. Supabase database audit (migrations)

~10.7k lines across 50 migrations (`20260804…` → `20260903…`). No duplicate/legacy directories inside `supabase/` itself; ordering is consistent; earlier functions are superseded by later `CREATE OR REPLACE` in an explicitly documented lineage (notably `send_gift` across 4 revisions).

**Table matrix (financial & security-critical subset; all tables RLS-enabled unless noted):**

| Table | Migration | RLS | Client consumer | Status |
|---|---|---|---|---|
| `users` | 20260804000000 | ✅ (own-select; UPDATE revoked from anon/auth!) | auth/profile/home | ✅ |
| `profiles` | 20260804000000 | ✅ own + public read | everywhere | ✅ |
| `settings` | 20260804000000 | ✅ own | settings/home | ✅ |
| `notifications` | 20260804000000 | ✅ own | notifications UI | ✅ |
| `creator_profiles` | 20260804000000 | ✅ own | creator pages | ✅ |
| `podcasts` / `episodes` | 2026080401/03 | ✅ (public select, owner write) | podcast/player/discover | ✅ |
| `live_audio_rooms` + members/messages/presence/reactions/analytics/speaker_requests/bans | 2026080404 + sprints | ✅ public read, host/member writes | live UI + realtime | ✅ (see authz notes §12) |
| `coins` | 2026080406 | ✅ own-row **UPDATE allowed** | wallet | 🔴 see P0-1 |
| `creator_wallets` | 2026080406 | ✅ own-row **UPDATE allowed** | wallet/dashboard | 🔴 see P0-1 |
| `wallet_transactions` | 2026080406 | ✅ owner/actor | wallet | ✅ |
| `gift_transactions` | 2026080406 | ✅ sender/creator only | live/gift | ✅ |
| `withdrawals` | 2026080406 | ✅ own or admin | admin | ✅ |
| `platform_revenue` | 2026080406 | ✅ admin only | admin | ✅ |
| `payout_methods` | 2026080406 | ✅ own | wallet | ✅ |
| `coin_packages` / `coin_package_prices` | 2026080406 / 20260823–25 | ✅ public read | wallet/edge fns | ✅ |
| `coin_purchases` | 2026081300 | ✅ own select; service_role all | edge fns | ✅ |
| `subscriptions` | 2026080505 | ✅ own select | premium flow | 🟡 (no revoke path) |
| `push_tokens` | 2026080505/27 | ✅ own CRUD | fcm service | ✅ |
| `app_secrets` | 2026082700 | deny-all RLS; service_role only | trigger | ✅ |
| `admin_permissions` / `audit_logs` / banners/announcements | 2026081700 | admin-tier checks | admin UI | ✅ |
| search/history/saved/trends/hashtags/collections/recommendation_cache | 2026080700/16 | public read + own write | discover/search | ✅ |
| playlists/follows/comments/likes/verification/reports/downloads/listening_history/bookmarks/blocks | 2026080501–03, 20260810–11 | owner-scoped | library/profile/comments | ✅ |

**Cross-cutting SQL audit results:**
- ✅ **RLS enabled everywhere** (including an explicit sweep migration `20260805060000` that enables RLS on every policy-less table).
- ✅ SECURITY DEFINER functions overwhelmingly pin `SET search_path`; a documented invariant (`20260805060000`, `20260828000000`).
- ⚠️ **Regression:** the **final** `send_live_message` redefinition (`20260903000000_chat_message_length_limit.sql`) is `SECURITY DEFINER` **without** `SET search_path` — the only current function violating the project's own invariant. Exploitability is low on Supabase (PG15+ hardened `public` schema), but fix for consistency (P2).
- ✅ Default privileges fixed so new functions start with **no** auto-grants (`20260828000000` closes the "CREATE OR REPLACE re-grants EXECUTE to anon" leak; pgTAP tests assert the webhook RPCs are service_role-only).
- ✅ Storage: anon `INSERT/UPDATE/DELETE` revoked globally; `verification` + `avatars` buckets enforce per-bucket `file_size_limit` + `allowed_mime_types`; `covers/banners/thumbnails/audio` rely on the global 50 MB default and folder-scoped policies (⚠️ no per-bucket MIME allow-list on audio/covers — P2: restrict audio MIME types and set a realistic episode size limit).
- ⚠️ **Demo content is committed in production migrations** — see finding P1-2 (§11).

---

## 6. RPC audit (representative + all financial)

| RPC | Migration(s) | Dart caller | Authz | Status |
|---|---|---|---|---|
| `become_creator`, `ensure_user_profile`, `delete_account`, `export_account_data`, `clear_account_data` | 20260804/05/20 | auth/profile/settings | SECURITY DEFINER, uid-scoped; `delete_account` sets `search_path=auth`, granted to authenticated only | ✅ |
| `start_live_room` | 2026080404 | live host | uid only — **no creator-role check** | 🟡 P1/P2 §11 |
| `end_live_room` | 2026080404 | live host | host-only check | ✅ |
| `send_live_message` (final) | 2026090300 | live chat | member + not-banned + room-live + 2000-char cap | ✅ (search_path regression above) |
| `join/leave_live_room`, `request/approve/reject/invite_speaker`, `set_member_role`, `heartbeat_live_room`, `send_live_reaction` | 20260804–09 | live UI | role checks inside functions | ✅ |
| `send_gift` (final) | 20260826020000 | gift repo | authenticated; atomic guarded debit, 40/min rate, `GiftsEnabled` gate, full ledger | ✅ |
| `purchase_coins` | 2026080406 → revoked to service_role @2026081300, hardened @2026082800 | **none** | service_role only (verified by pgTAP) | ✅ fixed |
| `record_stripe_coin_purchase`, `record_coin_purchase_payment_intent`, `refund_stripe_coin_purchase`, `record/complete/refund_paystack_charge` | 2026080505/1300/2200 | edge functions | service_role only, idempotent by session/reference, amount-checked | ✅ |
| `grant_premium` | 2026080505 | stripe webhook | service_role only | ✅ (lifecycle gap §11) |
| `request_withdrawal` | 2026080406 + sprint9 | wallet | creator/admin role check, min $10 | 🟡 race §11 |
| `approve/reject_withdrawal`, `get_withdrawal_requests` | 2026080406 | admin | `is_admin()` gate | ✅ |
| `get_wallet_snapshot`, `ensure_wallet`, `get_creator_dashboard` | 2026080406 | wallet/dashboard | uid-scoped | ✅ |
| `admin_*` (set_role/tier/status, review_verification/withdrawal, resolve_report, audit log, announcements, banners) | 2026081700 | admin UI | `has_admin_permission(tier)` SECURITY DEFINER matrix | ✅ |
| `notify_user`, triggers `fn_notify_*`, `register/unregister_push_token`, `fn_notify_push`, `get_app_secret` | 20260815/27 | notifications/fcm | notify = service_role; `get_app_secret` revoked from all clients | ✅ |
| search/discover suite (`discover_search`, `get_trending*`, `get_search_suggestions`, `record_search`, history/saved/pinned, `get_discover_shelves`, …) | 20260807/16 | discover/search UI | anon-read/own-write, escaping | ✅ |
| `end_stale_rooms(interval)` | 20260804/08/18/19 | **none (pg_cron)** | ❌ **granted EXECUTE to authenticated** | 🔴 P1 §11 |

---

## 7. Edge Function audit

| Function | Purpose | Caller | Auth | Status / issues |
|---|---|---|---|---|
| `stripe-checkout` (227 ln) | Create Checkout (coins/premium) + webhook (credit coins / grant premium / refund) | `payment_repository` (+ Stripe) | create: Supabase JWT; webhook: Stripe signature `constructEvent` | ✅ Server resolves price from `coin_packages`+`coin_package_prices` (never trusts client amount). 🟡 **No `subscription.deleted`/`invoice.payment_failed` handling** → Premium not revoked on cancel/non-payment (P1/P2). |
| `mobile-money-checkout` (274 ln) | Paystack GHS MoMo: create charge (pending ledger row), status (ownership-checked), webhook (HMAC-SHA-512 verified; amount verified vs pending row) | wallet mobile-money sheets + Paystack | JWT / HMAC | ✅ Robust: native GHS pricing, exactly-once credit, refund reversal. 🟡 GHS-only by design; FX fallback constant default 15.2 (env override). |
| `livekit-token` (149 ln) | Mint LiveKit JWT after validating room exists/live and publish role | `live_voice_service` | Supabase JWT (verify_jwt=true) | ✅ Server-side mayPublish matrix (host/co_host/speaker vs listener). 🟡 Listeners get `canPublishData:true` (minor); no rate limit on minting (P3). |
| `push-notify` (318 ln) | Send pushes to device tokens w/ per-type preference filtering | DB trigger `fn_notify_push` (PUSH_NOTIFY_SECRET) or admin (service key) | Bearer secret/service key | 🔴 **FCM path uses the retired legacy API** (`https://fcm.googleapis.com/fcm/send` with `Authorization: key=…`) — discontinued June 2024; Android/web pushes will not deliver in 2026 (P1). ✅ APNs ES256 provider-token implementation is correct. 🟡 Comment "no service-account JWT ceremony required for v1" is backwards — v1 **requires** OAuth2 service-account tokens. |

---

## 8. Storage audit

| Bucket | Public | Client consumer | Policies | Status |
|---|---|---|---|---|
| `avatars` | ✅ | profile/avatar uploads | 5 MB, mime jpeg/png/webp; owner-folder write, anon read | ✅ |
| `covers` / `banners` / `thumbnails` | ✅ | podcast/upload repos | public read; owner-folder write (authenticated); **no mime allow-list / no size limit at bucket level** (global default) | 🟡 P2 |
| `audio` | ❌ | episode upload/player | authenticated SELECT only; owner-folder write; **no mime allow-list** (any content type), global 50 MB cap | 🟡 P2 (episodes routinely exceed 50 MB; signed URLs used for playback) |
| `verification` | ❌ | verification uploads | 15 MB; jpeg/png/webp/pdf; owner-scoped | ✅ |

---

## 9. Realtime audit

Tables published (`supabase_realtime`): `coins`, `creator_wallets`, `wallet_transactions`, `live_audio_rooms`, `live_room_messages`, `notifications`, `playlists`, `playlist_items`, `user_follows`, `bookmarks`, `listening_history`, `episode_downloads`, `search_trends`, `hashtags`, `categories`, `featured_collections` (replica-identity migration `20260831000000` present for proper PK diffs).

Client consumers (`.onPostgresChanges`) verified in: home provider (rooms/notifications/trending), live repo + live host repo (rooms/messages/members), discover provider (trends/hashtags/collections), library page (listening/downloads/playlists), gift repo (wallet updates), comment repo (messages/replies), follow repo. Realtime is RLS-scoped for authenticated subscribers. Financial tables being broadcast to own subscribers is acceptable; ensure the web client never exposes another user's balance through subscribed rows (RLS covers this).

---

## 10. Environment audit

Verified in `lib/core/config/` (single source, compiled into Android/iOS/web identically via `--dart-define`):

- `APP_ENV` ∈ {development, staging, production}; **no silent production default** — absent/unknown → development (demo).
- `SUPABASE_URL`/`SUPABASE_ANON_KEY` override everything; per-env defaults exist only for production.
- **Cross-connection guard:** `isConfigured == false` (with a loud `configWarning`) whenever a non-production env resolves to the production project URL → dev/staging can never accidentally hit production.
- Production URL + **anon** key are compile-time constants — anon is publishable; no service-role key anywhere in client code (`git grep service_role` → only `supabase/config.toml`).
- Edge-function secrets and FCM/APNs credentials are env/`supabase secrets` only.
- iOS deep-link scheme `io.ecocast.app://` + web `#/auth/callback` OAuth redirect are the only hardcoded platform URLs.
- Consistent across platforms because configuration is Dart-compile-time, not per-platform files. ✅

---

## 11. Production blockers & findings ledger

Format: SEVERITY · PATH · EVIDENCE · WHY IT MATTERS · FIX · TEST REQUIRED

**P0-1 — Users can mint coins / inflate their own wallet via direct UPDATE**
- `supabase/migrations/20260804060000_connect_creator_economy.sql` lines 516–519 (`GRANT SELECT, INSERT, UPDATE ON public.coins / public.creator_wallets TO authenticated`) and RLS policies lines 541–544 (`coins_update_own` … `FOR UPDATE TO authenticated USING ("UserId" = auth.uid())`, no WITH CHECK / column guard) and 555–558 (`creator_wallets_update_own`, same shape).
- PostgREST lets an authenticated user `PATCH public.coins SET "Balance"=999999999` (own row) and `PATCH public.creator_wallets SET "AvailableBalance"=999999` (own row). `send_gift`/`request_withdrawal`/`approve_withdrawal` are SECURITY DEFINER and will happily operate on the tampered balances. Withdrawal requests are real-money payout intent. The pgTAP suite (`supabase/tests/security_test.sql`) asserts anon-denied and cross-user RLS but **never** that an owner cannot inflate own balances.
- Fix: drop the UPDATE grants (keep SELECT, plus INSERT only via `ensure_wallet`-style functions) or rewrite the policies to allow only the specific columns the app legitimately writes — and add `CHECK ("Balance" >= 0)` / `CHECK ("AvailableBalance" >= 0)`. Better: route **all** wallet mutations through SECURITY DEFINER RPCs and revoke table UPDATE from `authenticated` entirely.
- Test: pgTAP — `SET LOCAL ROLE authenticated` + `UPDATE coins SET "Balance"=…` must return 0 rows / raise; same for `creator_wallets`; plus negative-balance CHECK tests.

**P1-1 — Push (Android/web) uses retired FCM legacy API; no google-services.json**
- `supabase/functions/push-notify/index.ts` (~lines 65–79): `fetch('https://fcm.googleapis.com/fcm/send')` with `Authorization: key=${fcmServerKey}`. Legacy FCM HTTP was discontinued June 2024 (Google announcement) — in Sept 2026 this endpoint rejects requests. Also `android/` has no `google-services.json` and `ios/` no `GoogleService-Info.plist`, so device tokens may never register.
- Fix: rewrite `sendFcm` to FCM **HTTP v1** (`https://fcm.googleapis.com/v1/projects/{project}/messages:send`) with an OAuth2 access token from a Firebase service account (exchange via `googleapis` JWT grant in the edge function, or use the Firebase Admin SDK), move `FCM_SERVER_KEY` → service-account credential; add `google-services.json`/`GoogleService-Info.plist` at release build from CI secrets.
- Test: deploy with real credentials and verify an end-to-end Android and web push; extend the SQL trigger test path with a fake `push-notify` call.

**P1-2 — Demo content & demo-room keep-alive ship in production migrations**
- `20260804020000_seed_podcasts.sql`, `20260804050000_seed_live.sql`, `20260804060000` (admin user `admin@ecocast.app` with non-bcrypt `'x'` password + gift/wallet/withdrawal fixtures), `20260826010000_seed_podcast_tags.sql`, and `20260818010000_demo_rooms_keepalive.sql` — the last exempts seeded demo rooms (fixed UUIDs `20000000-…`/`50000000-…`) from the stale-room sweep and force-resets them to `live`, i.e. **fake rooms are kept permanently live wherever these migrations run**.
- The app itself reads real DB rows, so in production the *database* is the source of fake content — violating "search/discovery must not rely on hard-coded fake production content."
- Fix: split demo seeds into dev-only seed files (`supabase/seed.sql` or a `--demo` profile) that are never applied to prod; add a cleanup migration for the seeded demo users/rooms/content on the prod project.
- Test: SQL assertions that prod has no rows from the demo UUID ranges; verify the Live tab is empty (not fabricated) on a fresh prod DB.

**P1-3 — `end_stale_rooms(interval)` executable by any authenticated user**
- `GRANT EXECUTE ON FUNCTION public.end_stale_rooms(interval) TO authenticated` (re-granted in 4 migrations: 2026080404/0800-era file at line 89, 20260818000000:519, 20260818010000:48, 20260819000000:49). The app never calls it (server pg_cron does).
- Any client can run `select end_stale_rooms(interval '0')` and instantly end **every** live room (heartbeats are ~30s old ⇒ `LastHeartbeatAt < now()`), repeatedly — room availability DoS.
- Fix: revoke from `authenticated`; keep service_role/pg_cron only (and don't re-grant on future redefinitions).
- Test: pgTAP `has_function_privilege('authenticated','end_stale_rooms(interval)','EXECUTE') = false`.

**P1-4 — Live-hosting is not server-role-gated**
- `20260804040000_connect_live.sql` `start_live_room` (single definition, no role check) — any authenticated listener can become a host, create rooms, host-speak, and appear in Live listings. UI hides the button for listeners, but RPC is open ("creator routes must be server-authorized, not only UI-hidden").
- Fix: require `users.role IN ('creator','admin')` (or a dedicated `can_host`) inside `start_live_room` (and gate speaker promotion flows identically).
- Test: pgTAP listener-cannot-start-room (and creator-can).

**P1-5 — Withdrawal request has a check-then-act race**
- `request_withdrawal` (`20260804060000` + sprint9) reads `AvailableBalance` (`SELECT`…), then `INSERT`s the withdrawal and `UPDATE`s the wallet — no row lock, no `WHERE "AvailableBalance" >= p_amount` on the debit, no per-user rate cap, no max amount. Two concurrent requests can each pass the balance check and drive `AvailableBalance` negative (pending doubles). Wallet "never negative" is only guaranteed inside `send_gift`, not withdrawals.
- Fix: perform the reserve atomically — single `UPDATE creator_wallets SET "AvailableBalance"="AvailableBalance"-p_amount, "PendingBalance"="PendingBalance"+p_amount WHERE "CreatorId"=v_uid AND "AvailableBalance">=p_amount`, insert the withdrawal only `IF FOUND`; add balance CHECK constraints; consider a withdrawal rate cap.
- Test: pgTAP concurrency/duplicate-request test asserting balance never < 0 and total pending ≤ prior available.

**P2 candidates (fix before launch where cheap):**
- `send_live_message` final body missing `SET search_path` on SECURITY DEFINER (20260903000000).
- Stripe **premium subscription lifecycle** — no `customer.subscription.deleted` / `invoice.payment_failed` webhook handling → `grant_premium` never revoked (subscriptions table exists). Implement revoke + grace handling.
- `approve_speaker_request(p_room_id, p_request_id)` never verifies the request belongs to `p_room_id` (host can approve a request row created against a different room; member added to their room). Cross-room confusion only.
- Uploads to `audio`/`covers`/`banners`/`thumbnails` buckets lack per-bucket MIME allow-lists; `audio` global 50 MB cap likely below real episode sizes.
- `coins`/`creator_wallets` have no `CHECK (balance >= 0)` (defense-in-depth for any future bug).
- Settings UI exposes only a subset of the ~25 push-preference columns the backend honors (most default on).
- Seeded `auth.users` admin row uses `'x'` as `encrypted_password` (cannot log in — OK) but the role `admin` + `is_admin()` (users.role) vs `admin_permissions`/`has_admin_permission` are two parallel admin models — consolidate to one.
- `livekit-token` grants `canPublishData` to listeners and has no per-user mint rate limit.

**P3 (post-launch):** self-gifting wash-trade (70% cash-back on own coins) analytics; share/stats mocking in `share_repository`; global CORS `*` on edge functions (acceptable with bearer tokens); error-message verbosity on some RPCs; `get_app_secret` triggers logging not included in audit trail.

---

## 12. Authorization audit (server-side, per requirement)

| Check | DB-enforced? | Evidence |
|---|---|---|
| Listener cannot create/host rooms | ❌ | `start_live_room` no role check (P1-4) |
| Host-only end room / approve speakers | ✅ | function-level checks |
| Chat: member-only, live-only, not-banned, length-capped | ✅ | `send_live_message` final body |
| LiveKit publish = host/co_host/speaker | ✅ | edge fn `mayPublish` + pgTAP suite |
| Creator-only withdrawal | ✅ | `request_withdrawal` role guard (+tests) |
| Admin ops (users/verification/withdrawals/moderation/banners) | ✅ | `has_admin_permission(tier)` matrix in every `admin_*` RPC (+tests) |
| Owner-only personal data (settings, notifications, tokens, wallet history, purchases) | ✅ | owner-scoped RLS policies + cross-user pgTAP tests |
| Webhook credit RPCs | ✅ service_role only | `20260828000000` + pgTAP |
| Cross-user financial data | ✅ | RLS `FromUserId`/`CreatorId`/wallet-owner joins + tests |
| **Self-tampering of own wallet/coins** | ❌ | P0-1 (update grant + own-row policy) |
| Demo/admin backdoor users | ⚠️ | seeded fixed-UUID admin cannot authenticate (password `'x'`), but review seed hygiene (P1-2) |

---

## 13. Payment audit

- ✅ **Server-side prices only:** Stripe and Paystack amounts resolved from `coin_packages`/`coin_package_prices` inside edge functions; clients only send `coins` + region. Paystack webhook amount is verified against the pending ledger row before crediting (`complete_paystack_charge`, pgTAP-tested). Stripe metadata set server-side.
- ✅ **Exactly-once credits/refunds:** `record_stripe_coin_purchase` idempotent by session; `coin_purchases` ledger; `refund_stripe_coin_purchase`/`refund_paystack_charge` clamp at zero and flip status once (pgTAP-tested incl. amount mismatch).
- ✅ Webhook signature verification on both providers (Stripe `constructEvent`, Paystack HMAC-SHA-512); functions are `verify_jwt=false` for the webhook path and re-check credentials internally.
- 🟡 The old free-coin RPC `purchase_coins` is properly revoked from clients (pgTAP-asserted) — but see P0-1 for the equivalent table-write path.
- 🟡 Withdrawal payout (approve → real money) is **manual** (no Paystack transfer/payout integration). Acceptable for launch-phase (admin reviews), but a controlled payment-replay/withdrawal double-spend audit needs the P1-5 fix + an operations runbook.
- ⚠️ The orphan .NET backend's `PaymentsController.SendGift` accepts client-supplied `CoinCost` + `PlatformCommissionRate` — do not resurrect without fixing.

---

## 14. Creator economy reconciliation (70/30)

- `send_gift` (final, `20260826020000`) is the single authoritative money path: guarded atomic debit of full cost from buyer `coins` → `round(cost·0.70,2)`/`round(cost·0.30,2)` (no rounding loss for integer coin costs) → `gift_transactions` (CreatorShare/PlatformShare/Status) → creator wallet credit (Available + Lifetime/Today/Weekly/Monthly, TotalGifts, TopGift) → `wallet_transactions` (gift) → `platform_revenue` (30% share) → room `GiftCount`. All statements execute in the RPC transaction ⇒ atomic.
- Reconciliation is possible: `sum(gift_transactions.CoinCost) = buyer spend`; `sum(CreatorShare)` = credited wallet stream; `sum(PlatformShare)` = `platform_revenue` for source `'gift'`; admin can audit. 40/min rate gate + `GiftsEnabled` gate are inside the function.
- Gaps: no per-day spend cap; no self-gift prohibition; withdrawals/admin approval are the only cash-out path and carry P1-5 race; no automated reconciliation job (report-only) yet.

---

## 15. Notification / push audit

- **In-app:** triggers (`trg_notify_on_*`) + `notify_user` (service_role) generate typed notifications with per-type preference columns; UI feed supports read/unread, archive, delete, restore, bulk ops, badges (`recompute_badge`), search — all owner-RLS.
- **Push:** `register_push_token`/`unregister_push_token` RPCs from the app; DB trigger `fn_notify_push` reads `app_secrets` (push URL + dedicated `PUSH_NOTIFY_SECRET`) and calls `push-notify`, which re-checks settings preferences and sends per platform.
- Blockers: P1-1 (FCM legacy API retired + no google-services.json/GoogleService-Info.plist in the tree), APNs `.p8`/team/key/bundle env must be provisioned, `push_notify_url`/key rows must be inserted into `app_secrets` on prod (one-time ops step, documented in code comments). Until then pushes are a silent no-op while in-app feed works — **verify with real credentials before launch.**

---

## 16. LiveKit audit

- Voice layer: `livekit_client` in `live_voice_service` (real mode) with a **simulated connection fallback** in demo/unconfigured builds (tests rely on the simulation).
- Token minting: edge function validates Supabase JWT, room existence + `Status='live'`, then `mayPublish` (owner/co_host/speaker). Listener tokens are subscribe-only. Identity metadata (name/avatar) attached for the audience HUD. Server URL returned from the function, so `LIVEKIT_URL` need not ship in the binary (override via `--dart-define`).
- DB membership model (`live_room_members.Role`, `LeftAt`) is what the edge function trusts — pgTAP suite covers publish/subscribe matrix incl. ended rooms.
- Issues: listeners receive `canPublishData`; no rate limit on token minting (P3). LiveKit Cloud creds must be provisioned via `supabase secrets set`.

---

## 17. Testing audit

| Layer | What exists | Result |
|---|---|---|
| Dart analyze | — | ✅ 6 issues (5 warnings in tests, 1 info) — no errors |
| Dart unit/widget | 14 files, 170 tests | ✅ all pass; widget tests cover shell tabs, auth (demo), live chat/reactions, mini player, deep-link redirect, region pricing, gift split, offline cache, settings |
| Coverage | `flutter test --coverage` | ⚠️ **31.2% lines** (8,374/26,848) — most untested code is screens/providers |
| SQL/pgTAP | `security_test.sql` (86 assertions), `send_gift_test.sql` (split/rate/ledger) | ⚠️ present but **not run in this environment** (need live Postgres w/ pgTAP) — and security suite has the P0-1 blind spot |
| Backend .NET | 11 test files (`EcoCast.Tests`) | builds; irrelevant (dead backend) |
| Builds | `flutter build web --release` | ✅ succeeded (earlier session) |
| Not run here | `flutter build apk --release`, iOS | ❌ Android gradle not warmed / no iOS on Windows — report explicitly |

**Feature test gaps (important, near-zero meaningful tests):** wallet withdrawal races & direct-update tampering (P0/P1), payment webhooks end-to-end (only SQL-level), push delivery, LiveKit real-device audio, uploads/downloads real bytes, account deletion integration, OAuth round-trips, realtime race conditions, admin flows beyond SQL grants.

---

## 18. Dead / duplicate code audit

| Finding | Evidence | Action |
|---|---|---|
| **Entire .NET backend** (API/Application/Domain/Infrastructure/Shared/Tests, 214 files) | zero Dart/HTTP references; no CI | Remove or quarantine; never deploy (D-class duplicate architecture) |
| `infrastructure/Dockerfile.api` | containerizes the dead API | Remove with backend |
| `backend/AddCreatorEconomy.sql` | stray SQL outside migration dirs | Remove (superseded by `supabase/migrations`) |
| `database/supabase/migrations/` (2 legacy Aug-1 migrations) | conflict with authoritative set (authoritative drops their tables) | Delete; keep `supabase/migrations/` only |
| `flutter/.qa/**` (353 files) | debug scripts/screenshots/nested `.qa` copies committed | Remove from git + extend `.gitignore` |
| Dual UI surfaces `lib/screens/*` vs `lib/features/*` | router comment documents legacy feature pages intentionally kept registered; both compile against the same repositories/theme | Acceptable-but-confusing; future consolidation (features-first) |
| Dual themes resolved | `lib/theme/app_theme.dart` now re-exports `lib/core/theme/*` (single source); stray gold tokens remain in `app_gradients/shadows` + `podcast_upload_data` | Minor cleanup P3 |
| Root `FORENSIC_AUDIT_REPORT.md`, `flutter/screenshot.js` | stale/leftover | P3 cleanup |
| Dependencies | all pubspec deps used (local_auth 1 file, audio_service 1, file_selector 4, etc.) | No unused deps found |

---

## 19. Production blockers (must-fix list)

1. **P0-1** Revoke direct UPDATE on `coins`/`creator_wallets` (or column-scoped policies) + add non-negative CHECKs + add self-tamper pgTAP tests.
2. **P1-1** Rewrite `push-notify` FCM delivery to HTTP v1 with service-account OAuth2; provision Firebase config at release build; verify Android/iOS/web push end-to-end.
3. **P1-2** Remove demo seed content + demo-room keep-alive from the production path; purge seeded demo data from the prod project.
4. **P1-3** Revoke `end_stale_rooms` from `authenticated` (service_role/pg_cron only).
5. **P1-4** Gate `start_live_room` (and host flows) on creator/admin role server-side.
6. **P1-5** Make `request_withdrawal` atomic (guarded reserve), add balance CHECKs, cap rate/amount.
7. **P2 pre-launch:** `search_path` regression on `send_live_message`; Stripe subscription revoke lifecycle; bucket MIME/size limits for audio/uploads; consolidate dual admin-role models; remove QA junk + dead backend from the public repo.

## 20. Recommended implementation phases

- **Phase A — Financial integrity (P0/P1):** P0-1, P1-3, P1-5 + pgTAP additions + migration; update `send_gift`/withdrawal SQL tests.
- **Phase B — Push & notifications (P1):** FCM v1 rewrite, credential provisioning, Firebase config build step, end-to-end push verification on Android/iOS/web.
- **Phase C — Content & environment hygiene (P1/P2):** demo-seed split (dev-only), prod data purge, live-room role gates, premium subscription lifecycle.
- **Phase D — Repo cleanup (P2):** remove `.NET` backend + Dockerfile + `database/` legacy migrations + `.qa` artifacts; consolidate UI surfaces.
- **Phase E — Launch hardening (P2/P3):** upload MIME/size policy, admin model consolidation, self-gift/wash analytics, rate limits, reconciliation job, expanded test coverage toward the payment/webhook/upload/download/realtime features.

---

## Appendix A — Feature-by-feature matrix

Legend per column: 🟢 production-ready · 🟡 implemented, needs verification · 🔴 incomplete/broken. Classifications are against the CURRENT tree (trace UI → repository → SQL/edge function → test).

| Feature | UI | Backend (SQL/EF) | Database/RLS | Integration | Authorization | Realtime | Tests | Notes |
|---|---|---|---|---|---|---|---|---|
| AUTH | 🟢 | 🟢 Supabase Auth | 🟢 | 🟢 Google/Apple OAuth | 🟢 RLS + uid-scope | n/a | 🟡 demo-mode only | PKCE, session restore; OAuth round-trip untested E2E |
| HOME | 🟢 | 🟢 real repo data | 🟢 | 🟢 | 🟢 | 🟢 rooms/notifications | 🟡 widgets | No hard-coded sections (verified) |
| DISCOVER | 🟢 | 🟢 shelves/categories RPCs | 🟢 | 🟢 | 🟢 anon read | 🟢 trends | 🟡 widgets | |
| SEARCH | 🟢 | 🟢 discover_search + history/saved/pinned | 🟢 | 🟢 | 🟢 own-write | 🟡 | 🟡 | record_search wired |
| LIVE AUDIO | 🟢 | 🟢 | 🟢 | 🟡 LiveKit creds | 🟡 host gate missing (P1-4) | 🟢 | 🟡 simulated | see §11 |
| LIVEKIT | 🟢 | 🟢 token fn | 🟢 | 🟡 provision secrets | 🟢 mayPublish matrix | n/a | 🟡 no device E2E | |
| COMMENTS | 🟢 | 🟢 send_live_message | 🟢 | n/a | 🟢 member/banned/live | 🟢 | 🟡 | search_path regression on final fn |
| REPLIES | 🟢 | 🟢 reply persistence (20260902) | 🟢 | n/a | 🟢 | 🟢 | 🟡 | |
| REACTIONS | 🟢 | 🟢 send_live_reaction | 🟢 | n/a | 🟢 | 🟢 | 🟡 | |
| GIFTS | 🟢 | 🟢 send_gift final | 🟢 | n/a | 🟢 | 🟢 wallet feed | 🟡 SQL split tests | P0-1 wallet UPDATE hole affects source of funds |
| WALLET | 🟢 | 🟢 snapshot/ledger | 🔴 own-UPdate tamperable (P0-1) | n/a | 🟡 | 🟢 | 🟡 | |
| CREATOR ECONOMY | 🟢 | 🟢 70/30 + ledger | 🟢 | n/a | 🟢 | 🟢 | 🟡 | self-gift/wash not addressed |
| CREATOR ONBOARDING | 🟢 | 🟢 become_creator | 🟢 | n/a | 🟡 open to all | n/a | 🟡 | UI-only gating for some flows |
| CREATOR VERIFICATION | 🟢 | 🟢 submit/admin_review | 🟢 | 🟡 uploads | 🟢 | n/a | 🟡 | verification bucket hardened |
| PODCAST UPLOAD | 🟢 | 🟢 | 🟢 | 🟢 storage | 🟢 owner | n/a | 🟡 | demo URL fallback only in demo mode |
| EPISODE UPLOAD | 🟢 | 🟢 | 🟢 | 🟡 audio bucket mime/size | 🟢 owner | n/a | 🟡 | |
| AUDIO PLAYBACK | 🟢 | 🟢 episodes/plays | 🟢 | 🟢 just_audio/audio_service | n/a | n/a | 🟡 | background engine init |
| MINI PLAYER | 🟢 | n/a | n/a | n/a | n/a | n/a | 🟢 | widget-tested |
| LIBRARY | 🟢 | 🟢 history/bookmarks | 🟢 | 🟢 Hive offline | 🟢 own | 🟢 | 🟡 | |
| PLAYLISTS | 🟢 | 🟢 playlist RPCs + realtime | 🟢 | n/a | 🟢 | 🟢 | 🟡 | |
| DOWNLOADS | 🟡 | 🟡 episode_downloads rows | 🟢 | 🟡 offline audio store unclear | 🟢 | 🟢 | 🟡 | metadata offline ✅; real byte-level offline playback needs verification |
| PROFILE | 🟢 | 🟢 users/profiles | 🟢 | 🟢 avatar storage | 🟢 | n/a | 🟡 | |
| FOLLOW/FOLLOWERS | 🟢 | 🟢 user_follows | 🟢 | n/a | 🟢 | 🟢 | 🟡 | |
| NOTIFICATIONS | 🟢 | 🟢 triggers + notify_user | 🟢 | 🟢 | 🟢 | 🟢 | 🟡 | in-app feed real |
| PUSH | 🟡 UI/registration | 🟢 trigger/edge | 🟢 | 🔴 FCM legacy (P1-1) | 🟢 | n/a | 🔴 none | APNs ok, Android/web broken until v1 rewrite |
| SETTINGS | 🟢 | 🟢 save_settings | 🟢 | 🟢 region pricing sync | 🟢 | n/a | 🟡 | subset of prefs exposed |
| ADMIN | 🟢 | 🟢 admin_* RPCs | 🟢 | n/a | 🟢 tier matrix | 🟢 | 🟡 SQL-level | UI on legacy features surface |
| MODERATION | 🟢 | 🟢 reports + admin queue | 🟢 | n/a | 🟢 | n/a | 🟡 | |
| REPORTING | 🟢 | 🟢 comment/user reports | 🟢 | n/a | 🟢 | n/a | 🟡 | |
| OFFLINE/CACHE | 🟢 | n/a | n/a | 🟢 Hive + sync | n/a | n/a | 🟢 | offline_cache tests |
| PAYMENTS | 🟢 | 🟢 service-role RPCs | 🟢 | 🟢 Stripe/Paystack EF | 🟢 | n/a | 🟡 SQL idempotency | E2E webhook not exercised |
| STRIPE | 🟢 | 🟢 | 🟢 | 🟢 | 🟢 | n/a | 🟡 | premium revoke gap (P2) |
| PAYSTACK/MOBILE MONEY | 🟢 | 🟢 | 🟢 | 🟢 GHS | 🟢 | n/a | 🟡 | |
| OAUTH | 🟢 | n/a (Supabase) | n/a | 🟢 | 🟢 | n/a | 🔴 none | needs device E2E |
| DEEP LINKS | 🟢 | n/a | n/a | 🟢 scheme + auth callback | 🟢 redirect | n/a | 🟡 | protected-route redirect tested |
| SHARING | 🟢 | 🟢 | n/a | 🟢 url_launcher/share | 🟢 | n/a | 🟡 | some stats mocked |
| ACCOUNT DELETION | 🟢 | 🟢 delete_account (search_path pinned) | 🟢 cascade | n/a | 🟢 uid-only | n/a | 🟡 none | add integration test |
| ADMIN FINANCIALS / AUDIT | 🟢 | 🟢 get_admin_financials + audit_logs | 🟢 | n/a | 🟢 super_admin | n/a | 🟡 | |
