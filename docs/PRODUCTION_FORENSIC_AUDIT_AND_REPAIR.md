# EcoCast Production Forensic Audit and Repair

**Repository:** Gogovai/EcoCast  
**Audit branch:** codex/production-live-cleanup-audit-20270101  
**Pull request:** https://github.com/Gogovai/EcoCast/pull/177  
**Audit date:** 2027-01-01  
**Status:** Code repairs and regression coverage prepared; production deployment has not been performed.

## 1. Executive summary

The audit combined repository inspection with read-only inspection of the connected production Supabase database. No production migrations, secret changes, or deployments were performed.

The audit confirmed defects in live-room termination, telemetry retention, network-quality reporting, profile authorization, creator-profile privacy, and patron subscription integrity. The fixes are isolated in PR #177 with backward-compatible migrations and regression coverage.

The most important live-room findings were:
- 42 non-host membership rows remained active across 18 ended rooms.
- An ended room retained a non-zero speaker counter.
- Current live-health snapshots were deleted at room end, preventing historical diagnosis.
- The Flutter room HUD reported network quality as Excellent regardless of actual LiveKit connection quality.
- The room-end storage cleanup did not reliably stop a separate background-audio LiveKit worker or pending dispatch.

The security review also found that authenticated users could directly modify age-verification fields, creator privacy/subscription metadata was selectable through the public creator profile table, and patron subscription writes were not backed by verified coin charging. These are addressed in the repair branch. Patron subscription creation is intentionally disabled until server-side coin debit and recurring renewal rules are implemented.

**Overall assessment: PARTIALLY VERIFIED — NOT YET PRODUCTION READY.** Automated checks cover the code and migrations, but real-device audio, LiveKit Cloud incident logs, network-failure simulation, load testing, and production deployment remain outstanding.

## 2. Historical investigation: Apostle Kobby-Chris's last two substantive broadcasts

The host account was matched using the database host ID and user profile, then rooms were ordered by their recorded end timestamps. Three nearby test/test-drive rooms were excluded from the two substantive broadcasts because each had a peak of one listener and no messages or reactions.

| Session | Started (UTC) | Ended (UTC) | Duration | Peak listeners | Unique membership users | Messages | Reactions |
|---|---|---|---:|---:|---:|---:|---:|
| FINISHING WELL | 2026-12-28 20:24:53 | 2026-12-28 21:10:36 | 45m 43s | 7 | 8 | 86 | 597 |
| ANGELIC ASSISTANCE | 2026-12-27 16:43:38 | 2026-12-27 18:44:22 | 2h 00m 44s | 15 | 18 | 161 | 1,713 |

Database membership details:
- FINISHING WELL: 17 membership rows, 7 distinct non-host user IDs, 6 non-host rows still had LeftAt IS NULL, and one host row was preserved.
- ANGELIC ASSISTANCE: 49 membership rows, 17 distinct non-host user IDs, 12 non-host rows still had LeftAt IS NULL, and one host row was preserved.
- ANGELIC ASSISTANCE retained SpeakerCount = 3 after the room had ended; FINISHING WELL had SpeakerCount = 0.
- Both ended rooms had ListenerCount = 0. The membership state and room counters therefore did not fully agree.

Across the production database, 42 non-host membership rows remained active across 18 ended rooms. Host membership rows are deliberately preserved by the existing host-membership invariant and are excluded from this stale non-host count.

Membership rows are not a complete join/leave event stream. Distinct user IDs are not verified devices or continuous connections. The database cannot reconstruct exact reconnect sequences from these records alone.

### Historical evidence limitations

- The available Supabase unified-log query returned no matching historical log rows for the two broadcast windows.
- No LiveKit Cloud historical participant, agent, packet-loss, jitter, RTT, or track-publication logs were available through the connected tools.
- The current live-health snapshot table had no rows for either session because the room-end cleanup deleted them.
- Consequently, the reported microphone, audio-quality, background-music, network and login symptoms cannot be assigned a confirmed historical root cause from the available records. The defects below are confirmed code/database defects, but they are not claimed to explain every reported symptom.

## 3. Confirmed issue register and repairs

### LIVE-001 — Ended rooms retained active non-host memberships

- **Severity:** P1.
- **Evidence:** Production definitions of explicit room termination and stale-heartbeat cleanup did not close non-host rows in live_room_members. Read-only production counts found 42 stale non-host rows across 18 ended rooms.
- **Impact:** Historical listeners/speakers could continue to appear active and room counters could disagree with membership state.
- **Repair:** Migration 20270101123400 closes active non-host memberships for explicit end and stale-heartbeat termination, resets listener/speaker counters and background-music playing state, preserves host membership, and backfills stale non-host rows for already-ended rooms. If a historical room has no EndedAt timestamp, the backfill uses migration time rather than inventing an earlier leave time.
- **Regression coverage:** live_room_end_cleanup_test.sql.
- **Verification:** Supabase pgTAP suite passed in CI. Migration has not been applied to production.

### LIVE-002 — Live health telemetry was deleted at room end

- **Severity:** P2.
- **Evidence:** The production live-health implementation kept only the latest participant snapshot and deleted room samples when a room ended.
- **Impact:** Historical mic state, poor-connection flags, errors, blocked states and retry counts could not be reconstructed after a broadcast.
- **Repair:** Migration 20270101130000 adds a private append-only history table, archives accepted snapshots while preserving the existing current-state table and cleanup behavior, and applies a 30-day retention policy. Client roles have no direct access.
- **Regression coverage:** live_health_test.sql.
- **Verification:** pgTAP passed in CI. No historical records can be recovered retroactively.

### LIVE-003 — Network indicator was hard-coded to Excellent

- **Severity:** P2.
- **Evidence:** The Flutter repository assigned NetworkQuality.excellent to room statistics regardless of actual LiveKit connection quality.
- **Impact:** Hosts could be shown a healthy network indicator while their own connection was fair, poor or lost.
- **Repair:** NetworkQuality now supports Unknown; the repository defaults to Unknown until there is a measurement; telemetry uses the local LiveKit participant quality; Lost/Poor map to Poor; and the HUD label is YOUR NETWORK to make its scope explicit.
- **Regression coverage:** live_room_network_quality_test.dart.
- **Verification:** Flutter analyze and tests passed in CI.

### LIVE-004 — Room-end cleanup did not stop the background-audio worker

- **Severity:** P1.
- **Evidence:** The existing room-end cleanup removed stored audio objects but did not reliably remove the separate LiveKit background-audio publisher or a pending agent dispatch.
- **Impact:** A background worker could remain connected after the broadcast ended, wasting resources and risking orphaned audio.
- **Repair:** Migration 20270101160000 queues cleanup using a one-use ticket. The cleanup-room-music Edge Function uses server-side LiveKit credentials to delete pending dispatches and remove matching background-audio publisher participants before storage cleanup. The worker shutdown helper verifies absence across repeated observations to reduce dispatch-claim races. The function is configured with verify_jwt=false because authorization is through the unguessable one-use ticket.
- **Regression coverage:** cleanup-room-music/stop_worker.ts tests and live_room_music_cleanup_test.sql.
- **Verification:** Deno worker tests, Edge Function type-check and pgTAP passed. A real LiveKit Cloud shutdown test was not available.

### SEC-001 — Client could modify age-verification fields

- **Severity:** P1.
- **Evidence:** Authenticated users had table-level INSERT/UPDATE privileges on public.profiles, including date_of_birth, age_verified, age_verification_method and age_verified_at. The own-row RLS policy did not protect these server-controlled fields.
- **Impact:** A user could self-assert age verification or forge verification metadata.
- **Repair:** Migration 20270101170000 revokes table-level client INSERT/UPDATE/DELETE and grants only the ordinary profile columns needed by the app. Sensitive profile reads remain through the authenticated self-profile RPC. Age-verification fields are no longer client-writable.
- **Regression coverage:** profile_security_test.sql.
- **Verification:** pgTAP passed. No production migration applied.

### SEC-002 — Creator privacy and premium metadata was publicly selectable

- **Severity:** P1.
- **Evidence:** public.creator_profiles granted broad SELECT access, including followers_settings, visibility_settings, premium_verified and premium_until.
- **Impact:** Private creator preferences and subscription expiry metadata could be queried by unrelated users.
- **Repair:** Migration 20270101180000 revokes broad SELECT, grants only safe public creator columns, and exposes followers/visibility settings through get_my_creator_private_settings(), a SECURITY DEFINER self-service RPC. CreatorProfileRepository now reads private settings through that RPC.
- **Regression coverage:** creator_profile_privacy_test.sql.
- **Verification:** pgTAP passed. Public profile reads remain available for safe columns such as categories, social links and is_verified.

### SEC-003 — Patron subscriptions could be created without payment

- **Severity:** P1.
- **Evidence:** PatronRepository.subscribe inserted an active patron_subscriptions row without debiting the patron coin balance or validating a payment. The subsequent client insert into patron_transactions had no permitted insert policy, so the method could leave an active subscription and then fail while recording the transaction. The table also allowed clients to manage their own subscription rows directly.
- **Production state:** The production database contained zero patron tiers, zero patron subscriptions and zero patron transactions at audit time.
- **Repair:** Migration 20270101190000 removes direct client write privileges and the broad manage-own-subscriptions policy. It provides a server-side owner-only cancellation RPC. The app no longer creates unpaid subscriptions; the public UI displays Coming soon until secure coin debit and recurring billing are implemented. Patron transaction and gift ledger writes are server-only.
- **Regression coverage:** patron_billing_security_test.sql and patron_repository_security_test.dart.
- **Verification:** pgTAP and Flutter tests passed. Patron billing remains NOT READY and is intentionally unavailable; the revenue split and recurring-renewal policy must be defined before it can be re-enabled.

### SEC-004 — Gift ledger had unnecessary client write grants

- **Severity:** P2.
- **Evidence:** Client roles had DML grants on gift_transactions even though the RLS policies were read-only and settlement is performed by the server-side send_gift transaction.
- **Repair:** Migration 20270101190000 revokes table- and column-level client DML privileges from gift_transactions while preserving the server-side settlement path.
- **Regression coverage:** patron_billing_security_test.sql includes gift-ledger privilege assertions and the existing send_gift pgTAP tests.
- **Verification:** pgTAP passed.

### APP-001 — Creator patron listing fetched incomplete tier rows

- **Severity:** P2.
- **Evidence:** getCreatorPatrons selected only tier id, then parsed the incomplete row as a full PatronTier model.
- **Repair:** Fetch complete tier records. getMySubscriptions uses a batched tier lookup rather than one request per subscription.
- **Verification:** Flutter analyze and tests passed.

### RLS-001 — Live-room policy recursion

- **Severity:** P1.
- **Evidence:** The first history-visibility policy revision queried live_audio_rooms from live_room_members and live_speaker_requests policies. The live_audio_rooms policy also references membership, causing recursive RLS evaluation in CI.
- **Repair:** Migration 20270101140000 uses SECURITY DEFINER helpers for live-room state and host ownership instead of mutually dependent table queries.
- **Regression coverage:** live_room_rls_test.sql and the full security_test.sql suite.
- **Verification:** The full pgTAP suite passed after the helper change.

## 4. Authentication and session reliability

- The available 24-hour Auth logs contained four successful refresh-token responses (HTTP 200) and no observed refresh-token failures.
- This does not prove all client-side session restoration paths work.
- The inspected Flutter auth repository uses Supabase Auth session events and does not tie ordinary profile/API failures to LiveKit teardown.
- The available API logs contained six 401 responses each for send_live_reaction and send_live_message with JWT role anon. The database correctly denies anonymous live interaction; signed-out UX should prompt for login rather than retrying.
- Six GET requests to /auth/v1/meta returned 404 from Dart clients. The caller and impact were not established; trace the SDK call before changing auth configuration.
- Concurrent token-refresh stress tests, background restoration tests and login-during-live device tests were not executed.

## 5. Database and backend

- All inspected public tables had RLS enabled.
- Targeted live-room history policies now restrict ended-room membership and speaker-request visibility to the requester, host or active-room context.
- The full local Supabase migration and pgTAP suite passed: 15 SQL test files and 306 assertions.
- Supabase advisors reported 148 RLS init-plan warnings and 110 multiple-permissive-policy warnings across the public schema. The advisor result did not identify live-room tables among the affected resources. These remain performance findings requiring policy-by-policy review.
- Supabase leaked-password protection is disabled. This is a dashboard Auth security setting and remains a configuration action.

## 6. Frontend performance and podcast pipeline

- Live-room telemetry and network-quality reporting were corrected as described above.
- Flutter static analysis and unit/widget tests passed.
- Podcast upload and playback were not exhaustively audited in this pass. One remaining risk is orphaned storage media if an upload succeeds but the subsequent database write fails; no compensating cleanup was added in this repair.
- No low-end Android profiling, memory profiling, audio-player contention test or large-payload test was performed.

## 7. Security and secrets

- No secrets were changed or added to the repository.
- LiveKit administrative credentials remain server-side in the cleanup Edge Function.
- Profile age-verification writes are restricted.
- Creator private settings and premium expiry metadata are no longer directly selectable by client roles.
- Patron subscriptions and financial ledger writes are no longer directly client-writable.
- No external penetration test was performed.

## 8. Tests performed

CI run: https://github.com/Gogovai/EcoCast/actions/runs/53144078511

| Check | Result |
|---|---|
| Supabase migrations applied locally | PASS |
| Supabase pgTAP | PASS — 15 files, 306 assertions |
| Flutter static analysis | PASS |
| Flutter tests | PASS |
| Web JavaScript build | PASS |
| WebAssembly build | PASS |
| Windows release build | PASS |
| Android APK build | PASS |
| iOS simulator build | IN PROGRESS at report update |
| LiveKit background-audio worker tests | PASS |
| Supabase Edge Function Deno/type checks | PASS |
| Real microphone/LiveKit audio test | NOT TESTED |
| Network-loss and packet-loss simulation | NOT TESTED |
| 5/10/25/50/100-user stress tests | NOT TESTED |
| Production deployment | NOT PERFORMED |

Mocks and unit tests are not represented as real LiveKit audio verification.

## 9. Files changed

- .github/workflows/ci.yml
- docs/ECOCAST_AUDIT_EXECUTION_TRACKER.md
- docs/PRODUCTION_FORENSIC_AUDIT_AND_REPAIR.md
- flutter/lib/features/creator/patron_program_page.dart
- flutter/lib/features/live/live_data.dart
- flutter/lib/features/live/live_room_telemetry_provider.dart
- flutter/lib/features/live/live_voice_service.dart
- flutter/lib/features/live/widgets/live_hud_widgets.dart
- flutter/lib/repositories/creator_profile_repository.dart
- flutter/lib/repositories/live_repository.dart
- flutter/lib/repositories/patron_repository.dart
- flutter/supabase/config.toml
- flutter/supabase/functions/cleanup-room-music/index.ts
- flutter/supabase/functions/cleanup-room-music/stop_worker.ts
- flutter/supabase/migrations/20270101123400_close_memberships_when_live_rooms_end.sql
- flutter/supabase/migrations/20270101130000_preserve_live_health_history.sql
- flutter/supabase/migrations/20270101140000_limit_live_room_history_visibility.sql
- flutter/supabase/migrations/20270101160000_stop_background_audio_worker_on_room_end.sql
- flutter/supabase/migrations/20270101170000_protect_profile_age_verification_fields.sql
- flutter/supabase/migrations/20270101180000_protect_creator_private_settings.sql
- flutter/supabase/migrations/20270101190000_lock_patron_subscription_writes.sql
- flutter/supabase/tests/creator_profile_privacy_test.sql
- flutter/supabase/tests/live_health_test.sql
- flutter/supabase/tests/live_room_end_cleanup_test.sql
- flutter/supabase/tests/live_room_music_cleanup_test.sql
- flutter/supabase/tests/live_room_rls_test.sql
- flutter/supabase/tests/patron_billing_security_test.sql
- flutter/supabase/tests/profile_security_test.sql
- flutter/test/live_room_network_quality_test.dart
- flutter/test/patron_repository_security_test.dart

## 10. Database migrations

| Migration | Purpose |
|---|---|
| 20270101123400_close_memberships_when_live_rooms_end.sql | Close non-host memberships and reset ended-room counters; backfill existing ended rooms |
| 20270101130000_preserve_live_health_history.sql | Archive live health snapshots for 30 days |
| 20270101140000_limit_live_room_history_visibility.sql | Restrict ended-room history and avoid recursive RLS |
| 20270101160000_stop_background_audio_worker_on_room_end.sql | Queue and execute LiveKit worker/dispatch cleanup |
| 20270101170000_protect_profile_age_verification_fields.sql | Restrict client writes to safe profile columns |
| 20270101180000_protect_creator_private_settings.sql | Hide creator privacy/premium metadata and add owner-only RPC |
| 20270101190000_lock_patron_subscription_writes.sql | Prevent unpaid patron subscriptions and client ledger writes; provide safe cancellation |

All migrations are in the PR branch and have been applied only to the isolated CI database. They have not been applied to production.

## 11. Remaining risks and external requirements

1. Obtain LiveKit Cloud room/participant/agent logs for the historical sessions if retained by the provider.
2. Run real Android and iOS microphone, Bluetooth, headset, background/foreground and network-switch tests.
3. Run two-device host/listener tests for microphone publication, speaker promotion, reconnect and background music mixing.
4. Run controlled network degradation and concurrent-user load tests.
5. Complete concurrent auth-refresh and background session-restoration tests.
6. Complete podcast upload compensation and orphan-object cleanup.
7. Define patron subscription coin debit, creator/platform revenue split, billing interval semantics and server-side renewal scheduler before re-enabling patron billing.
8. Review the remaining Supabase advisor warnings and enable leaked-password protection in dashboard Auth settings.
9. Review and merge PR #177, then deploy migrations/functions through the normal preview/release process.

## 12. Production readiness assessment

| Subsystem | Status | Reason |
|---|---|---|
| Live-room termination and membership cleanup | PARTIALLY VERIFIED | pgTAP passes; migration not deployed |
| Historical session diagnosis | PARTIALLY VERIFIED | Database evidence available; provider logs missing |
| LiveKit token and participant authorization | PARTIALLY VERIFIED | Code inspected; no live integration test |
| Microphone and audio quality | NOT TESTED | Requires real devices and LiveKit session |
| Background-audio worker shutdown | PARTIALLY VERIFIED | Helper tests and Edge Function checks pass; no LiveKit Cloud run |
| Network-quality UI | PARTIALLY VERIFIED | Flutter tests pass; no real device network test |
| Authentication | PARTIALLY VERIFIED | Limited log review and code inspection; concurrency not stress-tested |
| Supabase schema/RLS | PARTIALLY VERIFIED | 306 pgTAP assertions pass; full advisor cleanup outstanding |
| Profile and creator privacy | PARTIALLY VERIFIED | Grants/RPC pgTAP passes; migration not deployed |
| Patron billing | NOT READY | Disabled until secure coin charging and renewals exist |
| Gift ledger write authorization | PARTIALLY VERIFIED | pgTAP passes; production migration not deployed |
| Podcast uploads/playback | PARTIALLY VERIFIED | Partial inspection; orphan cleanup remains |
| Flutter/web/Windows builds | PASS | CI checks passed |
| Android APK build | PASS | CI run 53144078511 |
| iOS simulator build | IN PROGRESS | CI job still running at report update |
| Production deployment | NOT DEPLOYED | Awaiting review and explicit release authorization |

**Final conclusion:** The verified code/database defects listed above have been repaired in the review branch and regression coverage passes for the database, Flutter tests, Deno worker and Edge Functions. EcoCast must not yet be labelled fully production-ready: real LiveKit audio and device verification, remaining platform builds, patron billing implementation, remaining audit areas and production deployment are outstanding.
