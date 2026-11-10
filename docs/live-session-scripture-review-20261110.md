# Live session and Scripture security review — 2026-11-10

Reviewed pending changes against `9e85bc2`, including the current route,
voice transport, singleton subscription providers and private Scripture SQL.
The installed Flutter, Supabase, Postgres, sharp-edges and differential-review
skills informed this review. No production mutation or deployment was performed.

## Findings resolved

- Route cleanup previously read a disposed WidgetRef and could disconnect a
  replacement room. Cached notifier handles, room/lease guards and generation
  checks now protect asynchronous cleanup and subscription callbacks.
- An older route completing room lookup could reclaim the same room after a
  newer route opened it. Lease registration precedes lookup; claims preserve
  route creation order. Membership operations serialize per room and reject
  obsolete leases. Post-await entry checks also require the same account.
- Voice reconnect preserves an explicitly muted microphone. Old permission
  results and teardown cannot reset a newer room connection. Microphone
  readiness requires a real publication outside simulated sessions.
- End Live first persists the ended state, runs once, bounds network requests,
  stops only the owned recorder, then closes transport and recovers a private
  draft. A failed initial close keeps the live UI usable; a finalization failure
  exposes recording recovery rather than silently dropping the result.
- Public Scripture broadcasting allowed listener impersonation. Receiving now
  uses a private channel. Publishing calls `broadcast_live_scripture`, which
  checks the current host/co-host role, active membership, room status and ban
  on every call. A restrictive INSERT policy denies Scripture socket publishing
  even if another permissive policy exists. The RPC derives the canonical
  topic and private flag, permits only share/clear events and bounds JSON to
  64 KiB. Public/anonymous RPC execution is revoked.
- The actual managed `realtime.send` catches insertion errors and emits only a
  warning. The guarded RPC verifies its unique payload ID was persisted and
  raises an error when submission failed. This confirms queuing, not delivery.

## Verification

`python3 flutter/supabase/scripts/test_scripture_security.py --container ecocast-audit-postgres`
passed against an isolated PostgreSQL 17 database: 13 admission/direct-send
cases, 19 publish RPC cases and one swallowed-send-error case. The exact
migration was applied twice. Tests include source-table RLS, an unrelated
permissive INSERT policy, active host/co-host, listener, outsider, left/banned
member, another/ended room, malformed topics, demotion, anonymous access,
payload/event/room bounds, canonical private topics and cleared payloads.

The SQL fixture models the managed Realtime boundary; this is not a live
Supabase WebSocket/HTTP integration test. Read-only catalog checks confirmed
the actual `realtime.send(jsonb,text,text,boolean)` signature, its swallowed
error behavior, message column types and postgres SELECT permission. The
project currently has no existing `realtime.messages` RLS policies.

Dart tests are delegated to the root agent's central run to avoid concurrent
Flutter compilation on the small disk. Relevant regressions are
`live_room_session_test.dart`, `live_voice_test.dart`,
`live_room_listener_render_test.dart`, `scripture_broadcast_test.dart` and
`scripture_overlay_test.dart`. The session suite includes delayed-route claim,
old leave/new join ordering and failure recovery; Scripture includes old-lease
cleanup. Do not treat source review as a passing Dart test result.

## Blast radius and rollout

Repository references span 6 Dart files for `scriptureBroadcastProvider`, 9
for `liveVoiceProvider`, 9 for `liveRoomTelemetryProvider`, and 13 for
`liveHostProvider`; the new publish RPC has one Dart call site. The change
preserves existing call signatures except for optional ownership parameters.

Apply the verified migration before publishing the updated app, after root
review. It replaces only its named policies and RPC, changes no source content
or account records, and reruns safely. Existing clients using public Scripture
channels need the updated client to communicate with private subscribers.
The client awaits RPC submission, restores the prior overlay on failure and
shows a retryable error. It acknowledges submission without claiming delivery.

Realtime caches receive authorization until channel join/token refresh. A
revoked member's already-connected socket may continue receiving until the
platform refreshes or disconnects it. Publishing authority is rechecked for
each RPC and does not depend on that cached grant. Immediate receive-side
revocation is a remaining platform integration limit, not a property proven
by the SQL role-change cases. A real private-channel host/listener smoke test
remains necessary after the authorized release.
