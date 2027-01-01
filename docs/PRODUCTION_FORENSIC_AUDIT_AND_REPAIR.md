# EcoCast production forensic audit and repair

**Audit date:** 2027-01-01
**Repository code snapshot:** `fix/live-super-chat-ui-20261231` at `86e9d7e` (containing the `21405f2`/`9315538` baseline plus the microphone-recovery single-flight fix described in sections 3 and 12).
**Production project checked:** Supabase `rxhtbajuimtfnjbqhfji`; Vercel project `ecocast`

## 1. Executive summary

The two most recent broadcasts hosted by `APOSTLE KOBBY-CHRIS` were recovered from production with read-only `SELECT` queries through the Supabase CLI Management API. Both were ordinary live rooms with chat and reactions, no background music URL, no recording, and the host microphone not marked muted. One room had no stage speakers at all; the other had multiple speaker rows and stage events with timing inconsistencies. No log record was available for either broadcast date, so the data proves what was stored but cannot prove why individual listeners reconnected or what the host heard in the room.

The source contains a substantial LiveKit reliability design: server-minted role-scoped tokens, membership checks, LiveKit permission synchronization, bounded connection recovery, a signed background-music command path, a worker, and live health reporting. A confirmed client-side concurrency hazard remained in microphone recovery: local-track events and the periodic microphone health check could enter `setMicrophoneEnabled(true)` concurrently for the same room. This audit adds a per-room single-flight gate and a regression test. This is a confirmed source defect, not a proven cause of either broadcast's symptoms.

The audited source is not the same as the observed Vercel production deployment (Ready, created 2026-12-27 21:56 UTC). Three prepared Supabase migrations are not applied to production. No production write, deployment, or migration was performed by this audit.

## 2. Historical live-session investigation

### Method and identity

A read-only query on `live_audio_rooms` filtered by the host identifier that matched the public profile `APOSTLE KOBBY-CHRIS` (`KOBBYCHRIS`, creator role). The production user identifier is not reproduced in this report. The room UUIDs below are internal identifiers from the returned rows; titles were used only as labels, not as lookup keys.

Evidence came from `live_audio_rooms`, `live_room_analytics`, `live_room_members`, `live_room_messages`, `live_room_reactions`, `live_speaker_requests`, `live_stage_invitations`, `live_room_recordings`, and `live_room_presence`. No background-audio command table or room music URL was found for either room. No production row was changed.

### Broadcast A: public room 307, "FINISHING WELL"

| Evidence item | Result |
| --- | --- |
| Room UUID / public ID | `f9bd0ec0-dc25-497d-ab23-bc3cd1f48087` / 307 |
| Host verification | `HostCreatorId` matched the verified host profile |
| Start / end (UTC) | 2026-12-28 20:24:53 to 21:10:36 (45 min 43 s; analytics duration 2742.97 s) |
| Peak listeners / final listener count | 7 / 0 |
| Member rows | 17: 1 host, 16 listener rows |
| Messages | 86 chat messages; 0 system messages |
| Reactions | 597: 596 `heart`, 1 `love` |
| Stage activity | 0 speaker rows; `SpeakerCount` 0; no speaker requests or stage invitations found |
| Background audio / recording | No music URL, `BackgroundAudioPlaying` false, `IsRecording` false |
| Host mute flag | `HostMicMuted` false |
| Membership churn | `WendyGold` had 7 membership rows (20:36, 20:48, 20:49, 20:50, 21:06, 21:07); `AUGUSTINA ASIEDU` had 3; `Suzzy Seyram` had 2. Seven member rows still had `LeftAt` null after the room ended, including the host and several listeners. |
| Broadcast-specific conclusion | The room ran to a normal-looking end with chat and reactions, but there were no stage speakers. Repeated listener rejoins and unclosed member rows are confirmed in the stored data. The cause of the rejoins and whether the host's microphone track was actually published cannot be determined from the database alone. |

### Broadcast B: public room 303, "ANGELIC ASSISTANCE"

| Evidence item | Result |
| --- | --- |
| Room UUID / public ID | `aade0e9e-78d5-4341-8eec-149bd551c1d3` / 303 |
| Host verification | `HostCreatorId` matched the verified host profile |
| Start / end (UTC) | 2026-12-27 16:43:38 to 18:44:22 (2 h 00 min 44 s; analytics duration 7243.81 s) |
| Peak listeners / final listener count | 15 / 0 |
| Member rows | 49: 1 host, 41 listener rows, 7 speaker rows |
| Distinct stage speakers in member rows | 4: Samuel Gogovi, Prince Andy, Augustus, blessed bee; analytics `SpeakerCount` 3 |
| Messages | 169 total: 161 chat and 8 system messages (analytics `TotalMessages` 161 counts chat) |
| Reactions | 1713, all `heart` |
| Stage requests | Samuel Gogovi approved twice; Augustus approved; Joseph Ayim cancelled; Prince Andy cancelled twice |
| Stage invitations | Multiple expired or pending invitations, including Samuel Opoku, Agbotse Richard, and WendyGold |
| Background audio / recording | No music URL, `BackgroundAudioPlaying` false, `IsRecording` false |
| Host mute flag | `HostMicMuted` false |
| Membership churn | Several listeners produced repeated member rows: Samuel Opoku 7, Samuel Gogovi 7, WendyGold 5, Prince Andy 4, blessed bee 4. Thirteen member rows still had `LeftAt` null after the room ended. `Augustus` has a speaker row with `LeftAt` 18:48:58, four and a half minutes after the room ended at 18:44:22. |
| Broadcast-specific conclusion | The room had active stage participation and chat, but stored stage timestamps disagree: Samuel Gogovi has a speaker member row starting 16:46:57 while the invitation acceptance is recorded at 16:47:34, and the "joined the stage" system message is recorded at 17:07:36 while a speaker row for that session starts at 17:05:58. Whether these are client timing, database ordering, or role-sync defects is not proven. The post-end `LeftAt` and unclosed listener rows confirm room-end bookkeeping gaps. |

### Additional observation: test rooms created during broadcast 303

While room 303 was still live, the same host created three test rooms:

| Public ID | Title | Created (UTC) | Ended (UTC) | Members / messages / reactions |
| --- | --- | --- | --- | --- |
| 304 | `test` | 2026-12-27 18:20:48 | 18:37:40 | 2 / 0 / 0 |
| 305 | `TEST DRIVE` | 2026-12-27 18:20:48 | 18:38:39 | 2 / 0 / 0 |
| 306 | `test drive` | 2026-12-27 18:20:54 | 18:37:19 | 1 / 0 / 0 |

All three were created 18:20:48-18:20:54 UTC and ended before room 303 ended at 18:44:22 UTC. This is consistent with the host testing room creation/audio while the broadcast was still open, but it does not by itself prove an audio failure.

### Log availability

The Supabase logs API was queried with the ClickHouse endpoint at `/v1/projects/{ref}/analytics/endpoints/logs` (the older `logs.all` endpoint returned HTTP 410 Gone). Queries for 2026-12-27 and 2026-12-28 returned no rows; a 2026-12-31 control window returned rows, confirming the endpoint worked but the older dates were outside log retention. LiveKit Cloud participant/agent logs and client crash logs were not available. Consequently no event-level timeline (joins, LiveKit disconnects, microphone publication, token refresh, worker dispatch) can be asserted for these two rooms.

## 3. Confirmed root causes

### Confirmed code-level defect fixed

`LiveVoiceNotifier` can call microphone recovery from both local-track events (`LocalTrackUnpublishedEvent`) and the periodic 10-second microphone health check. Before this change, both callers could start `setMicrophoneEnabled(true)` for the same `Room` concurrently. A per-room single-flight gate now coalesces overlapping recovery calls by room object identity while allowing independent rooms to proceed separately. Focused regression tests cover same-room coalescing, independent rooms, and release of the gate after completion.

This is a confirmed concurrency hazard in the source, not a confirmed cause of either reported broadcast. No evidence ties it to rooms 303 or 307.

### No confirmed incident root cause

No available evidence proves that authentication, LiveKit, a specific microphone, the background-audio worker, network quality, or database writes failed during either broadcast. The two broadcasts' records are recovered and the stored anomalies are documented, but without historical logs the original complaints remain reported symptoms rather than independently confirmed root causes.

## 4. Missing evidence and access limitations

- Production DB access was obtained with Supabase CLI Management API read-only queries (`supabase db query --linked --workdir flutter --file ...`) using the stored CLI login; only `SELECT` statements were executed. Production data was not modified. Secret values are not reproduced in this report.
- Supabase log retention is too short to retrieve 2026-12-27/28 logs. No Supabase Auth, Postgres, Realtime, Storage, Edge Function invocation, or LiveKit Cloud/agent logs were retrieved for the broadcasts.
- The applied `20261227212043_live_health` migration keeps short-lived per-user live health samples and deletes them when a room ends. It is not a post-broadcast history source.
- No background-audio command audit table was found in the inspected schema; both recovered rooms have no music URL and `BackgroundAudioPlaying = false`, so background music was not configured in these broadcasts.
- Vercel's last-seven-days request-log query returned no rows. The deployed app is configured as a static frontend; this does not provide Supabase or LiveKit logs.
- Local `deno` is unavailable and local Supabase containers cannot start because Docker/Podman is unavailable. SQL/Edge integration tests therefore run in GitHub CI, not in this local environment. Local `pgTAP` was not executed directly.
- No real-device or LiveKit Cloud session was available, so end-to-end audio, microphone-track recovery, music mixing, and recording behavior remain unverified in a live transport.

## 5. Complete issue register

| Severity | Component | Root cause / impact | Files affected | Fix implemented | Test / verification |
| --- | --- | --- | --- | --- | --- |
| P2 | Flutter LiveKit microphone recovery | Track events and periodic health checks could overlap recovery publications for the same room, risking inconsistent mic state or duplicate work. | `flutter/lib/features/live/live_voice_service.dart`; new `flutter/lib/features/live/live_microphone_recovery_gate.dart`; `flutter/test/live_voice_test.dart` | Added an identity-keyed single-flight gate per room; existing stale-room and user-mute guards remain in the operation. | Focused `live_voice_test.dart` 21/21 and full Flutter suite 447/447 pass; real track publication was not exercised. |
| P1 | Historical incident forensics | 2026-12-27/28 Supabase logs have expired; room records alone cannot reconstruct token, transport, microphone, or worker events. | No source file changed for retention limitation. | Not fixable from this checkout; records and exact data anomalies documented. | Read-only production queries recovered rooms 303, 307, 304-306 and related rows; logs API returned no rows for the incident dates. |
| P1 | Post-broadcast observability | The applied live-health migration deletes per-user health samples when a room ends; current samples cannot support postmortem review. | Existing `flutter/supabase/migrations/20261227212043_live_health.sql`; no change in this audit. | No retention change made because aggregate retention duration and data policy require an explicit product/privacy decision. | Source and migration history inspected; production live-health history not retained. |
| P1 | Room membership bookkeeping | Ended rooms retain member rows with `LeftAt` null and one speaker row has `LeftAt` after room end. This may affect historical counts and audit accuracy. | Existing room-end/leave RPCs and cleanup paths; no change in this audit. | Documented for follow-up; not changed without a reproducible root cause and cleanup migration plan. | Confirmed in production rows: 13 null `LeftAt` rows in room 303 (one speaker ends 18:48:58 after 18:44:22 end) and 7 in room 307. |
| P1 | Stage state consistency | Room 303 has speaker/invitation/system-message timestamps that disagree by minutes. Cause could be client timing, DB ordering, or role synchronization. | Stage request/invitation RPCs, `livekit-sync-participant-role`, and client stage flow; no change in this audit. | Documented; needs reproduced scenario with logs before changing role logic. | Production rows compared across members, speaker requests, invitations, and messages; no event logs available. |
| P2 | Audio-quality telemetry | Client reports coarse connection quality and mic state, but no verified packet-loss, jitter, RTT, or bitrate history was found in the app health path. | `flutter/lib/features/live/live_voice_service.dart`; `flutter/lib/features/live/live_room_screen.dart`; existing health migration. | No SDK-statistics implementation added without verifying supported Flutter SDK APIs and access to a real LiveKit session. | Static source review only; real audio statistics not collected. |
| P1 | Production audio verification | A Ready web deployment and unit tests do not establish that a real host track, listener subscription, mixed music, or network recovery worked in production. | LiveKit token/role Edge Functions, Flutter voice service, Python audio worker. | No production change/deployment performed. | Worker and app unit tests pass; no real-device or LiveKit Cloud audio test. |
| P2 | Prepared migrations not applied | Three local migrations fix profile stats, notification/history policy checks, and live-room insert defaults but are pending in production. | `flutter/supabase/migrations/20270101000001_...` through `...000003_...` | Prepared on branch `fix/live-super-chat-ui-20261231`; not applied to production pending authorization. | Local migration ledger inspection; CI pgTAP passed for commits `21405f2` and `86e9d7e`. |

## 6. LiveKit and audio reliability

- The Flutter client resolves an internal room UUID, requests a token from `livekit-token`, creates one `Room`, and connects. The connection path includes bounded request timeouts and a relay retry after a media-connect failure.
- `livekit-token` validates the live room, lock/follower conditions, bans, active membership, and role/mute state. Hosts and unmuted speakers/co-hosts can publish; publishing is microphone-only. The token TTL is 30 minutes, and the code adds a unique token ID and not-before timestamp.
- `livekit-sync-participant-role` applies the current database role to a connected participant and removes the participant when authorization cannot be kept synchronized.
- Microphone UI state is derived from actual local audio publication and mute state. Denied permissions are represented separately. The new single-flight gate prevents concurrent recovery calls per room.
- Room reconnection, a relay fallback, and bounded host/listener retries are present. The production data shows real listener rejoin churn in room 307 and room 303, but not why the transports disconnected.
- Room 307's stored state has zero speakers and no music, so the host-audio path is the main relevant audio path for that broadcast. `HostMicMuted = false` is only a stored flag and does not prove a LiveKit microphone track was published or audible.
- Room 303 had multiple speakers and stage transitions. Stored speaker/member timestamps disagree with invitation and system-message times; this is a concrete stage-consistency signal but not yet a confirmed root cause.
- Background music flows from authenticated host controls to `livekit-background-audio`, which signs commands for the worker. The worker restricts download URLs to EcoCast's public audio bucket, validates commands, and publishes audio through LiveKit. Retry policy and worker behavior have unit coverage. Neither recovered broadcast has a background music URL or playing flag.
- No audio codec, bitrate, sample-rate, jitter, packet-loss, or RTT measurements were verified. No claim is made that speech/music mixing or audio quality passed an end-to-end test.

## 7. Authentication and login reliability

`main.dart` initializes the shared Supabase client using PKCE. Repositories use that client and the auth service listens to its auth-state stream; no separate custom refresh-token implementation was found. The design relies on the Supabase Flutter SDK for session refresh coordination. This source inspection does not prove production refresh behavior under simultaneous expired-token requests.

The complete Flutter suite includes auth HTTP failure regressions and passed. Production Auth logs, simultaneous production refresh tests, login-during-broadcast tests, and signed-in end-to-end authentication flows were unavailable. No auth failure was confirmed for the two reported sessions, and the recovered room rows show no auth-related error state.

## 8. Database and backend

- Production project `rxhtbajuimtfnjbqhfji` is reported `ACTIVE_HEALTHY`. Read-only SQL queries were executed against production through the CLI Management API; no writes, schema changes, or migrations were applied.
- `flutter/supabase/migrations` is the project migration tree used by `--workdir flutter`. The linked migration ledger matched the local applied history through `20261227212043_live_health`; three local-only migrations remain pending: `20270101000001`, `20270101000002`, and `20270101000003`. No migration was applied by this audit.
- The recovered data confirms rooms 303, 304, 305, 306, and 307 for the host. Rooms 304-306 were short-lived test rooms created during room 303 and contain no messages, reactions, or music.
- The database contains historical bookkeeping gaps: room 303 has 13 null `LeftAt` member rows (including a speaker row ending after room end), room 307 has 7, and stage timestamp ordering inconsistent with invitation/system-message records. These are recorded for investigation; no cleanup was attempted against production.
- `live_health` data is private and admin aggregation is guarded in SQL. The health RPC validates membership before storing a report. Its per-user samples are deliberately transient and cleared at room end.
- Database SQL/RLS/pgTAP tests passed in GitHub CI for code commit `86e9d7e`; local execution was unavailable because no Docker/Podman.
- Deployed function inventory showed the LiveKit token, role synchronization, background-audio, recording, and cleanup functions as active. Function inventory is not runtime-log evidence.

## 9. Frontend performance and stability

Riverpod manages app state; GoRouter manages navigation. Startup initializes Supabase and Hive before rendering and starts Firebase/offline work asynchronously. Live-room exit stops room subscriptions and schedules room disconnect/membership cleanup. Live-room entry pauses the podcast engine.

`flutter analyze --no-pub` reports no issues and the complete `flutter test --no-pub` suite passes with 447 tests after the single-flight patch. No profiling, low-end Android run, browser visual QA, memory instrumentation, or production performance trace was performed.

## 10. Security audit

- The public anon key in Flutter configuration is intended for client use and is not a service-role credential.
- LiveKit administrative keys and Supabase service-role use appear in Edge Function/worker server code, not Flutter client code. Secret values were not reproduced or copied into this report.
- Token minting and role sync require authenticated callers in deployed function metadata. Background audio validates the authenticated host, room state, and bucket-scoped URL before dispatching signed commands.
- `cleanup-room-music` is deployed with JWT verification disabled and uses a random one-use database ticket; its storage cleanup is constrained to room-scoped temporary music paths. No exploit was demonstrated.
- Production investigation used the stored Supabase CLI login token for read-only SQL; the token is a local credential and is not in the repository.
- This was a source-focused review, not a penetration test. Complete RLS policy semantics, every SECURITY DEFINER function, storage policy behavior, webhook signatures, and production secrets configuration were not exhaustively validated. Leaked-password protection and Firebase service-account configuration remain pending operational checks.

## 11. Tests performed

| Command / check | Result |
| --- | --- |
| `flutter analyze --no-pub` (workdir `flutter`) | No issues found (82.5 s). |
| `flutter test --no-pub` (workdir `flutter`) | **447 tests passed** after the single-flight patch. |
| `flutter test --no-pub test\live_voice_test.dart` | **21 tests passed**, including the new single-flight regression. |
| `dart analyze lib\features\live\live_microphone_recovery_gate.dart lib\features\live\live_voice_service.dart test\live_voice_test.dart` | No issues found after the fix. |
| `python -m unittest discover -s services\livekit-background-audio -p "test_*.py"` | **18 tests passed**; worker unit tests only, not real LiveKit audio. |
| `npm test` | **12 tests passed**, including background audio dispatch retry policy and web route tests. |
| GitHub Actions CI run `53144589067` for code commit `86e9d7e` | All CI jobs green: Flutter analyze/test/web/Android, iOS, Windows, pgTAP suites, Edge Function checks, background-audio worker tests. Vercel preview checks for this commit failed externally with "Deployment rate limited - retry in 24 hours" (not a code/test failure); the earlier deployment inspected from production was Ready. Previous CI run `53139645066` for `21405f2` was also all green. |
| `supabase migration list --linked --workdir flutter` | Applied local/remote migration history aligned through `20261227212043`; three local-only migrations remain pending. |
| Read-only Production SQL via `supabase db query --linked --workdir flutter --file ...` | Succeeded: recovered rooms 303, 304, 305, 306, 307, member/message/reaction/stage rows and analytics. |
| Supabase logs API (`/analytics/endpoints/logs`) | 2026-12-27/28 windows returned no rows; 2026-12-31 control window returned rows. Old `logs.all` endpoint returned HTTP 410. |
| `vercel inspect https://ecocast.pp.ua` | Production deployment reported Ready; created 2026-12-27 21:56 UTC. |
| `vercel logs --project ecocast --environment production --level error --since 7d --limit 100 --json` | No request-log rows returned. |
| Local pgTAP / local Supabase containers | **Not run**: Docker/Podman unavailable locally; pgTAP passed in CI for `86e9d7e`. |

No Deno type-check locally, SQL integration test locally, real LiveKit connection, audio mixing test, stress test, or physical-device test was run. The code commit `86e9d7e` did pass web/Android, iOS, and Windows builds in CI.

## 12. Files changed

Already committed on `fix/live-super-chat-ui-20261231` through `21405f2` and `9315538`:

1. `flutter/supabase/tests/profile_stats_standalone_test.sql` - fixed pgTAP fixture (removed explicit inserts into generated identity columns; later commit `9315538` fixed the standalone episode audio requirement).
2. `flutter/supabase/migrations/20270101000001_optimize_history_and_notification_policy_checks.sql` - policy check optimization.
3. `flutter/supabase/migrations/20270101000002_count_standalone_episodes_in_profile_stats.sql` - standalone episode counting inside isolated `rpc_internal.get_profile_stats` with explicit grants.
4. `flutter/supabase/migrations/20270101000003_set_live_room_insert_defaults.sql` - live-room insert defaults.

In this audit pass:

1. `flutter/lib/features/live/live_microphone_recovery_gate.dart` - new per-room single-flight helper.
2. `flutter/lib/features/live/live_voice_service.dart` - serialize microphone recovery per room.
3. `flutter/test/live_voice_test.dart` - regression for same-room coalescing, independent rooms, and gate release.
4. `docs/PRODUCTION_FORENSIC_AUDIT_AND_REPAIR.md` - this evidence-based report.

## 13. Database migrations

No migration was created or applied by this audit. The current branch has three pending local migrations (`20270101000001`, `20270101000002`, `20270101000003`) that were prepared before this forensic pass and were renumbered after the last applied migration `20261227212043_live_health.sql`. They passed the CI pgTAP suite for code commit `86e9d7e` but were not applied to production because that requires explicit authorization for a production database change. The `live_health` retention behavior is documented as an existing limitation, not silently altered.

## 14. Remaining risks

1. The two broadcasts' event-level root cause remains unproven because 2026-12-27/28 logs are expired. Room rows recovered in this audit should be used together with any external LiveKit/device evidence if available.
2. Prepared migrations are not applied to production; the audited branch is not deployed or promoted as part of this audit.
3. Real host/listener audio, microphone device changes, recovery from a lost local track, background music mixing, and reconnection behavior need real-device/LiveKit Cloud verification.
4. Room membership/stage bookkeeping anomalies (unclosed `LeftAt`, post-end `LeftAt`, conflicting stage timestamps) need a reproducible investigation and cleanup fix before being treated as resolved.
5. Post-broadcast health evidence is not retained by the current `live_health_sample` design. A retention decision is needed before changing it.
6. Packet loss, jitter, RTT, and bitrate telemetry need an SDK-version-verified implementation and retention policy.
7. Production authentication refresh behavior under concurrent expiry, leaked-password protection, and Firebase service-account configuration remain unverified operational checks.
8. GitHub Actions CI for the microphone-recovery code commit `86e9d7e` passed (run `53144589067`), but Vercel preview checks were rate-limited and the branch is still an unmerged draft PR pending the production verification items above.

## 15. Production readiness assessment

| Subsystem | Status | Basis |
| --- | --- | --- |
| Flutter static analysis | **PARTIALLY VERIFIED** | Full local analysis passed after the fix; no real device run. |
| Flutter unit/widget tests | **PARTIALLY VERIFIED** | Full 447-test suite passed after the fix; real platform audio behavior is not covered. |
| Auth/session restoration | **PARTIALLY VERIFIED** | Source and unit regressions only; no production concurrent-refresh test. |
| Database schema/migrations | **PARTIALLY VERIFIED** | Migration ledger inspected; CI pgTAP passed for `86e9d7e`; three migrations remain pending in production. |
| RLS/security | **PARTIALLY VERIFIED** | Source-focused review only; no complete live RLS matrix or penetration test. |
| LiveKit tokens/role authorization | **PARTIALLY VERIFIED** | Source and deployed function inventory inspected; no real token/room integration test. |
| Microphone publication/recovery | **PARTIALLY VERIFIED** | State and recovery unit tests pass, including the new concurrency regression; real device track publication not tested. |
| Listener audio subscription | **NOT TESTED** | No real LiveKit participant session or device audio test. |
| Background music worker | **PARTIALLY VERIFIED** | 18 Python and 12 Node tests pass; no LiveKit Cloud worker/audio test and no music configured in the two recovered broadcasts. |
| Room lifecycle and cleanup | **PARTIALLY VERIFIED** | Production rows show unclosed membership rows/post-end timestamps; source and migration review only, no teardown test. |
| Network failover/stress | **NOT TESTED** | No packet-loss, switching, outage, or concurrent-load simulation. |
| Podcast upload/playback | **PARTIALLY VERIFIED** | App suite only; no real storage/upload/playback test. |
| Vercel production deployment | **PARTIALLY VERIFIED** | Existing deployment Ready; audited source was not deployed or promoted. |
| Apostle Kobby-Chris session forensics | **PARTIALLY VERIFIED** | Rooms 303 and 307 (plus test rooms 304-306) recovered with timelines, membership, messages, reactions, and stage rows; historical logs unavailable and stage/membership anomalies unresolved. |
| Production migration deployment | **NOT TESTED** | Three prepared migrations intentionally not applied; requires explicit authorization. |
