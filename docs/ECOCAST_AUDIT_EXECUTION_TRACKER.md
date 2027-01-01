# EcoCast Audit Execution Tracker

**Branch:** codex/production-live-cleanup-audit-20270101  
**Last updated:** 2027-01-01

| Phase / subsystem | Status | Evidence / next action |
|---|---|---|
| Repository and architecture reconnaissance | INVESTIGATING | Flutter/Supabase/LiveKit structure and CI inspected; continue module inventory |
| Historical Apostle Kobby-Chris sessions | PARTIALLY VERIFIED | FINISHING WELL and ANGELIC ASSISTANCE identified by host ID and timestamps |
| Historical Supabase logs | BLOCKED | Unified logs returned no entries for session windows; health snapshot trigger also deletes ended-room samples |
| Historical live-health telemetry | FIX IMPLEMENTED | Added append-only 30-day private history archive; await pgTAP |
| Live-room termination | FIX IMPLEMENTED | Migration closes non-host memberships, releases slots, clears counters |
| Stale heartbeat termination | FIX IMPLEMENTED | Same non-host membership cleanup added to end_stale_rooms |
| Historical ended-room membership backfill | FIX IMPLEMENTED | Non-destructive LeftAt backfill in migration; not applied to production |
| Room-end regression coverage | TESTING | pgTAP test added; await CI |
| Live network indicator | FIX IMPLEMENTED | Replaced hard-coded Excellent with actual LiveKit local connection quality; await Flutter CI |
| Live-health history regression | TESTING | Updated live_health_test.sql; await CI |
| Profile stats pgTAP fixture | VERIFIED | Supabase SQL sanity job passed on PR #176 |
| LiveKit token and participant authorization | INVESTIGATING | Edge Function source inspection required |
| Microphone lifecycle and reconnection | INVESTIGATING | LiveVoiceNotifier source inspection required |
| Background audio worker | INVESTIGATING | Worker tests currently pass in observed CI run; inspect control and lifecycle paths |
| Authentication/session refresh | NOT STARTED | Inspect auth implementation and test concurrent refresh |
| Supabase RLS and grants | NOT STARTED | Inspect issues/advisors and policy tests |
| Realtime subscription lifecycle | NOT STARTED | Inspect stream setup/cancel paths |
| Podcast upload and playback | NOT STARTED | Audit storage, playback and cleanup |
| Security and secrets | NOT STARTED | Full scan and RLS review |
| Frontend performance | NOT STARTED | Rebuild, memory, audio player lifecycle review |
| Stress/network/device testing | BLOCKED | Requires dedicated test environment/devices and LiveKit test credentials |
| Production deployment | NOT STARTED | No production changes without review and authorization |
