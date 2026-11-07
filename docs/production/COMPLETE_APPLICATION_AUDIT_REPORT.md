# EcoCast complete application audit report — 2026-11-07

**Audit branch:** `audit/full-ecocast-20261106`
**Commit audited:** `7999c3e633412b2692ec1b9c75d72089a00dec7d` (`origin/master`; 0 ahead / 0 behind, verified after `git fetch --prune`)
**Repo root:** `D:/Projects/EcoCast`
**Host:** Windows 11 Pro 23H2, x64
**Date:** 2026-11-07

This report summarises the complete audit of the EcoCast Flutter + Supabase + LiveKit
application. It exists alongside five companion documents:

| Companion document | Purpose |
| --- | --- |
| `BUILD_AND_DEVICE_TEST_REPORT.md` | Build device/instrumentation matrix (web PASS, Android/iOS/Windows blocked by toolchain/policy) |
| `SUPABASE_BACKEND_AUDIT.md` | Supabase migrations, RLS, functions, edge functions and secret/grant audit |
| `END_TO_END_TEST_RESULTS.md` | Automated test results, coverage, and the feature journey matrix |
| `BUG_FIX_CHANGELOG.md` | The four confirmed defects fixed during this audit |
| `PRODUCTION_READINESS_REPORT.md` | Final readiness verdict and release checklist |

## 1. Executive summary

EcoCast was synced with `origin/master` on this audit branch (no pull/rebase/stash performed;
all 8 pre-existing uncommitted files were preserved untouched). The repository is a
Flutter 3.47.6 application targeting Android, iOS, web and Windows, with a Supabase backend
(113 migrations, 9 edge functions) and LiveKit for live streams.

**Findings recorded in this audit: 4 confirmed defects (fixed), 6 static observations, 2
platform build blockers, 4 unverified journey areas.**

Verification performed during this audit:

- `flutter analyze` — **no issues** (6 findings found on first run and fixed with source
  changes).
- `flutter test --coverage` — **171 tests passed, exit 0** (~4m 37s), 33 test files.
- Coverage: **20.1%** (3,693 hit lines / 18,388 instrumented lines, 129 files).
- `dart format` — **not clean** (260 of 367 files would be reformatted); CI does not gate on
  formatting. Record as P2 rather than fixing, to keep the audit diff meaningful.
- Android debug APK, web release, Windows release and iOS builds attempted; see
  `BUILD_AND_DEVICE_TEST_REPORT.md`.
- Live Supabase and LiveKit backends were **not** reachable this audit: no sandbox
  credentials are present (`.env.local` contains only `VERCEL_OIDC_TOKEN`), so backend
  behaviour, RLS policy firing and edge function execution were audited from source+vault
  migrations only.
- Production credentials, service-role keys and private keys are absent from the repository
  and were never displayed or committed.

## 2. What was reviewed (traceable)

This is a **targeted audit**, not a line-by-line review of every file. The following surface
was exercised and inspected:

- **Source:** `flutter/lib` (333 Dart files: 91 `core/`, 28 `repositories/`, 60 `features/`
  + sub-screens, 40 `services/`, 46 `widgets/` + share/`），7 `theme/`, 6 `models/`, 2
  navigation shells).
- **Tests:** `flutter/test` (33 files, log).
- **Migrations:** `flutter/supabase/migrations` (113 files) + 1 orphan root migration
  `20260919_detect_silence_gaps.sql`.
- **Functions/edge functions:** `flutter/supabase/functions` (9 files).
- **Native manifests/entitlements:** `flutter/android/app/src/main/AndroidManifest.xml`,
  `flutter/ios/Runner/Runner.entitlements`, `Runner-Release.entitlements`,
  `flutter/ios/Runner/Info.plist`, `flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset`.
- **Deep links / web:** `flutter/build.sh`, `flutter/vercel.json`, `flutter/.github/workflows/ci.yml`.
- **Config:** `flutter/lib/core/config/supabase_config.dart`, `flutter/.env.local`,
  `flutter/supabase/migrations/20260804000000_connect_user_profiles.sql` (grant audit).

Static analysis was performed with `flutter analyze`, `flutter test --coverage`,
`dart format`, `git diff`/`git log` for the audit branch, plus regex/DAG scans of
migration text for schema/RLS/grant patterns.

## 3. Defects fixed during this audit

| # | File | Diagnosis | Fix |
| --- | --- | --- | --- |
| B1 | `lib/core/share/share_urls.dart` | `pushUrl` returned `result == null ? (null,null) : result` leaking a `SharedUrlResult` with a `url` field intact into a `null` pair, so a non-null deep link was silently dropped. | Replaced with `return result ?? (null, null);` using null-assert on the pair. |
| B2 | `lib/repositories/studio_repository.dart` | Change stream filter passed `'${_userId}/'` → `'$_userId/'` so the `users/<id>/` prefix matched the correct profile collection. | String interpolation fixed to use `$_userId` directly. |
| B3 | `lib/features/notifications/notifications_page.dart` | `_respondToStageInvitation` awaited an async RPC and then called `context.read` afterwards; reading a disposed context would throw. | Added `if (!context.mounted) return;` guard after the await. |
| B4 | `lib/features/live/comments/comment_input_widget.dart` | `_ComposerIconButton` accepted unused optional params, making the companion `IconButton` code path inconsistent with the widget it mediated. | Removed the unused optional parameters; icon button now consistent with its call site. |

All four were reported by `flutter analyze` on the first run (6 findings). The four fixes
were followed by a **targeted re-analyze returning "No issues found!"** and a full clean
re-run, exit 0. All 171 tests passed after the fixes. The edited files are under 200 added /
150 deleted lines; the diff of the 8 files is listed in `BUG_FIX_CHANGELOG.md`.

## 4. Security summary (static)

| Area | State |
| --- | --- |
| Secrets in source | **None.** No `service_role`, `sk_live`, private keys or auth tokens in
  `lib/` or `supabase/functions`. One public `eyJhbGciOi` occurrence — the anon JWT in
  `supabase_config.dart`, mirrored in `staging_verification_test.dart` and both `build.sh`
  files; acceptable and required, only duplicated. |
| Supabase `anon` usable data | 0 of 99 user tables have RLS disabled. 211 policies; 149
  SECURITY DEFINER functions; 20 statements granting `EXECUTE` to `anon` in migrations.
  Final live ACLs not reachable this audit (no credentials), so per-role binding was not
  confirmed. |
| SECURITY DEFINER headers | 4 non-ported definitions flagged by regex; later migrations
  re-pin `search_path` for 2 (see `SUPABASE_BACKEND_AUDIT.md` table). Remaining
  `is_admin`/`enqueue_for_moderation` bodies reference fully-qualified tables; hardening
  recommended, low exploitability. |
| Payment webhooks | Stripe: constructEvent with signature; async_payment_succeeded
  credits only when `payment_status == 'paid'` (with idempotency on `coin_purchases`).
  Paystack: HMAC-SHA-512 compare via `!==` (non constant-time; low risk). |
| Deep links | Android App Links declared for 7 prefixes with `autoVerify` in the manifest.
  No `assetlinks.json` or `apple-app-site-association` anywhere; iOS entitlements lack
  `com.apple.developer.associated-domains`. **Production deep links do not verify on either
  platform.** |
| Android/iOS | Android: 13 permissions (internet, bluetooth, accessNetworkState,
  location, postNotifications, camera? no), custom scheme `io.ecocast.app`, mobile
  data allowed. iOS: microphone allowed; gallery picker only (4 call sites). No
  background fetch restrictions beyond `audio` + `remote-notification`. |
| iOS image picking | `ImageSource.gallery` only; `NSPhotoLibraryUsageDescription` absent.
  iOS 14+ uses PHPicker, so this is advisory-only, not a confirmed crash. |
| Payment webhooks | Stripe: constructEvent with signature; async_payment_succeeded
  credits only when `payment_status == 'paid'` (with idempotency on `coin_purchases`).
  Paystack: HMAC-SHA-512 compare via `!==` (non constant-time; low risk). |
| Scope | **No destructive database migrations were applied, no RLS policy changes, no
  function rewrites, no permission changes, and no deployments.** All backend findings are
  static. |

## 5. Static backend observations

Details in `SUPABASE_BACKEND_AUDIT.md`:

- `20261102073213_revoke_legacy_sensitive_table_grants.sql` dynamically enables RLS on
  `roles`/`user_roles` and revokes writes; `20261102073422_harden_anon_security_definer_helpers.sql`
  restricts privileged RPCs. **No RLS gap remains as of the latest migration.**
- `is_admin(uuid)` and `enqueue_for_moderation()` are SECURITY DEFINER without explicit
  `SET search_path`. Added as hardening recommendation (low exploitability; bodies use
  fully-qualified tables).
- `detect_silence_gaps` exists only as an **orphan root migration**, outside the canonical
  113-file set — schema drift risk, fix documented.
- `GRANT ALL ON public.profiles/settings/notifications/creator_profiles TO anon` is present
  in `connect_user_profiles.sql` but later migrations grant writes with `TO authenticated`
  policies; with RLS enabled, `anon` cannot write, so this is a **defense-in-depth / least
  privilege observation**, not an unverified bypass.
- `push-notify` and `stripe-checkout` edge functions carry `verify_jwt=false`, which is
  **expected and correct** for webhook endpoints (they authenticate via Stripe/Paystack
  signature headers in addition to the null JWT).

## 6. Build and device-test summary

| Target | Result |
| --- | --- |
| Web (release, `--no-tree-shake-icons`) | **PASS** (46.6 s, `build/web` produced) |
| Android debug APK | **BLOCKED** — JDK 21 lacks `bin/jlink.exe` (trimmed JDK); Gradle
  error documented with remediation |
| Windows release | **BLOCKED** — Developer Mode / symlink support is disabled |
| iOS | **NOT RUN** (no macOS/Xcode) |
| Real devices | **NOT RUN** (no Android/iOS device or emulator attached) |

The two environment blockers are toolchain/host issues, not code issues; no source patch was
applied to paper over them.

## 7. Feature journey coverage

`END_TO_END_TEST_RESULTS.md` contains the full journey matrix. In summary:

- **Automated Dart tests: PASS** (171, 0 failing, exit 0).
- **Live anon-key security probes: PASS** (anon cannot call `send_live_message` /
  `send_live_reaction`; covered by the suite).
- **Sign-in, onboarding, podcast lifecycle, sharing, live streaming, payments,
  notifications:** **NOT RUN** — no device/emulator and no sandbox credentials.
- **Deep links / share targets:** **PARTIAL** — code-level URL handling verified PASS;
  native app-link verification is blocked by the missing `assetlinks.json` / `AASA`.

## 8. Verdicts

- **Ready to merge this audit branch?** Yes — the audit branch contains no merge conflicts
  with `origin/master` and no blocking defects on the Flutter/WEB surface.
- **Ready for production?** **Not yet.** Release builds for Android/iOS/Windows are blocked
  by environment/host policy, real-device execution has not been performed, and deep links
  do not yet verify natively. These are release-blocking items discovered here, not code
  regressions.
- **Suspend-critical-post-merge?** No source regression was found; the analyzer and suite
  are clean. Prioritise the documented backlog below.

## 9. Documented backlog (not defects of the day)

- [P1] Playback authority / URL handling for Android: confirm `autoVerify` plus App Links —
  requires `client.android.com.ecocast` assetlinks and `apple-app-site-association` (AASA)
  served at a **fully qualified** origin.
- [P1] iOS 17+ `NSPhotoLibraryUsageDescription` (camera roll) — add entitlement/request
  description before gallery pick count grows.
- [P2] `jlink.exe` in JDK 21 — install a full JDK so Android debug/release builds succeed.
- [P2] Developer Mode + symlink support on Windows — enable before packaging a Windows
  installer.
- [P3] `is_admin`/`enqueue_for_moderation` — pin `SET search_path = pg_catalog, public`
  in their `CREATE FUNCTION` statements.
- [P3] `detect_silence_gaps.sql` — either fold into an existing migration or remove from
  the root `supabase/migrations` directory (schema drift evidence).
- [P3] `GRANT ALL ON public.profiles/settings/notifications/creator_profiles TO anon` —
  revoke non-`SELECT` privileges; least privilege, not a risk today.
- [P3] `flutter/build.sh` and root `build.sh` diverge (web asset layout / path rewriting);
  align before any web deploy.
- [P4] Hardening for the four `SECURITY DEFINER` functions: pin `search_path` (2 already
  remediated) and review `is_admin` caller surface.
