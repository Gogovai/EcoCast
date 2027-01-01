# EcoCast Production Forensic Audit and Repair

**Repository:** Gogovai/EcoCast  
**Audit branch:** codex/production-live-cleanup-audit-20270101  
**Production Supabase project:** EcoCast (Postgres 17.11, eu-west-3)  
**Audit date:** 2027-01-01  
**Status:** In progress; production deployment not performed.

## Executive summary

This audit has begun against the connected GitHub repository and the connected production Supabase project. The first confirmed defect is in live-room termination: both explicit room termination and stale-heartbeat cleanup end the room and clear presence, but do not close active non-host rows in live_room_members. This leaves historical listeners/speakers appearing as active memberships after the room is ended.

A read-only production query found **17 ended rooms containing 41 active non-host membership rows**. The two recent Apostle Kobby-Chris sessions show the same pattern. The host membership is intentionally preserved by the existing 20260914000000_preserve_live_host_membership invariant and is excluded from the repair.

A regression migration and pgTAP test have been prepared on this branch. They have not been applied to production.

## Historical broadcast records

The host account was matched by the database host ID and the account profile, not by title alone. Three later-created test/test-drive rooms on 27 December were also reviewed: each had a peak of one listener, only one or two unique membership users, and no messages or reactions. They appear to be connection checks rather than audience broadcasts, so the two substantive broadcasts below are the latest sessions with audience activity.

| Session | Started (UTC) | Ended (UTC) | Duration | Peak listeners | Unique membership users | Messages | Reactions |
|---|---|---|---:|---:|---:|---:|---:|
| FINISHING WELL | 2026-12-28 20:24:53 | 2026-12-28 21:10:36 | 45m 43s | 7 | 8 | 86 | 597 |
| ANGELIC ASSISTANCE | 2026-12-27 16:43:38 | 2026-12-27 18:44:22 | 2h 00m 44s | 15 | 18 | 169 | 1,713 |

The database records show:
- FINISHING WELL: 1 host membership and 6 non-host memberships remained with LeftAt IS NULL after the room ended.
- ANGELIC ASSISTANCE: 1 host membership and 12 non-host memberships remained with LeftAt IS NULL after the room ended.
- The rooms' analytics rows report CurrentListeners = 0; presence rows were already cleared. ANGELIC ASSISTANCE still had SpeakerCount = 3 on the ended room row, while FINISHING WELL had SpeakerCount = 0.
- The analytics counters and membership state therefore disagree.
- The two sessions have no matching historical entries in the available Supabase unified-log query window. The live health snapshot table also has no rows for either session because the production room-end trigger deletes its rows. No historical microphone/network/LiveKit failure can be confirmed from those logs.

Database membership rows are not a reliable count of actual unique human attendees because a person can have multiple join rows. The figures above are unique user IDs in the membership table, not verified physical devices or continuous connections.

## Confirmed issue register

### LIVE-001 — Ended rooms retain active non-host memberships

- **Severity:** P1 — high
- **Components:** rpc_internal.end_live_room, public.end_stale_rooms, live membership state
- **Evidence:** Production function definitions were inspected with pg_get_functiondef. Both cleanup paths delete live_room_presence, clear speaker slots and reset analytics, but do not set live_room_members.LeftAt for non-host members.
- **Production impact:** Read-only aggregate query found 17 ended rooms and 41 non-host membership rows still marked active.
- **Session evidence:** FINISHING WELL had 6 such non-host rows; ANGELIC ASSISTANCE had 12.
- **Fix prepared:** New migration closes active non-host memberships on explicit end and stale-heartbeat cleanup; resets room listener/speaker counters and background-music playing state; preserves the host membership; backfills ended-room non-host rows using each room's EndedAt where available.
- **Regression test:** New pgTAP test covers explicit end, listener/speaker closure, host preservation, presence cleanup, slot release, request cancellation, counters and analytics.
- **Verification:** Awaiting GitHub Actions pgTAP execution on this branch. Not applied to production.

### LIVE-002 — Live health telemetry is deleted when a room ends

- **Severity:** P2 — medium (prevents historical incident diagnosis)
- **Component:** private.live_health_sample, private.clear_room_health, room-end trigger
- **Evidence:** Production migration 20261227212043_live_health.sql defines live_health_sample with a primary key of (room, member), so it stores only the latest state per participant. The same migration defines clear_room_health(), which deletes every sample for a room as soon as its status changes away from live.
- **Production impact:** No health samples remain for either of the two historical broadcasts. The application therefore cannot reconstruct a timeline of microphone state, poor-connection flags, error/blocked states or retry counts after the broadcast ends.
- **Fix prepared:** A separate private append-only history table archives each accepted live snapshot while retaining the existing current-state table and its cleanup behavior. History retention is bounded to 30 days; client roles have no direct table access.
- **Regression test:** live_health_test.sql now checks that current-state rows are cleared on room end while a historical snapshot remains and the history table is not directly readable by authenticated clients.
- **Verification:** Awaiting pgTAP execution on this branch. No production migration applied.

### LIVE-003 — Live room network indicator was hard-coded to Excellent

- **Severity:** P2 — medium (misleading operator telemetry)
- **Components:** live_repository.dart, live_data.dart, live_voice_service.dart, live_room_telemetry_provider.dart, live_hud_widgets.dart
- **Evidence:** The production Flutter repository emitted every LiveRoomStats object with NetworkQuality.excellent, regardless of the participant's actual LiveKit connection quality. The RoomStatsPanel displayed this as the room's network state.
- **User impact:** Hosts could be shown an Excellent network indicator while their local LiveKit connection was fair, poor or lost. This undermines live troubleshooting.
- **Fix prepared:** NetworkQuality now includes Unknown; repository statistics default to Unknown until LiveKit reports a measurement. The telemetry provider combines the real local participant connection-quality state with room statistics. LiveKit Unknown maps to Unknown, Lost/Poor map to Poor, and the panel label now says YOUR NETWORK to make the scope explicit.
- **Regression test:** Added live_room_network_quality_test.dart for unknown default and copyWith behavior.
- **Verification:** Awaiting Flutter analyze/test/build jobs on this branch.

### CI-001 — Standalone profile-statistics test fixture violates episode publication requirements

- **Severity:** P2 — medium (blocks CI)
- **Component:** flutter/supabase/tests/profile_stats_standalone_test.sql
- **Evidence:** GitHub Actions log for run 53138579914 showed the fixture inserting a published episode without AudioUrl; database trigger require_episode_audio_for_publication() rejected the fixture with “Published or scheduled episodes require audio”.
- **Fix prepared:** The fixture now supplies a harmless test MP3 URL and omits the generated-always identity column PublicId.
- **Verification:** The Supabase SQL sanity (pgTAP suites) job passed on PR #176 after commit 93155385671676082b18cc40a057f7e909d25cba. Other platform build jobs were still running at the time of this report.

## Current production telemetry and advisor findings

- Available 24-hour Auth logs contained four successful refresh-token responses (HTTP 200) and no observed refresh-token failures. This does not prove all client-side session restoration paths work.
- The available API logs contained six 401 responses each for send_live_reaction and send_live_message with JWT role anon. The database correctly denies anonymous live interaction; the client-side UX should be checked to ensure signed-out users are prompted to sign in rather than repeatedly retrying.
- Six GET requests to /auth/v1/meta returned 404 from Dart clients. The current evidence does not identify the caller or establish that these responses caused sign-in failures; trace the SDK call before changing auth configuration.
- No PostgreSQL error-level log rows were returned for the available 24-hour window.
- Supabase advisors report 148 RLS init-plan warnings and 110 multiple-permissive-policy warnings across the public schema. The warning result did not identify live-room tables among the affected resources. These are performance findings and require policy-by-policy review before changes.
- Supabase leaked-password protection is disabled. This is a dashboard Auth security setting, not a safe code-only migration; it remains a configuration action.

## Missing evidence and limitations

- Historical Supabase logs for the two session windows returned no rows through the available unified-log interface. Therefore no exact historical LiveKit packet-loss, jitter, RTT, mic publication or network-disconnect diagnosis is claimed.
- LiveKit Cloud historical logs and agent logs were not available through the connected tools in this pass.
- No physical Android/iOS devices or real microphone loopback test were available.
- No production deployment was attempted.
- No production database migration was applied.
- The full Flutter/Auth/LiveKit/Edge Function audit is still in progress.

## Test and verification record

| Check | Status | Evidence |
|---|---|---|
| Production database identity and health | PARTIALLY VERIFIED | Connected project is ACTIVE_HEALTHY, Postgres 17.11 |
| Recent host session identification | PASS | Host ID matched to profile and room records |
| Historical Supabase logs for session windows | NOT AVAILABLE | Queries returned no matching rows |
| Ended-room membership invariant | FAIL before fix | 17 ended rooms / 41 active non-host rows |
| CI profile-stats pgTAP fixture | FIX COMMITTED; CI PENDING | CI log identified missing AudioUrl |
| New room-end pgTAP regression test | NOT TESTED | Added to audit branch; await CI |
| Historical live-health retention regression | NOT TESTED | Added to audit branch; await CI |
| Live room network indicator | TESTING | Removed hard-coded Excellent; uses LiveKit quality; await CI |
| Existing PR #176 profile-stats pgTAP suite | PASS | Supabase SQL sanity job passed |
| Real LiveKit audio | NOT TESTED | Requires live devices and audio infrastructure |
| Production deployment | NOT PERFORMED | Explicitly held back |

## Files changed on audit branch

- flutter/supabase/migrations/20270101123400_close_memberships_when_live_rooms_end.sql
- flutter/supabase/migrations/20270101130000_preserve_live_health_history.sql
- flutter/supabase/tests/live_room_end_cleanup_test.sql
- flutter/supabase/tests/live_health_test.sql (updated)
- docs/PRODUCTION_FORENSIC_AUDIT_AND_REPAIR.md
- docs/ECOCAST_AUDIT_EXECUTION_TRACKER.md

## Production readiness

This is not a final production-readiness declaration. Live-session termination currently has a confirmed membership cleanup defect in production. The proposed fix is isolated in a reviewable Git branch pending CI and review. Historical audio reliability remains unverified because required telemetry is unavailable.
