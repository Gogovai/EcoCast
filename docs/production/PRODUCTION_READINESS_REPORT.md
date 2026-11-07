# EcoCast production readiness report — 2026-11-07

**Audit branch:** `audit/full-ecocast-20261106` (commit `7999c3e`, 0 ahead/0 behind `origin/master`)
**Host:** Windows 11 Pro 23H2, x64

This report supersedes the 2026-08-16 `PRODUCTION_READINESS_REPORT.md` (previous audit, run on a
never-connected host). It records the 2026-11-07 state only; the older document is kept in git
history and may be discarded by the owner.

## 1. Verdict

| Dimension | Verdict |
| --- | --- |
| Flutter analyzer / tests | **READY** — clean analyzer, 171/171 tests pass, 20.1% coverage |
| Web release build | **READY** — `flutter build web --release --no-tree-shake-icons` succeeds |
| Android / iOS / Windows | **NOT READY** — toolchain/host blockers (see §3), no signed artifacts |
| Real-device execution | **NOT READY** — no attached device/emulator and no sandbox credentials |
| Production deep links / sharing | **NOT READY** — native app-link verification is unconfigured (see §5) |
| Backend vault | **SOURCE READY** — migrations reflect the last audited state, but the live vault was never reached this session (no credentials) |

**Overall: the application surface this audit exercised is clean; the platform package,
on-device journeys and production deep links are not ready for store launch. Release is
blocked on environment/host work and the documented checklist below, not on source defects.**

## 2. Checklist status

| Item | Status |
| --- | --- |
| `flutter analyze` | PASS — 0 issues (6 findings on day 1; all fixed with source, verified clean) |
| `flutter test --coverage` | PASS — 171 tests, exit 0, 20.1% coverage |
| `flutter build web --release` | PASS |
| `flutter build apk --debug` | BLOCKED — JDK 21 lacks `jlink.exe` |
| `flutter build windows --release` | BLOCKED — Developer Mode / symlink support |
| iOS simulator/device | NOT RUN — no macOS |
| Real devices | NOT RUN — no Android/iOS device or emulator |
| Live backend reachability | **BLOCKED — no credentials** (see §4) |
| Anonymous LiveKit probes | PASS — covered by the test suite |
| Deep links (Android App Links / iOS) | PARTIAL — manifest declares App Links; native verification files missing |
| Secrets scanning | PASS — no `service_role`/`sk_live`/private keys; anon JWT only |

## 3. Platform readiness

### 3.1 Android
- **Resolvable before launch:** install a full (non-trimmed) Temurin JDK 21 and set it via
  `flutter config --jdk-dir` so the Gradle `JdkImageTransform` has `jlink.exe`; then
  `flutter build apk --debug` and `--release`.
- Release signing: build config only assigns `signingConfigs.release` with owner keystore;
  no silent debug-key fallback. Owner must supply a keystore before a signed release can be
  produced.

### 3.2 Windows
- Enable Developer Mode (`start ms-settings:developers`) or package on a symlink-enabled
  image. No source change required.

### 3.3 iOS
- Not possible on this host; requires macOS + Xcode. Required entitlements are present
  (`aps-environment`); the app does not request photo library access in `Info.plist`
  (gallery picks use PHPicker on iOS 14+, so advisory only).

## 4. Backend readiness

- Migrations in `flutter/supabase/migrations` (113 files) are the source of record:
  no RLS gaps, privileges granted per policy, webhook webhooks verify signatures at the
  package level, `verify_jwt=false` on `push-notify`/`stripe-checkout` is correct for their
  role.
- The live vault (`rxhtbajuimtfnjbqhfji`) was **not reachable** this session — no sandbox
  credentials exist in the repo. A backstop reconciliation against the live project is
  required before any production deployment.

## 5. Deep-link readiness (documented, not a code defect of this audit)

- Android: `android:autoVerify` declared on the launcher activity; the manifest lists the
  `ecocast.vercel.app` path prefixes. **Missing:** `assetlinks.json` at the origin root.
  Requires the release keystore's SHA-256 fingerprint (owner-side; not available here).
- iOS: entitlements lack `com.apple.developer.associated-domains`; the app's Info.plist
  has no `AppleTeams` / associated domains entry, and the web `/.well-known/apple-app-site-association`
  rewrite would serve `index.html` on the Vercel deploy (root `vercel.json` rewrites
  `/(.*)` → `/index.html`).
- **Remediation:** create `assetlinks.json` from the release keystore SHA-256 and the
  team file `apple-app-site-association` with `applinks: ecocast.vercel.app` active;
  add the associated-domains entitlement; verify with a cold-start link on a real device.
  Until then, native link verification is unavailable and deep links fall back to the app
  (no crash, no data exposure).

## 6. Recommendation

- Merge this audit branch only after the §3 environment blockers and §5 deep-link files are
  addressed; the Flutter surface itself is clean and ready.
- Do not deploy the web app to production with `verify_jwt` unset on any new webhook until
  signature verification is re-audited on the live vault.
- Add an integration-test tier (`integration_test/`) once a device/emulator is available —
  currently the tree has 0 integration tests and ~20% coverage.
