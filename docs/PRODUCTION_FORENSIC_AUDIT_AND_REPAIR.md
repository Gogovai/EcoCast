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

The host account was matched by the database host ID and the account profile, not by title alone.

| Session | Started (UTC) | Ended (UTC) | Duration | Peak listeners | Unique membership users | Messages | Reactions |
|---|---|---|---:|---:|---:|---:|---:|
| FINISHING WELL | 2026-12-28 20:24:53 | 2026-12-28 21:10:36 | 45m 43s | 7 | 8 | 86 | 597 |
| ANGELIC ASSISTANCE | 2026-12-27 16:43:38 | 2026-12-27 18:44:22 | 2h 00m 44s | 15 | 18 | 169 | 1,713 |

The database records show:
- FINISHING WELL: 1 host membership and 6 non-host memberships remained with LeftAt IS NULL after the room ended.
- ANGELIC ASSISTANCE: 1 host membership and 12 non-host memberships remained with LeftAt IS NULL after the room ended.
- The rooms' analytics rows report CurrentListeners = 0; presence rows were already cleared.
- The analytics counters and membership state therefore disagree.
- The two sessions have no matching historical entries in the available Supabase unified-log query window. No historical microphone/network/LiveKit failure can be confirmed from those logs.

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

### CI-001 — Standalone profile-statistics test fixture violates episode publication requirements

- **Severity:** P2 — medium (blocks CI)
- **Component:** flutter/supabase/tests/profile_stats_standalone_test.sql
- **Evidence:** GitHub Actions log for run 53138579914 showed the fixture inserting a published episode without AudioUrl; database trigger require_episode_audio_for_publication() rejected the fixture with “Published or scheduled episodes require audio”.
- **Fix prepared:** The fixture now supplies a harmless test MP3 URL and omits the generated-always identity column PublicId.
- **Verification:** Commit 93155385671676082b18cc40a057f7e909d25cba on the existing PR branch. A new CI run was queued; result not yet verified.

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
| New room-end pgTAP regression test | NOT TESTED | Added to audit branch |
| Real LiveKit audio | NOT TESTED | Requires live devices and audio infrastructure |
| Production deployment | NOT PERFORMED | Explicitly held back |

## Files changed on audit branch

- flutter/supabase/migrations/20270101123400_close_memberships_when_live_rooms_end.sql
- flutter/supabase/tests/live_room_end_cleanup_test.sql
- docs/PRODUCTION_FORENSIC_AUDIT_AND_REPAIR.md
- docs/ECOCAST_AUDIT_EXECUTION_TRACKER.md

## Production readiness

This is not a final production-readiness declaration. Live-session termination currently has a confirmed membership cleanup defect in production. The proposed fix is isolated in a reviewable Git branch pending CI and review. Historical audio reliability remains unverified because required telemetry is unavailable.
