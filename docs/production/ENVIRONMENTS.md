# EcoCast — Environment Separation

The app must never silently run development against production. The active
environment is selected **explicitly at build time** and each environment maps
to its own service tenants.

## Target architecture

```
EcoCast
│
├── Development
│     ├── Supabase DEV        (separate project)
│     ├── Stripe TEST
│     ├── Paystack TEST
│     └── LiveKit DEV
│
├── Staging
│     ├── Supabase STAGING    (separate project)
│     ├── Stripe TEST
│     ├── Paystack TEST
│     └── LiveKit STAGING
│
└── Production
      ├── Supabase PROD       (rxhtbajuimtfnjbqhfji — the current live project)
      ├── Stripe LIVE
      ├── Paystack LIVE
      └── LiveKit PROD
```

## Flutter — selecting the environment

The environment comes from `--dart-define=APP_ENV` (`lib/core/config/app_environment.dart`):

| Env | Build command |
|---|---|
| Development (default) | `flutter run` — placeholders, demo mode, no real backend |
| Development (real DEV project) | `flutter run --dart-define=APP_ENV=development --dart-define=SUPABASE_URL=https://<dev-ref>.supabase.co --dart-define=SUPABASE_ANON_KEY=<dev-anon>` |
| Staging | `flutter build apk --dart-define=APP_ENV=staging --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...` |
| Production | `flutter build apk --dart-define=APP_ENV=production --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...` |

Rules enforced in code (`lib/core/config/supabase_config.dart`):

- **No silent production default.** Missing/unknown `APP_ENV` → `development`
  with placeholder credentials (demo mode). Production requires an explicit
  `APP_ENV=production`.
- **Dev/staging can never connect to production.** If a non-production build
  resolves to the production project URL, `SupabaseConfig.isConfigured` is
  `false` (demo mode) and a loud warning is printed at startup:
  `EcoCast config: APP_ENV is "development" but SUPABASE_URL points at the
  production project. Refusing to connect…`

## Per-service matrix

| Service | Development | Staging | Production | Where configured |
|---|---|---|---|---|
| Supabase | DEV project | STAGING project | `rxhtbajuimtfnjbqhfji` | Flutter `APP_ENV` + `SUPABASE_URL/ANON_KEY` defines |
| Stripe | TEST keys | TEST keys | LIVE keys | Per-project secrets: `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `STRIPE_PRICE_*` (set via `supabase secrets set` on that project) |
| Paystack | TEST keys | TEST keys | LIVE keys | Per-project secrets: `PAYSTACK_SECRET_KEY`, `PAYSTACK_WEBHOOK_SECRET` |
| LiveKit | DEV project | STAGING project | PROD project | Per-project secrets: `LIVEKIT_URL`, `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET` — the `livekit-token` edge function returns the URL, so clients don't hardcode it |
| FCM | DEV Firebase app | STAGING Firebase app | PROD Firebase app | Per-project secret `FCM_SERVER_KEY` + the app's `google-services.json` per build flavor |
| APNs | Sandbox (APNS_SANDBOX=true) | Sandbox | Production | Per-project secrets `APNS_KEY_ID/TEAM_ID/AUTH_KEY/BUNDLE_ID`, `APNS_SANDBOX` |
| Google/Apple OAuth | Dev OAuth clients | Staging clients | Production clients | Supabase dashboard per project + Google Cloud / Apple Developer portals |

Payments, push, and LiveKit are all server-side on the Supabase project the app
talks to — separating Supabase environments inherently separates every service
that hangs off it, because each project holds its own secrets.

## Migrations & testing policy (important)

⚠️ **The Step 1 `send_gift` pgTAP tests and all `supabase db push` runs in the
earlier sessions executed against the LINKED project — which is production
(`rxhtbajuimtfnjbqhfji`).** That must not happen again.

- The Supabase CLI's "linked project" is per-machine state (`supabase/link`).
  The migration files in this repo are authoritative; where they get applied is
  a decision made per environment.
- **Development/integration testing:** link the CLI to the **DEV** Supabase
  project and run migrations + SQL tests there:
  ```bash
  cd flutter/supabase
  supabase link --project-ref <dev-project-ref>
  supabase db push            # applies pending migrations to DEV
  supabase db test --linked   # or: supabase db query --linked --file ../tests/send_gift_test.sql
  ```
- **Production:** push only after review and only to the production project:
  ```bash
  supabase link --project-ref rxhtbajuimtfnjbqhfji
  supabase db push --dry-run   # always review the diff first
  ```
- Before any destructive/wide operation, verify which project the CLI is
  linked to: `supabase projects list` and `supabase db query --linked
  "select current_database(), current_user;"`.

## Guardrails summary

1. Flutter: `APP_ENV` defaults to development; production is explicit only.
2. Flutter: non-production builds refuse the production project URL.
3. CLI: link to DEV for tests; verify the ref before pushing to production.
4. Secrets live in each project's secret store (edge-function env), never in
   the repo.
