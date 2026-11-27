# EcoCast production-readiness audit

November 27, 2026. The baseline was production commit `b870466` (PR #110). Changes are on `codex/readiness-20261127`. Hosted database checks used the EcoCast project. Migration validation used transactions that rolled back. Payment handler tests used synthetic events and simulated HTTP services.

## Release decision

Hold payment sign-off until Stripe and Paystack sandbox purchases, delivery retries, and refunds have been reconciled with the wallet ledger. The source changes address known defects. Each release target still needs its own deployment and verification.

## Findings and fixes

| Area | Finding | Change and evidence |
| --- | --- | --- |
| Mobile-money checkout | The handler could interpret a foreign price as GHS. It started an external charge before durably recording its reference. | Restrict the Ghana channel at the server, use the wallet's active price offer, require a configured FX rate for USD fallback, and reserve the reference before calling Paystack. Handler tests cover the amount, currency, reference, and ledger failure. |
| Mobile-money settlement | Missing or zero amounts could pass the database check. A refund received before payment success could leave a pending purchase eligible for credit. The webhook missed Paystack's documented transaction-reference field. | Validate amount and currency, close a fully refunded pending purchase, handle the documented reference, and preserve the balance on partial refunds. Eleven isolated SQL checks covered amount validation, ordering, replay, final balances, and transaction counts. Partial refunds require operator reconciliation. |
| Stripe | Checkout returned to unregistered paths and its default hostname differed from the deployed app. Failed regional price lookups could fall back to USD. The handler used synchronous signature verification. | Return purchases to the wallet or profile route, use the same active offer as the wallet, and verify signed events with asynchronous Web Crypto. A locally signed test event passed through the handler. |
| Live rooms | Hosted logs contained required-column errors for room recording state and chat timestamps. Hosted definitions had drifted from the repository baseline. | Restore 14 baseline defaults across rooms, messages, members, presence, and reactions. Inserts into temporary copies of all five tables succeeded with the repaired defaults. |
| Profiles | The public stats function used an inner join to podcasts and omitted standalone episodes, their plays, and their likes. | Include published standalone episodes and aggregate over the same visible set. The migration recovered a missing published episode on a production-shaped read. Private listening time stayed hidden from the public result. |
| Database performance | Ten owner policies for listening history, search history, and notifications evaluated the session identity per row. | Evaluate the identity once per statement. An authenticated notification query plan used an InitPlan and an index-only scan. No throughput benchmark was performed. |
| RSS | A failed episode query returned a cacheable HTTP 200 with an empty feed. A failed show query exposed database error text. | Return HTTP 503 with `no-store` on either dependency error. A fixture with a playable episode checks RSS output, premium filtering, and HEAD behavior. The production public show returned valid RSS and had zero eligible free episodes. |
| Flutter and release tooling | Failed images kept scheduling animation frames. Tiny layouts could request a zero-pixel decode. The secondary web build tracked a moving Flutter channel. | Use a static failure state, clamp decode width, and align both Vercel build scripts with the CI Flutter version and the committed package lock. |
| Worker dependencies | The local worker environment had four OSV entries for pip 26.1.1. | Pin pip 26.3 in the worker image build. The deployed image's pip version was not inspected. |

## Production and dependency observations

### Executed release checks

| Check | Result |
| --- | --- |
| Flutter | Static analysis passed. All 298 existing tests passed, and the new image-fallback regression passed independently. |
| Build artifacts | Flutter 3.47.6 built the production-configured JavaScript release and an arm64 Android debug APK. The JS bundle was 6,466,058 bytes before transfer compression. The debug APK was 156,547,879 bytes. The web build's Wasm dry run passed. Dedicated Wasm release execution, iOS and Windows release builds, and store-signed Android execution remain unverified. |
| Repository release configuration | Both Vercel build scripts pin Flutter 3.47.2. GitHub reported successful Vercel statuses for all three projects on code commit `8e54bba`. [Draft PR #111](https://github.com/Gogovai/EcoCast/pull/111) |
| Edge Functions and Node | All nine Edge Functions passed Deno type-checking. All eleven mirrored function files matched. Ten Deno request scenarios passed with simulated providers. All twelve Node route, push, and dispatch tests passed. |
| Worker | A clean Python 3.14 environment installed the worker requirements with pip 26.3. All seventeen worker tests and dependency consistency checks passed. OSV reported zero findings for those 73 installed packages. The production container targets Python 3.12 and was not rebuilt here. |
| Database migrations | All four proposed migrations executed in rolled-back validation against the hosted schema. Financial and live-room fixture writes used temporary tables. Of the eight repository pgTAP suites, four catalog suites executed. The other four received assertion-count checks only. |
| Android compatibility | The debug build warned that Firebase, WebRTC, LiveKit and recording plugins still apply the Kotlin Gradle Plugin. Recheck their built-in Kotlin support before upgrading Flutter. |

- All 107 public-schema tables had RLS enabled. PostgreSQL reported zero invalid indexes and zero unvalidated public-schema constraints. Four hosted catalog suites passed 49 assertions covering grants, private premium storage, and helper functions. The Supabase health advisor returned no findings.
- The security advisor flagged 19 anonymous-callable and 118 authenticated-callable security-definer functions, the `pg_net` extension in `public`, and disabled leaked-password protection. Some functions intentionally serve discovery or gated user operations. The audit did not establish the safety of every function. [Anonymous-callable functions](https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable) · [Authenticated-callable functions](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable) · [Extension placement](https://supabase.com/docs/guides/database/database-linter?lint=0014_extension_in_public) · [Password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection)
- Before these migrations, Supabase reported 147 per-row auth checks, 115 overlapping-policy findings, and 99 indexes without observed usage. The ten optimized policies are included in the first count. Index removal requires a representative observation window. [Auth policy plans](https://supabase.com/docs/guides/database/database-linter?lint=0003_auth_rls_initplan) · [Overlapping policies](https://supabase.com/docs/guides/database/database-linter?lint=0006_multiple_permissive_policies) · [Index usage](https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index)
- Three historical migration versions exist only in the repository ledger comparison: `20260803000000`, `20261105203000`, and `20261106120000`. These represent the baseline and later parity scripts. The inviter index and private premium bucket already exist in production. A blind migration replay could affect a live installation.
- The background-music endpoint logged one HTTP 503 on version 26. Version 29 had 15 HTTP 200 and three HTTP 403 responses in the reviewed 24-hour window. This audit did not run a fresh two-device audio session.
- The repository contains an unregistered embeddable-player prototype. Its iframe uses `ecocast.app/embed` without a content identifier. A published, playable external embed remains incomplete.
- The root npm lock had zero npm advisories. An OSV batch lookup of 218 hosted Dart dependencies and 74 packages in the original local Python environment returned only the pip findings. This covers reported vulnerabilities at the time of the lookup.
- GitHub Actions reported a billing or spending-limit block before jobs started on the baseline. [CI run](https://github.com/Gogovai/EcoCast/actions/runs/45855197433)

## Coverage limits

Chrome testing on the deployed baseline covered the protected admin redirect, login and password-reset screens at 390 × 844 and 1280 × 720. All six route-and-size combinations rendered their expected text without horizontal document overflow or uncaught page exceptions. Signed-in administrative actions, Google consent branding, real payment settlement, physical devices, push delivery, store signing, and sustained live-room load require separate end-to-end verification. The Docker-backed fresh Supabase migration replay and full eight-suite pgTAP run could not run on this host. All eight suite assertion counts matched their plans.
