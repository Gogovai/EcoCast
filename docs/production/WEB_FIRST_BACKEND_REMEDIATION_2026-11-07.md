# EcoCast Web-first backend remediation checkpoint — 2026-11-07

## Scope
Web release only. Android, Windows, iOS and Play Store signing deferred. Do not insert guessed Paystack keys, API secrets or Play Store credentials.

## Changes actually executed

1. **Production Paystack function:** deployed minimal TDZ/shadowing fix in `mobile-money-checkout`, version **34** (previous 33). Corrected the RPC result variables for both successful charges and processed refunds. Kept `verify_jwt=false` for the signed webhook endpoint, existing HMAC authentication, and all secret values unchanged. Retrieved the deployed function afterward and verified corrected source is active. No real charge, refund or sandbox event was executed; financial E2E remains **BLOCKED**.
2. **Production owner-scoped profile read:** applied migration **20261107052218_add_private_profile_self_read_rpc**. Function `public.get_my_profile_sensitive()` returns only the caller's contact email and age-verification data. It runs with a fixed empty search path, filters using `auth.uid()`, denies execution to `PUBLIC` and `anon`, and grants only `authenticated`. Verified privilege metadata: anon EXECUTE=false; authenticated EXECUTE=true. No broad profile SELECT grant has yet been changed.
3. **Edge Function mirror consistency:** synchronized root `supabase/functions/` copies for `mobile-money-checkout`, `push-notify`, and `rss-feed` to match the corrected Flutter-side files. Verified all nine mirrored function entrypoints have identical source on this branch; this does NOT substitute for a local Deno check.
4. **Web client compatibility:** changed `authentication_repository.dart` and `creator_profile_repository.dart` to read sensitive self-profile fields through this RPC, rather than direct public `profiles` SELECT. Source change is **not yet Flutter-tested or deployed**.
5. **Migration source recovery:** recovered the exact SQL stored in production for all **14** applied migration versions absent from `master`, and committed canonical files under `flutter/supabase/migrations/`. Removed three matching/duplicate earlier timestamp files and archived the materially different legacy live-stage version under `docs/production/migration-archive/`. Removed the duplicate creator-badge sync version after its normalized SQL matched the canonical recorded migration.
6. **Production anonymous privacy restrictions:** applied **20261107053027** to deny anonymous profile table/PII SELECT while allowing only public profile columns. Verified anon can read display name but cannot read contact email/date of birth. Applied **20261107053104** to remove anon SELECT on live_room_members, live_room_presence and live_speaker_requests. Applied **20261107053142** to allowlist public live-room columns while excluding recording metadata and background-audio URLs. Applied **20261107053449** to revoke anonymous INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER/MAINTAIN grants on live-audio rooms, membership, presence, speaker requests, and scripture cache. Verified anon has no INSERT, TRUNCATE or MAINTAIN on any of these five tables. Verified all privileges using PostgreSQL catalog functions. Authenticated broad access remains unchanged.
7. **Further privacy plan staged, NOT applied:** `docs/production/sql/WEB_PRIVACY_HARDENING_PENDING.sql` contains a staged column-privilege cutover, private-schema room-roster authorization, speaker-request isolation, and a bible-cache insert restriction. Applying it before the current frontend switches to the private-profile RPC could break login age verification and creator settings. Run it in staging and migrate to a versioned Supabase migration after web compatibility tests.

## Latest migration version reconciliation

Following canonical-source recovery, repository migration files: **128**; production applied migration versions: **125**. There are **zero database-only versions** missing from the repair branch; three repository-only versions remain:
- `20260803000000_legacy_schema_baseline.sql` — historic fresh-install baseline, never recorded as applied to this production project.
- `20261105203000_index_stage_invitation_inviter.sql` — index exists in production, but migration version was not recorded.
- `20261106120000_premium_audio_security_reproducible.sql` — consolidated idempotent replay of production premium-audio policies; overlaps with newly recovered canonical migration files and needs staging verification before removal.

**Migration version recovery does not equal schema equivalence.** Nine objects from already-recorded `20260907000000_podbean_feature_parity` are missing in production: `episode_chapters`, `fan_clubs`, `podcast_comments`, `podcast_folder_items`, `podcast_folders`, `podcast_reviews`, `podcast_user_settings`, `recordings`, and `super_chats`. The live `fan_club_members` table uses a newer UUID/tier model, not the historic bigint/club model; replaying the old migration unmodified is unsafe. The `send_super_chat` RPC remains broken until its missing table is restored. A guarded table/RPC recovery patch is staged at `docs/production/sql/RESTORE_SUPER_CHATS_PENDING.sql` (NOT applied), and seven compatible missing tables have a separate staged proposal at `docs/production/sql/RESTORE_OTHER_FEATURE_PARITY_TABLES_PENDING.sql` (NOT applied). The legacy `fan_clubs` table is intentionally excluded: the live `fan_club_members.tier_id` points to `fan_club_tiers(id)` (UUID), so a bigint/JSON legacy club would be disconnected and incompatible. A modern tier-compatible design is still required. It restricts sending to live-room hosts/active participants, keeps coin debits RPC-only, and avoids direct client INSERT. It requires financial sandbox tests before activation.

## Remaining go/no-go conditions

- Test the new Flutter client on VS Code with `flutter analyze`, `flutter test` and `flutter build web --release --no-tree-shake-icons`.
- Test authenticated `get_my_profile_sensitive` through a real signed-in browser; SQL privilege verification confirms anon cannot EXECUTE. Stage and test the pending authenticated profile/live RLS restrictions before production cutover.
- Add a reviewed forward-only migration for the missing feature-parity tables that preserves existing modern fan-club schema and enforces RPC-only super-chat money transfers.
- Confirm staging-backed authentication, discovery, live-room entry, creator settings and wallet flows in the web build. Previous browser smoke reached onboarding in demo mode only.
- Run signed Paystack sandbox webhook replay for charge success, duplicate success, failure, and refund when credentials and provider callback setup are available.
- Reconcile the three remaining repository-only migration versions using Supabase CLI history repair *only after* matching schema/SQL in staging. Never manually mark missing tables as created merely by adjusting migration history.
- GitHub Actions runner provisioning remains a separate unresolved platform issue; local VS Code checks substitute for individual build/test commands but not GitHub Actions infrastructure or production E2E evidence.

**Current web production readiness: HOLD.** This document does not certify privacy cutover, schema equivalence, payment sandbox behavior, or complete web E2E.

## Follow-up source review

- Verified `fan_club_repository.dart` uses `fan_club_tiers`, `fan_club_members` and `fan_club_posts`, not the absent legacy `fan_clubs` table. Removed the incompatible legacy `fan_clubs` CREATE TABLE from the pending recovery SQL; seven compatible tables remain in that proposal, plus separate `super_chats` financial SQL. The missing legacy table remains a documented migration drift item, not a required new runtime dependency.
- Strengthened the **unapplied** super-chat RPC draft with transaction-scoped advisory locks per sender and creator wallet, to prevent concurrent requests bypassing the 20/minute rate cap and racing wallet creation. Added an explicit fail-closed check if a creator already has multiple wallets. Live inspection found **zero creators with duplicate wallets**. No financial transaction was executed.
- Security catalog inspection found **zero public SECURITY DEFINER functions missing an explicit `search_path` setting**. Supabase advisors still report executable SECURITY DEFINER functions and other warnings, which need individual review rather than blanket privilege removal.
- Supabase development-branch listing shows only the default main branch (status `MIGRATIONS_FAILED`), not a usable independent staging database. Do not run unverified pending SQL against live data to simulate staging.

## Further staged validation work

- Added `docs/production/sql/WEB_SECURITY_READ_ONLY_PREFLIGHT.sql` to repeat production privacy and migration-history checks without mutations. Rechecked live privileges: public display name readable, but anon contact email, birth date, private-profile RPC, recording metadata and background audio all denied.
- Hardened the **unapplied** seven-table recovery proposal: new comments must target published podcasts, replies must reference a comment on the same podcast, and reviews must target published podcasts. No existing production rows were changed.
- Attempted to create an isolated Supabase development branch; Supabase requires **cost confirmation** before creation. No branch was created, no cost was accepted, and no new billable resource was provisioned. A safe staging environment is therefore still blocked pending user approval of the quoted cost or a user-provided existing staging project.

## Episode upload, live recording, background audio — 2026-11-07

See [MEDIA_UPLOAD_LIVE_RECORDING_AUDIT_2026-11-07.md](MEDIA_UPLOAD_LIVE_RECORDING_AUDIT_2026-11-07.md) for evidence and a complete test matrix.

- **Web MP3 upload:** Flutter now persists `XFile.name`, not the browser's `blob:` `XFile.path`, for Storage extension/MIME; added MP3 and invalid-extension regression tests. Same filename fix for episode thumbnails and podcast artwork. Validated live Storage audio bucket allows `audio/mpeg`. Not web-built/E2E-tested yet.
- **Mixed recording:** Finalization now respects HTTP 202 pending upload, validates MIME, requires positive episode ID, and host End buttons now call the coordinated stop/finalize/end/disconnect parent flow rather than directly marking the DB room ended.
- **Draft first:** `finalize-live-recording` **v28 deployed live** with authenticated JWT and `IsPublished=false`, `Status='draft'`, `PublishedAt=null`. Verified retrieved deployment matches the intended change. Direct audio Storage URLs are still public; draft confidentiality remains a separate design task.
- **Room music:** Both upload UI controls validate allowed formats, avoid duplicate chooser operations and reset busy state on cancellation. Fixed the Python worker's fatal `async def` registration with LiveKit `Room.on('data_received')` using a synchronous scheduling wrapper; new Python unit test is committed. **Worker has not been deployed** to LiveKit; GitHub Actions runner and LiveKit service access are separate blockers.
- **Production stale state:** Fixed eight ended-room display flags in live Supabase with data-only update; verified no ended room still marked recording or music-playing. Kept historical Egress metadata untouched, including one ended room (`PublicId=204`) with stale `egress_active` and no corresponding Storage file. The recurrence-prevention trigger is staged **NOT APPLIED** under `docs/production/sql/END_ROOM_MEDIA_INVARIANTS_PENDING.sql` pending staging tests.
- **Other repairs:** Live recording editor verifies creator ownership and successful update, no silent fallback to mislabeled HEIC/JPG room backdrops, recording status failures are surfaced and no longer reported as success.

**Still HOLD:** Flutter analyzer/tests/web build/Chrome end-to-end; deployed LiveKit Cloud agent confirmation; actual Egress MP3 mix and audio/music listener tests; staging database and remaining privacy/financial schema validation. No new non-web platform, signing, Paystack credentials or paid staging resource changes.
