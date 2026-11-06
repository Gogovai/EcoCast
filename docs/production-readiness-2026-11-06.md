# EcoCast production readiness — live verification tracker
Updated: 2026-11-06. Repository: Gogovai/EcoCast, branch master.

**Rule:** FIXED means code/database repaired, VERIFIED means a relevant test actually passed. A deployed Edge Function, visible UI, green preview, or merge is NOT an end-to-end feature test. No priority below is fully verified.

## 1. Premium audio and secure playback — FIXED IN CODE; END-TO-END BLOCKED
- Finding/root cause: public `audio` bucket and direct public URLs cannot protect premium episodes; earlier mitigation disabled premium publishing.
- Files changed: `flutter/lib/repositories/episode_upload_repository.dart`, `flutter/lib/features/player/player_provider.dart` (PR #57, merged); production SQL migrations `create_private_premium_audio_storage`, `enforce_private_premium_audio_and_subscriber_storage_access`, and `require_unexpired_premium_subscription_period`.
- Repairs: premium uploads go to private `premium-audio` and store `premium-audio/<creator>/<object>` references; player signs references through the signed-in client's storage RLS; unauthorized queue entries are skipped; switching premium/free requires re-upload; DB CHECK forbids public premium media; subscriber SELECT policy requires a matching published premium episode and `has_active_premium()`; active/trialing subscriptions with a null expiry are now denied instead of being treated as indefinitely active; creator ownership policies retained.
- Tests: SQL verified bucket `public=false`, policy installed, constraint validated, 0 premium episodes; role `authenticated` without JWT returned `has_active_premium()=false` and 0 visible private objects.
- Remaining: 0 production subscriptions and 0 episodes prevent subscriber playback verification; test real paid, expired, revoked, unauthorized, creator and free users; signed links remain valid until their 3600-second TTL (not instantaneous revocation); implement renewal/revalidation for long-running playback; Flutter compilation not run.

## 2. Live audio — INVESTIGATING / NOT VERIFIED
- Finding: `livekit-token` and `livekit-sync-participant-role` Edge Functions are ACTIVE with JWT verification; this is deployment status, not proof of bidirectional audio.
- Files changed in this work: none.
- Tests: inspected production function inventory; no multi-device LiveKit session performed.
- Remaining: real host/listener/speaker room test, microphone and routing, join/leave, counts, reconnection, removal, permissions, room closure; LiveKit worker and device access.

## 3. Live recording — INVESTIGATING / NOT VERIFIED
- Finding: `livekit-room-recording` and `finalize-live-recording` Edge Functions are ACTIVE. Source includes room host checks, StartRoomCompositeEgress, storage configuration checks, Egress status confirmation and cleanup on failed metadata writes.
- Files changed: none.
- Tests: source inspection and production deployment inventory only; no recorded file generated or listened to.
- Remaining: configured Egress S3 credentials, real live session, host/speaker/music mix playback, stop/finalization, storage/DB verification, failure recovery.

## 4. Background music — INVESTIGATING / NOT VERIFIED
- Finding: `livekit-background-audio` Edge Function is ACTIVE; `services/livekit-background-audio/livekit.toml` exists with agent id. Neither proves a running worker or remote audio.
- Files changed: none.
- Tests: checked function and repository worker config only.
- Remaining: worker health, room dispatch, remote audio track, volume commands, pause/resume/replace, mixing, recording inclusion and cleanup with multiple real participants.

## 5. Authentication — INVESTIGATING / NOT VERIFIED
- Finding: recording Edge Function validates bearer token through Supabase Auth and checks room host ownership. OAuth callbacks configured as `io.ecocast.app` on Android and iOS; provider dashboard callback registration not checked.
- Files changed: none.
- Tests: inspected recording source and Android manifest/iOS Info.plist; no registration/login/reset/OAuth/device session test.
- Remaining: provider configuration and real user journeys, token refresh, protected navigation, profile creation and unauthorized access regression tests.

## 6. Notifications — FIXED IN CODE AND DEPLOYED; DELIVERY NOT VERIFIED
- Finding/root cause: `push-notify` built APNs ES256 provider JWT with DER signature, but JOSE requires raw 64-byte r||s. That can invalidate iOS APNs provider tokens.
- Files changed: `supabase/functions/push-notify/index.ts` (PR #56, merged).
- Repairs: raw WebCrypto signature is now encoded directly and checked for 64 bytes; removed DER converter. Deployed production `push-notify` version 28 with its existing service-side secret authentication.
- Tests: Node WebCrypto P-256 signing and verification passed with 64-byte raw signature. Production DB has 6 push tokens (platforms not inspected). No actual push delivery test performed.
- Remaining: APNs/FCM credentials, valid device tokens, iOS/Android foreground/background delivery, deep links, token refresh/removal, unread count and invalid token cleanup.

## 7. Flutter testing — BLOCKED BY ENVIRONMENT / NOT VERIFIED
- Finding: `flutter/pubspec.yaml` uses Dart SDK ^3.13.0; Flutter/Dart/Deno executables unavailable in current container. GitHub Actions workflow runs for merged premium PR commit returned empty.
- Files changed: none for test harness.
- Tests: checked available executables and GitHub workflow status; no `dart format`, `flutter analyze`, `flutter test` or integration test was run.
- Remaining: Flutter SDK/CI runner and dependency resolution; add/run premium auth, upload, playback, recording, live-room, notification and navigation tests; resolve failures.

## 8. Android and iOS — BLOCKED BY BUILD/DEVICE ACCESS
- Finding: Android Gradle uses compileSdk 37 and release signing environment variables, rejects release packaging without credentials. Manifest declares microphone, media foreground service, notifications, audio service, OAuth callback. iOS Info.plist declares microphone, audio and remote notification modes and URL scheme.
- Files changed: none.
- Tests: source inspection only; no Android SDK/Flutter build, macOS Xcode signing, install or device run.
- Remaining: Android keystore credentials and build runner; macOS/Xcode, Apple signing and physical devices; installation, microphone, playback, deep link, push and crash checks.

## 9. Payments and subscriptions — INVESTIGATING / EXTERNAL CREDENTIALS
- Finding: `stripe-checkout` and `mobile-money-checkout` are ACTIVE with JWT verification disabled at gateway because they accept signed webhooks; source authenticates client checkout requests and checks payment webhooks. `has_active_premium()` checks active/trialing subscriptions and period expiry. Production `subscriptions` table has 0 rows. Hardened `has_active_premium()` to require non-null future `current_period_end`, verified SQL definition and unauthenticated denial.
- Files changed in this work: no payment source changes; private-audio access now consumes existing subscription entitlement.
- Tests: inspected Stripe/Paystack function sources and DB function; no real or sandbox charge, renewal, cancellation or refund executed.
- Remaining: test webhook signature and idempotency with fixtures; check checkout amounts, status transitions, expiry and revocation; owner-controlled Stripe/Paystack keys, price IDs, webhook endpoints and provider accounts.

## 10. App Store and Play release readiness — INVESTIGATING / NOT VERIFIED
- Finding: Android package id `com.ecocast.ecocast`, iOS display name EcoCast, version `1.0.0+1`, microphone/background audio/notification disclosures present in platform configs; signing not supplied.
- Files changed: `docs/store-release-readiness.md` drafted separately in this branch.
- Tests: inspected manifests, Gradle and pubspec; no signed build or store upload.
- Remaining: privacy policy/legal review, data-safety and privacy nutrition labels, account deletion evidence, actual screenshots from app, release signing, Apple Developer and Google Play access, final review and submission.

## Production security follow-ups outside the ten items
- Supabase security advisor currently reports public-schema `pg_net` and SECURITY DEFINER RPC grants. Review each grant individually; do not indiscriminately revoke discovery RPCs.
- Do not claim private premium access has been end-to-end verified: no premium test content or active subscriber exists in production.
- No live payment credentials have been added or exposed.
- Supabase security advisors still report 1 public-schema extension, 19 anon-executable and 115 authenticated-executable SECURITY DEFINER functions, and leaked-password protection configuration. These require individual review; do not revoke public discovery RPCs without evaluating clients.

## Resume instructions
1. Provision a Flutter/Dart/Deno build environment and run format, analyze and tests on master.
2. Create nonproduction test identities (creator, subscriber, expired subscriber, guest) and verify premium upload, signing, playback and denial. Recheck signed URL expiry/refresh.
3. Verify actual LiveKit host+speaker+listener audio, worker music and a finished recording.
4. Test push on Android/iOS devices and payment sandbox webhooks, then produce signed release artifacts and real store screenshots.
5. Update each row with test command, timestamp, exact result, commit, and remaining blocker. Do not replace tests with assumptions.

## Continuation implementation and verification — 2026-11-06

This update covers the additional owner request to complete all non-device work. **No feature is marked fully verified without its relevant test.**

### New commits and production deployments
- PR #60 (merge `29d0ea298d1dcb6165b5c302e42f415049eef4e4`): corrected the stale Flutter Supabase `push-notify` source copy. The deployed/root copy already used raw JOSE ES256, but the Flutter copy still converted the 64-byte signature to DER. Added CI Deno type-check and mirror comparison.
- PR #61 (merge `d1760aca8eaf70c7e8809cfece281e1cb1f8fd91`): checked in the previously missing premium storage/security migration at `flutter/supabase/migrations/20261106120000_premium_audio_security_reproducible.sql`; added `flutter/supabase/tests/premium_audio_test.sql` (seven pgTAP assertions). Hardened production episode constraints to canonical creator-owned private paths and subscriber SELECT to exact canonical paths.
- PR #62 (merge `dfe6f0814d71ff931d04aa8e0a316003b1a7b539`): removed source drift in `finalize-live-recording` and `livekit-background-audio`, including missing creator-owned recording path validation and duplicate CreatorId key in one copy. Deployed `finalize-live-recording` version 27 with JWT verification. CI now checks all eight duplicated Edge Functions for byte equality.

### Tests actually executed
- Node.js P-256 ES256 test: generated key, signed using IEEE P1363 and verified; raw signature was 64 bytes; DER signature was 71 bytes and is not the JOSE representation. PASS. This validates the encoding format, **not APNs delivery**.
- Production SQL: private premium bucket=true, anonymous premium policy count=0, canonical episode constraint validated=true, null subscription period disallowed, no-session premium entitlement=false. PASS.
- Production SQL with local `authenticated` role and no JWT: premium entitlement=false and 0 private objects visible. PASS. There are zero production subscriptions and zero episodes, so no positive subscriber playback could be tested.
- GitHub Actions workflow runs for PR #61 merge: empty. CI test suites (Flutter analyze/test, Deno check, pgTAP, Python worker tests, web/Android/iOS builds) **NOT RUN/NOT VERIFIED**. The environment cannot resolve github.com to clone the repo and has no Flutter/Dart/Deno SDK. The repository's `.github/workflows/ci.yml` specifies Flutter 3.47.2 and all these jobs, but their existence is not a passing result.
- Production `finalize-live-recording` Edge Function deployed ACTIVE version 27. This confirms deployment, not a completed Egress recording.

### Updated priority outcomes
1. **Premium:** canonical creator-owned paths, private storage and subscription checks improved; seven pgTAP checks authored but not executed; real signed playback, expiration and revocation tests outstanding.
2. **Live audio:** authorization and room code inspected; no simulated participant integration run.
3. **Recording:** fixed finalizer source drift, enforced creator-owned recording paths, deployed v27; no actual Egress file verified.
4. **Background music:** aligned worker controller source with production 10-second acknowledgement; no actual worker playback/mixing verified.
5. **Authentication:** no new login/OAuth/session tests; still unverified.
6. **Notifications:** corrected both APNs function copies; Node crypto-format test passed; Deno type-check and push delivery unverified.
7. **Flutter:** CI exists with analyze/test, but no job run; no build verified.
8. **Android/iOS:** CI contains Android debug APK and iOS simulator build steps; no APK/AAB/IPA produced or verified. Release signing requires owner-controlled credentials.
9. **Payments:** existing Stripe/Paystack logic and premium expiry enforcement inspected; no sandbox provider/webhook tests run and no credentials supplied.
10. **Store:** draft listing and policy checklist prepared; actual screenshots, legal approvals and signed build artifacts missing.

**Outstanding external access:** a functioning Flutter/Dart/Deno runner with network/dependencies and GitHub Actions execution, LiveKit worker/Egress access for simulated backend tests, payment sandbox keys, Android release signing keys, macOS/Xcode/Apple signing, store accounts and legally approved privacy disclosures. Physical-device tests are exempted per owner request; all other unexecuted tests remain explicitly unverified.
