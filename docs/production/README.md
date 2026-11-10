# EcoCast — Production Documentation Index

**Purpose:** one place to find out which document is **current**, which is a
**historical record**, and what **still needs to happen** before launch.
Docs are classified below — if you read a doc and it feels out of date,
check which section it is in first.

---

## Current web-first audit (2026-11-10) — DRAFT, NOT RELEASED

Start with [the application audit and release gates](FULL_APP_AUDIT_2026-11-10.md).
The active changes are in draft [PR #84](https://github.com/Gogovai/EcoCast/pull/84)
on `fix/general-audit-security-release-20261109`. That report records the latest
comment, live-room, account, sharing, payment and authorization repairs, local
verification, unapplied database migrations and remaining production checks.
Payments are included in the authorized repair scope. Creator earnings stay in
credits; cash payout activation still requires an approved conversion policy
and historical reconciliation.

The checkpoints below are historical and do not establish current release
readiness.

## Historical web-first checkpoint (2026-11-07)

Start here: [WEB_RELEASE_HANDOFF_2026-11-07.md](WEB_RELEASE_HANDOFF_2026-11-07.md) is the current end-to-end checklist from splash/login to logout and the VS Code local validation boundary. The active work is draft GitHub [PR #77](https://github.com/Gogovai/EcoCast/pull/77) on `fix/web-profile-privacy-rpc-20261107`.

Supporting live-backed checkpoints: [WEB_FIRST_BACKEND_REMEDIATION_2026-11-07.md](WEB_FIRST_BACKEND_REMEDIATION_2026-11-07.md) and [MEDIA_UPLOAD_LIVE_RECORDING_AUDIT_2026-11-07.md](MEDIA_UPLOAD_LIVE_RECORDING_AUDIT_2026-11-07.md).

Supabase is healthy, 128 production migrations were recorded, seven compatible missing tables were restored, and the ended-room-state trigger and two FK indexes were applied. The source fixes for stage invitation accept/decline, room layouts, MP3 upload, profiles, auth fail-closed handling and recording recovery are **not yet compiled**. The production draft audio bucket is still publicly readable by direct URL. Super Chat financial SQL, authenticated-user privacy cutover, LiveKit worker deployment and two-participant E2E require further proof. Payment secrets and native/Play Store releases were deferred. **HOLD: do not merge or certify production readiness from source inspection alone.**

A Windows VS Code test runner is at `scripts/validate_ecocast_web.ps1`. The historical October/August reports below describe prior snapshots, **not** current master or current draft status.

---

## 0. Historical application-wide audit (2026-10-19)

`MERGE_VERIFICATION_2026-10-19.md` — documents how the audit fixes were
reconciled onto `master` (`728d536`, fast-forward, no history rewrite): the
honest-playback and stage-details fixes, the CI `--dart-define` fix, and the
repair of a compile break that had landed on master without CI coverage. Read
this first for what is now on `master`; the audit branch remains as a
historical record.

`FORENSIC_AUDIT_2026-10-19.md` — end-to-end audit of the Live Room state
machine, audio paths, CI and deployment status. It records the fixes verified
in that pass (stage state, connection generation, CI credentials) and, just as
importantly, the blockers that prevent a release: GitHub Actions is stopped by
an account billing failure, the background-audio worker is not deployed, six
`master` migrations are pending in production, and audible audio has not been
verified on devices. It describes the audited branch
(`audit/production-readiness-20261018`, also pushed and preserved); see the
merge verification document for how its findings map onto `master` today.

---

## 1. Previous production reference documents (August 2026 snapshot)

These documents reflect the code as of **August 16, 2026** and are useful background only.
For current release readiness, use the 2026-11-10 audit above.

| Document | What it covers |
|---|---|
| `ENVIRONMENTS.md` | Dev/staging/prod separation, `--dart-define=APP_ENV`, per-service matrix, CLI/test policy |
| `PAYMENTS_PUSH_SETUP.md` | Stripe + Paystack setup, server-side coin pricing, the push pipeline, FCM/APNs secrets & config |
| `SECURITY_CHECKLIST.md` | Security posture — verified in code vs. to do |
| `PERFORMANCE_CHECKLIST.md` | Performance posture — verified in code vs. to do |
| `APP_STORE_CHECKLIST.md` | iOS release checklist (App Store submission items) |
| `PLAY_STORE_CHECKLIST.md` | Android release checklist (Play Console submission items) |

---

## 2. Historical sprint & audit reports (archive — do not treat as current)

These are **point-in-time records** of a sprint, an audit, or a release
candidate. They document *what was done when*; they were **not** updated by
later work, so code may have moved past them. Keep them for the record; do
not use them as a source of truth for what exists today.

| Document | Snapshot date | Records |
|---|---|---|
| `SPRINT1_AUTH_REPORT.md` | Aug 6 | Sprint 1 — auth & sessions |
| `SPRINT6_LIBRARY_REPORT.md` | Aug 6 | Sprint 6 — library |
| `SPRINT7_PROFILE_REPORT.md` | Aug 6 | Sprint 7 — profile |
| `SPRINT8_CREATOR_DASHBOARD_REPORT.md` | Aug 7 | Sprint 8 — creator dashboard |
| `SPRINT9_WALLET_REPORT.md` | Aug | Sprint 9 — wallet, gifts & monetization |
| `SPRINT10_SETTINGS_REPORT.md` | Aug | Sprint 10 — settings |
| `SPRINT11_NOTIFICATIONS_REPORT.md` | Aug | Sprint 11 — notifications platform |
| `SPRINT12_SEARCH_DISCOVERY_REPORT.md` | Aug | Sprint 12 — search & discovery |
| `SPRINT13_ADMIN_REPORT.md` | Aug | Sprint 13 — admin panel |
| `SPRINT13_PROFILE_POLISH_REPORT.md` | Aug | Sprint 13 — profile/listener/creator polish |
| `UI_POLISH_REPORT.md` | Aug | UI polish pass (Apple-Music-inspired) |
| `DATABASE_VERIFICATION_REPORT.md` | Aug 5 | DB schema verification at the time |
| `PRODUCTION_READINESS_REPORT.md` | Aug 5 | Production-readiness snapshot **before** the hardening & integration steps (payments, push, OAuth, env separation) — superseded by §1 docs |
| `RELEASE_NOTES.md` | Aug 5 | Release notes for `1.0.0-rc.1` snapshot — also superseded |

Root-level records (in `docs/`, not `docs/production/`):

| Document | Records |
|---|---|
| `docs/FORENSIC_AUDIT_2026-08-14.md` | Security/forensic audit of Aug 14 — kept for the record |
| `docs/BECOME_A_CREATOR_VERIFICATION.md` | Creator-verification flow verification |
| `docs/ROLE_GATING_VERIFICATION.md` | Role-gating verification |

---

## 3. Remaining deployment requirements (not yet done)

The code is complete for all of these — each item below is **dashboard /
credential / ops work** that needs your accounts. Details live in
`ENVIRONMENTS.md` and `PAYMENTS_PUSH_SETUP.md`.

### Credentials & secrets (per environment)
- [ ] Create **DEV** and **STAGING** Supabase projects; link the CLI to DEV
      for migrations/SQL tests (production already exists and is linked —
      see `ENVIRONMENTS.md` for the policy)
- [ ] Per-project secrets: `STRIPE_SECRET_KEY` + `STRIPE_WEBHOOK_SECRET` +
      premium price ids, `PAYSTACK_SECRET_KEY` (+ `PAYSTACK_FX_GHS`),
      `LIVEKIT_*`, `FCM_SERVER_KEY`, `APNS_KEY_ID` / `APNS_TEAM_ID` /
      `APNS_AUTH_KEY` (.p8 — never in Git) / `APNS_BUNDLE_ID`
- [ ] Deploy edge functions on each project: `stripe-checkout`,
      `mobile-money-checkout`, `push-notify`, `livekit-token`

### Firebase (FCM)
- [ ] Firebase project with Android app **`com.ecocast.ecocast`** →
      download `google-services.json` into `flutter/android/app/`
- [ ] `GoogleService-Info.plist` into `flutter/ios/Runner/`

### OAuth providers (Supabase dashboard)
- [ ] Enable **Google** (paste the **Web application** client id) and set the
      app-side redirect URLs here in Supabase — `io.ecocast.app://login-callback/`,
      `https://ecocast.vercel.app/#/auth/callback`, `http://localhost:*`
      (this is the `additional_redirect_urls` list, per `supabase/config.toml`)
- [ ] In **Google Cloud → Credentials → that Web client**, add the Supabase
      callback as an *Authorized redirect URI*:
      `https://rxhtbajuimtfnjbqhfji.supabase.co/auth/v1/callback`
      — plus the app origin (`https://ecocast.vercel.app`) under *Authorized
      JavaScript origins*. Google fails sign-in with `Error 400:
      redirect_uri_mismatch` until that exact URI is listed, and it never wants
      the app-side `/#/auth/callback` path. Push the Supabase-side settings with
      `supabase config push` (`SUPABASE_AUTH_EXTERNAL_GOOGLE_SECRET` in the
      environment), then retest "Continue with Google" on the deployed site.
- [ ] Enable **Apple** (Services ID, Team ID, Key ID, .p8 key)
- [ ] Google Cloud: Android OAuth client (release SHA-1/SHA-256), iOS OAuth
      client, Web OAuth client

### Apple Developer
- [ ] App ID `com.ecocast.ecocast` with **Push Notifications** + **Sign in
      with Apple** capabilities; APNs Auth Key; provisioning profiles

### Payment webhooks
- [ ] Stripe webhook → `.../functions/v1/stripe-checkout`
      (`checkout.session.completed`, `charge.refunded`)
- [ ] Paystack webhook → `.../functions/v1/mobile-money-checkout`
      (`charge.success`, `refund.processed`)

### Manual verification
- [ ] `flutter build ios` on a Mac (pbxproj/entitlements are code-complete;
      iOS signing cannot be verified on Windows)
- [ ] End-to-end purchase tests (Stripe + Paystack, including webhook replay
      and refund), push delivery on a real device, OAuth round trips
      (Android / iOS / Web)
