# EcoCast audit repairs — 9 November 2026

This is the initial repair record. The [current release status](WEB_FIRST_REPAIR_STATUS_2026-11-09.md) and [cloud web QA report](CLOUD_WEB_QA_2026-11-09.md) supersede its earlier Flutter-validation and client-cleanup notes.

**Branch:** `fix/general-audit-security-release-20261109` | **Target:** `master` | **Status:** needs Flutter integration tests and coordinated release.

## Verified live Supabase repairs

The following five SQL migrations were applied using Supabase and their
versioned files were synchronized to the recorded migration history:

- `20261109054831_revoke_client_ddl_privileges_20261109.sql`
- `20261109055005_harden_public_podcast_discovery_20261109.sql`
- `20261109055125_protect_publisher_profile_private_columns_20261109.sql`
- `20261109055604_add_private_live_recording_drafts_20261109.sql`
- `20261109060438_allow_owner_private_recording_upload_20261109.sql`

Verified after migration:

- Anonymous and authenticated users have **zero** effective public-table TRUNCATE and TRIGGER grants.
- Anonymous and other signed-in clients cannot select private publisher OwnerEmail or owner-sensitive profile fields; intentionally public profile and podcast columns remain accessible.
- `get_my_profile_sensitive()` is callable by authenticated users, not anonymous clients. It filters to `auth.uid()`.
- Five public discovery/recommendation functions filter by both published status and IsPublic; discovery shelves no longer include OwnerEmail/OwnerName keys.
- `recording-drafts` Storage bucket is private and has owner-only SELECT/INSERT/DELETE policies.
- The read-only regression file `flutter/supabase/tests/audit_privacy_regression_test.sql` executed successfully.

**Do not blindly replay the migrations on production:** these are already
recorded under the exact filenames above. For a fresh branch/database, apply in
order and run its regression test.

## Source repairs awaiting deployment

- Canonical and Flutter-mirrored `finalize-live-recording/index.ts` sources match. Finalization copies/moves local/Egress recordings from temporary storage into the private draft bucket and creates an unpublished episode.
- Local Flutter recording uploads now target private Storage directly.
- The recording editor publishes private audio only when Publish is pressed. Newly created podcasts begin as drafts and become public after the episode update; adding to an existing private podcast prompts confirmation.
- Parameterized `/live-recording/:id` is included in creator route authorization.
- Direct `/library` URLs open Library inside the persistent tab shell.
- iOS associated-domains entitlements and a script for generating signed Android/Apple website association files were added. The web build preserves `/.well-known/` files.
- Flutter build scripts pin SDK 3.47.6, matching the previously tested Windows SDK.
- Flutter and database regression tests have been added.

## Release blockers — must not be called done

1. **Flutter compilation/tests are NOT run on this branch.** The assistant environment lacks Flutter; run `powershell -ExecutionPolicy Bypass -File .\scripts\verify_audit_repairs.ps1` from the Windows checkout. Inspect and commit the generated `flutter/pubspec.lock`, which still needs the image and crop dependencies.
2. **Vercel preview deployment was denied with HTTP 403.** Correct account/project/team deployment access; do not switch to production to bypass denial. Preview and production commits still need verification.
3. **Do not deploy Flutter and the finalizer independently.** The currently deployed finalizer still auto-attaches recordings to a podcast; the new Flutter code expects private `recording-drafts` storage. Stage and test the paired release, then deploy the Edge Function and frontend in a controlled rollout.
4. **LiveKit Egress may still write to the public `audio` bucket during a recording** until S3 credentials and `LIVEKIT_EGRESS_S3_BUCKET` are tested for the private target. Local recordings are private from upload. Confirm an Egress-to-private-bucket test before claiming zero temporary exposure.
5. **LiveKit background audio remains device/worker-dependent**. Its Edge Function has returned 503 responses; a successful API response alone does not prove audible playback. Test a host plus separate listener and inspect the actual worker deployment.
6. **Mobile verified links require signing identities.** Provide actual Android release SHA-256 and Apple Developer Team ID through deployment environment variables. Never use a placeholder fingerprint. Test links on physical devices.
7. **Remaining advisors:** 19 anonymous-callable and 116 authenticated-callable SECURITY DEFINER entries, 151 RLS init-plan warnings, 130 multiple-permissive-policy warnings and 154 unused-index informational notices are not all confirmed defects. Review each against authorization semantics and actual query plans. Leaked-password protection must be enabled in Supabase Auth settings if supported by the project's plan.
8. **Payments/store signing:** Paystack/Mobile Money API and Google Play signing/listing are deferred per owner request. No payment credentials, store signatures, GitHub Actions, or web production releases were changed.

## Acceptance checks

Use the isolated PowerShell script, then test real Chrome and Android against
the same backend: welcome/login, WhatsApp/Telegram sharing, mini-player stop
and close, Live room hosting, background music on a listener device, stop/end
room -> editor, standalone/new/existing podcast Save Draft and Publish, Discover
playback from a second account, avatar crop and propagation, Library refresh
and offline handling, and admin/role separation.

Record the deployed commit SHA and the Supabase function version before
promoting, together with rollback versions. **No production release has been
performed by this repair branch.**
