# EcoCast cloud web QA — 9 November 2026

Branch: `fix/general-audit-security-release-20261109`, based on `f0580d79f7337c4d19fc6b993f1fed72d5ab9adf` plus the repairs committed with this report. PR: [#84](https://github.com/Gogovai/EcoCast/pull/84). This validates the local source and release artifact; the matched frontend/finalizer release remains pending.

Toolchain: Flutter **3.47.6**, Dart **3.13.5**, Deno **2.9.6**, Chromium **156.0.8078.79**. Dependencies were resolved with `flutter pub get`; the generated lockfile adds the required crop/image dependencies without a general dependency upgrade.

## Automated results

| Check | Result |
| --- | --- |
| `flutter analyze --no-pub` | PASS — no issues |
| Complete `flutter test --no-pub --reporter expanded` | PASS — **242 tests** |
| Production web release build | PASS |
| Both recording-finalizer entry points: Deno typecheck | PASS |
| Finalizer recovery behavior | PASS — **5 tests** |
| Web notification worker behavior | PASS — **8 tests** |
| JavaScript syntax: notification worker and link-association generator | PASS |
| LiveKit Python worker with pinned requirements | PASS — **13 tests** |
| Canonical/Flutter-mirrored finalizer entry point and recovery helper | Byte-identical |
| `git diff --check` | PASS |

Final build command:

```sh
flutter build web --release --no-pub --no-wasm-dry-run --no-tree-shake-icons --dart-define=APP_ENV=production
```

An earlier release build also passed the default Wasm dry run. The final JavaScript artifact has SHA-256:

```text
76b62c775afa309ed94fda633034bc7d1ffae54ae024a6d415a7aedc20b8047f
```

The repeatable Windows worktree script is `scripts/verify_audit_repairs.ps1`. It now checks both source mirrors, pinned Deno recovery checks and web push behavior before Flutter QA.

## Repairs validated

- Legacy recording preparation copies into private Storage before a conditional episode update. Concurrent publication or a lost response preserves both objects. The access policy permits copy, whereas the previous cross-bucket move required an unavailable UPDATE grant.
- Publication attempts use fresh public destinations and preserve audio after ambiguous responses. Retained objects need coordinated cleanup; matching file sizes are no longer treated as proof of identical content.
- Finalizer recovery recognizes both historical public-URL GUIDs and private-locator GUIDs, scopes lookups to the owner, and stops on lookup errors or duplicate matches.
- FCM-wrapped click data retains its destination, one listener owns each click, and data-only notification display promises keep the worker alive.
- Direct login, registration and verification Back actions have safe destinations when no navigation stack exists. Forgot-password return actions share guarded navigation. Six widget regressions cover direct links and an existing navigation stack; four failed against the old code.

## Browser evidence

Final Chromium recheck **passes on the artifact hash above**: direct login/registration Back returns to welcome; forgot-password header/footer return to login; verification Back returns to registration; pushed-login Back preserves the existing stack; empty login is rejected; and welcome/login work at 390px width. There are zero uncaught browser exceptions or unexpected console/HTTP failures. The initial release smoke also passed ten clean-route guard/refresh cases and exposed the direct-login Back error repaired above.

The isolated browser permits read requests and blocks remote writes, including Firebase installation/analytics registration. It uses the supplied environment CA trust; global certificate checks are enabled. No real account actions, emails, uploads or recordings are submitted by this harness.

Signed-in verification is blocked: the user reported Desktop unavailable, and environment `ccarenv_b64_Y2NhcmVudl82MzI2MTNlOGE2ODg4MTkxYTUyODJmYzA0ODFjNDdhNQ` reports remote desktop enabled with state unknown. Desktop JavaScript/control and viewer-opening tools are absent.

## Live backend checks and limits

Read-only Supabase checks confirmed the EcoCast project is healthy, all six November 9 migrations remain applied, and `audit_privacy_regression_test.sql` passes inside a read-only transaction. Live function versions remain RSS **18**, background audio **21**, recording finalizer **28**, and room recording **27**. No production mutation or deployment was performed for this QA continuation.

Security advisors returned **139 warnings**, with no ERROR findings: [extension placement](https://supabase.com/docs/guides/database/database-linter?lint=0014_extension_in_public) (1), [anonymous-callable SECURITY DEFINER](https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable) (19), [authenticated-callable SECURITY DEFINER](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable) (118), and [disabled leaked-password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection) (1). Callable functions require individual authorization review; these counts alone do not establish a vulnerability.

Release still needs real signup/reset/OAuth/session restoration, signed-in creator workflows, FCM delivery, separate LiveKit host/listener playback, private Egress writes, and paired frontend/finalizer verification. Hosting access/rate limits remain unresolved. Licensed audiobook media remains unavailable.

**One historic public draft remains exposed.** Opening the updated editor creates a private review copy and preserves the original. It does not revoke the old URL. Server-coordinated reference checks, cleanup and public-URL revocation verification remain necessary; failed publish attempts may also leave unused public copies. See the [current release checklist](WEB_FIRST_REPAIR_STATUS_2026-11-09.md).
