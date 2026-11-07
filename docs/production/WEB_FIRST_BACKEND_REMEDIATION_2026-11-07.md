# EcoCast Web-first backend remediation checkpoint — 2026-11-07

## Scope
Web release only. Android, Windows, iOS and Play Store signing deferred. Do not insert guessed Paystack keys, API secrets or Play Store credentials.

## Changes actually executed

1. **Production Paystack function:** deployed minimal TDZ/shadowing fix in `mobile-money-checkout`, version **34** (previous 33). Corrected the RPC result variables for both successful charges and processed refunds. Kept `verify_jwt=false` for the signed webhook endpoint, existing HMAC authentication, and all secret values unchanged. Retrieved the deployed function afterward and verified corrected source is active. No real charge, refund or sandbox event was executed; financial E2E remains **BLOCKED**.
2. **Production owner-scoped profile read:** applied migration **20261107052218_add_private_profile_self_read_rpc**. Function `public.get_my_profile_sensitive()` returns only the caller's contact email and age-verification data. It runs with a fixed empty search path, filters using `auth.uid()`, denies execution to `PUBLIC` and `anon`, and grants only `authenticated`. Verified privilege metadata: anon EXECUTE=false; authenticated EXECUTE=true. No broad profile SELECT grant has yet been changed.
3. **Web client compatibility:** changed `authentication_repository.dart` and `creator_profile_repository.dart` to read sensitive self-profile fields through this RPC, rather than direct public `profiles` SELECT. Source change is **not yet Flutter-tested or deployed**.
4. **Migration source recovery:** recovered the exact SQL stored in production for all **14** applied migration versions absent from `master`, and committed canonical files under `flutter/supabase/migrations/`. Removed three matching/duplicate earlier timestamp files and archived the materially different legacy live-stage version under `docs/production/migration-archive/`. Removed the duplicate creator-badge sync version after its normalized SQL matched the canonical recorded migration.
5. **Production anonymous privacy restrictions:** applied **20261107053027** to deny anonymous profile table/PII SELECT while allowing only public profile columns. Verified anon can read display name but cannot read contact email/date of birth. Applied **20261107053104** to remove anon SELECT on live_room_members, live_room_presence and live_speaker_requests. Applied **20261107053142** to allowlist public live-room columns while excluding recording metadata and background-audio URLs. Applied **20261107053449** to revoke anonymous INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER/MAINTAIN grants on live-audio rooms, membership, presence, speaker requests, and scripture cache. Verified anon has no INSERT, TRUNCATE or MAINTAIN on any of these five tables. Verified all privileges using PostgreSQL catalog functions. Authenticated broad access remains unchanged.
6. **Further privacy plan staged, NOT applied:** `docs/production/sql/WEB_PRIVACY_HARDENING_PENDING.sql` contains a staged column-privilege cutover, private-schema room-roster authorization, speaker-request isolation, and a bible-cache insert restriction. Applying it before the current frontend switches to the private-profile RPC could break login age verification and creator settings. Run it in staging and migrate to a versioned Supabase migration after web compatibility tests.

## Latest migration version reconciliation

Following canonical-source recovery, repository migration files: **128**; production applied migration versions: **125**. There are **zero database-only versions** missing from the repair branch; three repository-only versions remain:
- `20260803000000_legacy_schema_baseline.sql` — historic fresh-install baseline, never recorded as applied to this production project.
- `20261105203000_index_stage_invitation_inviter.sql` — index exists in production, but migration version was not recorded.
- `20261106120000_premium_audio_security_reproducible.sql` — consolidated idempotent replay of production premium-audio policies; overlaps with newly recovered canonical migration files and needs staging verification before removal.

**Migration version recovery does not equal schema equivalence.** Nine objects from already-recorded `20260907000000_podbean_feature_parity` are missing in production: `episode_chapters`, `fan_clubs`, `podcast_comments`, `podcast_folder_items`, `podcast_folders`, `podcast_reviews`, `podcast_user_settings`, `recordings`, and `super_chats`. The live `fan_club_members` table uses a newer UUID/tier model, not the historic bigint/club model; replaying the old migration unmodified is unsafe. The `send_super_chat` RPC remains broken until its missing table is restored. A guarded table/RPC recovery patch is staged at `docs/production/sql/RESTORE_SUPER_CHATS_PENDING.sql` (NOT applied), and the other eight missing tables have a separate reviewed proposal at `docs/production/sql/RESTORE_OTHER_FEATURE_PARITY_TABLES_PENDING.sql` (NOT applied). It restricts sending to live-room hosts/active participants, keeps coin debits RPC-only, and avoids direct client INSERT. It requires financial sandbox tests before activation.

## Remaining go/no-go conditions

- Test the new Flutter client on VS Code with `flutter analyze`, `flutter test` and `flutter build web --release --no-tree-shake-icons`.
- Test authenticated `get_my_profile_sensitive` through a real signed-in browser; SQL privilege verification confirms anon cannot EXECUTE. Stage and test the pending authenticated profile/live RLS restrictions before production cutover.
- Add a reviewed forward-only migration for the missing feature-parity tables that preserves existing modern fan-club schema and enforces RPC-only super-chat money transfers.
- Confirm staging-backed authentication, discovery, live-room entry, creator settings and wallet flows in the web build. Previous browser smoke reached onboarding in demo mode only.
- Run signed Paystack sandbox webhook replay for charge success, duplicate success, failure, and refund when credentials and provider callback setup are available.
- Reconcile the three remaining repository-only migration versions using Supabase CLI history repair *only after* matching schema/SQL in staging. Never manually mark missing tables as created merely by adjusting migration history.
- GitHub Actions runner provisioning remains a separate unresolved platform issue; local VS Code checks substitute for individual build/test commands but not GitHub Actions infrastructure or production E2E evidence.

**Current web production readiness: HOLD.** This document does not certify privacy cutover, schema equivalence, payment sandbox behavior, or complete web E2E.
