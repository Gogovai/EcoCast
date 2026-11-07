# EcoCast end-to-end test results — 2026-11-07

**Commit:** `7999c3e633412b2692ec1b9c75d72089a00dec7d` (`audit/full-ecocast-20261106`)
**Host:** Windows 11; Flutter 3.47.6 / Dart 3.13.5
**Command:** `flutter test --coverage` (exit code recorded; not piped through anything that could mask it)

## Results

| Check | Result |
| --- | --- |
| `flutter test --coverage` | **PASS** — 171 tests passed, 0 failures, 0 skipped, exit 0 |
| Test files | 33 |
| Duration | ~4m 37s |
| Coverage (instrumented/hit) | 18,388 lines instrumented, 3,693 hit = **20.1%** |
| Files in coverage report | 129 (`lcov.info`) |
| `integration_test/` | none present in the repo |

## Automated suite

- All 171 tests pass **after** the four confirmed fixes (B1–B4), and the full re-run was
  executed **after** those fixes were in place — not before.
- The suite includes a live-anon-key security probe (`staging_verification_test.dart`):
  asserts `anon` **cannot** call `send_live_message` / `send_live_reaction`. That assertion
  passed in the same run as the rest.

## Feature journey matrix

| Journey | Status | Notes |
| --- | --- | --- |
| App start + deep-link route (native) | **NOT RUN** | No device/emulator; code-level route config reviewed |
| Sign-in / sign-up / OAuth | **NOT RUN** | No provider sandbox keys or backend credentials |
| Password reset / email link | **NOT RUN** | Same |
| Onboarding / profile setup | **NOT RUN** | Widget tests exist but no UI-surveyed flow |
| Podcast lifecycle (create, edit, publish, moderation) | **NOT RUN** | DB logic covered by unit tests |
| Audio upload + playback | **NOT RUN** | Server-side mutation/verification only statically audited |
| Sharing (`shareUrlForEpisode`/`shareUrlForPodcast`) | **PASS** | Unit tests `share_destination_icons_test.dart` + share_urls specs; see B1 fix |
| Deep links / App Links (Android) | **PARTIAL** | Manifest declares `autoVerify` + 7 prefixes; native verification blocked (no `assetlinks.json`) |
| Live streams (join, comment, room settings, background audio) | **NOT RUN** | LiveKit sandbox unreachable without credentials |
| Live comments | **NOT RUN** | Unit tests pass (composer/kb tests) |
| Payments (Stripe + Paystack sandbox) | **NOT RUN** | No sandbox keys; payment functions statically audited |
| Push notifications / Local Notifications | **NOT RUN** | Code reviewed statically |
| Wallet / coins / subscriptions | **NOT RUN** | DB grants + webhook verification audited |
| Push notification delivery to a device | **NOT RUN** | No FCM/APNs sandbox keys |
| Crashlytics / analytics presence | PASS (static) | Initialized in `main`; no payload tests |

## Verdict on coverage

20.1% line coverage is **insufficient for release gating** (the same number was recorded on
the previous audit). What it does establish: every automated test in the tree passes, and
the security probes for anonymous LiveKit message endpoints pass. It does **not** replace
real-device or sandbox-journey testing, which was not possible here.

## Interpretation note

Automated status was **never** labelled as a pass for anything it did not execute. The only
operational claims in this report are: (a) the analyzer and suite exit 0, (b) the four
source fixes are validated by that same clean run, and (c) the anon-probe assertions pass.
All device/framework journeys are explicitly `NOT RUN`.
