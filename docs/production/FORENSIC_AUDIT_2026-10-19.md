# EcoCast — Application-Wide Forensic Audit & Release Readiness

**Audit date:** 2026-10-19
**Auditor:** coding agent (evidence-driven repository audit)
**Verdict:** **NOT RELEASE READY.** Three verified defects are fixed on the audit
branch, but CI and the background-audio worker deployment are blocked by an
external GitHub billing failure, audible audio was not verified on devices, and
the audit branch has diverged from `origin/master`.

> This report records only what was executed or read in this audit. Everything
> not listed as verified below is **unverified**, not "working".

---

## 1. Scope, environment and method

| Item | Value |
|---|---|
| Repository | `Gogovai/EcoCast` |
| Audited branch | `audit/production-readiness-20261018` @ `4f9f61d` |
| Authoritative remote branch | `origin/master` @ `41cd725` |
| Divergence | **4 local-only commits, 20 remote-only commits** (merge base `30eafef`) |
| Flutter / Dart | 3.47.6 stable / Dart 3.13.5 |
| Node / npm | 24.15.0 / 11.12.1 |
| Supabase CLI | 2.117.0 (linked to `rxhtbajuimtfnjbqhfji`) |
| Scale | 333 Dart files · 97 migrations on master · 9+ Edge Functions · 1 Python LiveKit worker |
| Working tree | 25 modified + 11 untracked files from concurrent work; preserved, not committed |

Method: inspect the repository and current working tree; run the project's own
gates; trace Live Room UI → providers → repositories → RPC/Edge Functions →
database → LiveKit; reproduce the reported listener defect with two real
Supabase accounts in two isolated browser contexts; fix at the state-machine
root; rebuild and re-run the same end-to-end flow.

No secret value was read into this report. Verification keys live outside the
repository (`~/.ecocast_verify_keys.tmp`) and were only consumed by the E2E
harness. No commit, push, merge, database migration or deployment was performed.

---

## 2. Baseline

Commands run in `flutter/`:

| Check | Result |
|---|---|
| `flutter analyze --no-pub` | **PASS** — "No issues found", exit 0 (132.1 s baseline) |
| `flutter test --no-pub` | **PASS** — 157 tests, exit 0 |
| CI workflow files present | `ci.yml`, `ci-diagnostic.yml`, `deploy-livekit-background-audio.yml`, `livekit-background-audio.yml` |

The green baseline did **not** mean the product worked: the listener stage
round-trip was broken while all 157 tests passed. That gap is why the E2E layer
below was added to the verification, not just relied upon.

---

## 3. Architecture and feature inventory (verified)

- **Client:** Flutter, Riverpod (`NotifierProvider`/`StreamProvider`), go_router
  with hash routing on web, feature-first layout under `flutter/lib/features`,
  repositories under `flutter/lib/repositories`.
- **Backend:** Supabase (Postgres + RLS + Realtime + Storage + Edge Functions,
  Deno/TypeScript), 97 migrations on `origin/master`.
- **Realtime media:** LiveKit Flutter SDK; tokens minted by `livekit-token`;
  participant permissions synchronized by `livekit-sync-participant-role`.
- **Background music:** `livekit-background-audio` Edge Function sends an
  HMAC-signed command to a LiveKit agent (`services/livekit-background-audio`)
  that joins the room and publishes an audio track. The Flutter client does not
  play the track locally (`LiveRoomBackgroundAudio` is intentionally inert).
- **Recording:** `livekit-room-recording` (audio-only room-composite Egress) +
  `finalize-live-recording`.
- **Live Room surfaces:** `podbean_live_room_layout.dart` (mobile/desktop
  listener+speaker layout), `creator_live_room_layout.dart`, control panel,
  call-in requests screen, listener count screen, comments, reactions, share.
- **Stage state:** `liveStageStatusProvider` ← `stageStatusStream` in
  `SupabaseLiveHostRepository`; membership is stored in `live_room_members`
  (`host`/`co_host`/`speaker`/`listener`), call-ins in
  `live_speaker_requests` (`pending`/`approved`/`rejected`/`cancelled`), seats in
  `live_callin_slots`.

Feature areas present but **not re-audited end to end in this pass**: auth and
session expiry against live project, profile edit persistence, search and
discovery on real data, uploads/playback, follow/notification, settings
interactions beyond screen load, per-role RLS matrix, payments.

---

## 4. Defects found and fixes

### EC-01 — Superseded LiveKit connection could replace the live room (P0)

**Symptom:** an approved speaker could end up connected without a functioning
microphone; a stale listener connection could land after the speaker's.
**Root cause:** connection attempts were only de-duplicated by room id. Stage
promotion reconnects to the **same** room id with a different publish grant, so
an older in-flight attempt could finish last and overwrite the newer transport.
**Fix (`flutter/lib/features/live/live_voice_service.dart`):** monotonic
`_connectionGeneration` reserved before teardown; every `connect`/`disconnect`
invalidates older attempts; room events from a replaced transport are ignored.
**Verification:** two regression tests in `flutter/test/live_voice_test.dart`
(slow listener attempt vs. newer speaker connection; older teardown vs. newer
room). Fault injection: removing the generation check makes the test fail with
`canPublish` `actual: false`; restoring it passes. Full suite green.
**Not verified:** audible microphone output on two devices (see §7).

### EC-02 — CI web builds baked empty credentials → sign-in HTTP 405 (P0)

**Symptom:** hosted sign-in failed with 405 / empty response.
**Root cause:** `--dart-define=SUPABASE_URL=""` in CI. An empty define overrides
the production fallback in `supabase_config.dart`, so the auth client posted to
the app's own origin and hit the SPA catch-all instead of Supabase.
**Fix (`.github/workflows/ci.yml`):** build scripts now pass only defines that
are non-empty; supplying one Supabase credential without the other fails the
build loudly, matching `flutter/build.sh`.
**Verification:** YAML parse plus shell simulation for empty / partial / full
secret sets. A partial set exits non-zero; an empty set omits both defines.
**Not verified:** an actual GitHub Actions run (blocked, §6).

### EC-03 — "Leave Stage" never returned the listener to the audience (P1)

**Symptom (reproduced twice, including after an initial ordering fix):** after
tapping **Leave Stage**, the database role became `listener`, but the UI kept
showing **Leave Stage** forever; the *Request to speak* control never returned.
**Evidence (pre-fix E2E):** `live_room_members.Role = listener`, `LeftAt = null`,
latest `live_speaker_requests.status = approved`; semantics tree still exposed
`TAP "Leave Stage"`. Result: 28 passed / 1 failed.
**Root cause:** `emitCurrent()` treated an `approved` call-in request as proof of
stage presence. Approval promotes the member **and** marks the request approved;
`leave_stage`/demotion resets `Role` to `listener` but deliberately leaves the
request row as history. The next Realtime member event re-read the row, mapped
`approved → speaker`, and resurrected the stage state. The local optimistic
`listener` emit was overwritten within one event.
**Fix (`flutter/lib/repositories/live_host_repository.dart`):**
- new pure `resolveLiveStageStatus()`: stage roles (`host`/`co_host`/`speaker`)
  are authoritative for being on stage; otherwise only `pending`/`rejected`
  requests shape the state; `approved` history resolves to `listener`.
- `emitCurrent()` and request-change handling use it; an approved request
  re-reads membership instead of asserting stage presence.
- `_emitStageRemote()` now only publishes to *this* client's stage stream when
  the target user is the signed-in user, so host actions on other participants
  cannot overwrite the host's own stage state.
- `leaveStage()` still emits the DB-confirmed `listener` state before the
  best-effort LiveKit permission sync (a failed sync cannot strand the UI).
**Regression test:** `flutter/test/live_stage_status_test.dart` — 7 cases,
including "approved request is history once the member is back to listener".
**Verification:** rebuilt release web bundle, re-ran the same two-account browser
E2E: **29 passed / 0 failed**, step `listener leaves the stage` → "DB
role=listener (LeftAt=null); request control back; still in the room".

> **Branch note:** `origin/master` already replaced the `approved → speaker`
> mapping in `emitCurrent()` with a pending-only query (commit `41cd725` and the
> `fix_live_stage_membership_history` migration). The fix above is the audit
> branch's equivalent plus rejected-state preservation, self-only remote emits,
> and unit coverage. It must be ported/reconciled after the branches converge —
> it is **not** present on `origin/master` in this exact form.

### EC-04 — Latent force-unwrap in the live room screen (P2, open)

`flutter/lib/features/live/live_room_screen.dart:939` reads
`_membershipFailureMessage!` without a null check. Its failure signature matches
"only the reaction FAB renders", but no reproducible path was found; it is
documented rather than "fixed" with an unverified guard.

---

## 5. Live Room technical report

### 5.1 Lifecycle (verified by code trace + E2E)

Create room through the Go Live sheet → `live_audio_rooms` row with `Status=live`
→ host connects with a publish grant → listener discovers the room and joins
(`join_live_room` membership) → comments/reactions over Realtime and RPC →
listener requests the stage (`request_to_speak`, seat `held`) → host approves
(`approve_speaker_request`: request `approved`, member `speaker`, seat
`occupied`) → listener client receives the stage transition and reconnects with
`canPublish: true` → leave stage (`leave_stage`: member `listener`, seat
released) → client reconnects with `canPublish: false` → listener leaves → host
ends the room (`end_live_room`) → room closed, listeners notified.

E2E confirmed the full listener path incl. discovery, counts (0→1→2→1), comment
cross-delivery, reaction counter, request/approve/leave-stage, comment history
after rejoin, settings load, host room end, and cleanup of tagged rooms and
accounts.

### 5.2 Permission model

- `livekit-token` mints join tokens; publish grant only for host/co-host/speaker
  membership (server-side check).
- `livekit-sync-participant-role` revokes publishing after demotion/leave stage.
- Client UI state is not a security boundary: the RPCs
  (`approve_speaker_request`, `set_member_role`, `leave_stage`, `mute_speaker`,
  `disconnect_speaker`) enforce host/co-host authorization in SQL.
- Pending production migrations include additional RPC execution hardening and
  live-room discovery sanitization (§6); those protections are **not applied**
  in the linked production database yet.

### 5.3 Audio publication and subscription

Creator mic: permission → local audio track → publish → remote
`TrackSubscribed` → player. Approved speaker: the same path after the
publish-capable reconnect (EC-01). Listener: subscribe-only; `startAudio()`
unlock path is exposed when the browser blocks autoplay.

**What is proven:** tokens, grants, member/role transitions, room UI, and track
publication code paths. **What is not proven:** audible output on any device.
No microphone capture, loopback or acoustic measurement was performed here.

### 5.4 Background music

- Upload: creator UI uploads to the public `audio` bucket, persists URL/volume/
  playing on `live_audio_rooms`, then invokes `livekit-background-audio`.
- Control: Edge Function validates the caller owns the room, signs an HMAC
  envelope, dispatches to the `ecocast-background-audio` agent; the agent joins
  the room, downloads only public-bucket audio (≤25 MB, no redirects), and
  publishes a looped track at the requested volume; later commands update
  volume/pause/stop.
- Client failure handling: the repository rolls the room row back if the
  function call fails; the UI surfaces the error. The local publisher stub
  returns `false` and never claims playback.
- **Blocker:** the worker is **not verified deployed**. There is no
  `services/livekit-background-audio/livekit.toml`, and the manual
  `Deploy EcoCast LiveKit background-audio agent` run (`39181904056`) failed
  before starting any job (§6). The Edge Function itself is `ACTIVE` (v10,
  updated 2026-10-19 00:41 UTC), but a deployed function does not prove a
  worker exists.
- Consequently: no audible music test, no pause/resume/volume audibility test,
  and no room-wide volume claim. **Background music is not verified.**

### 5.5 Volume controls

| Control | Scope | Status |
|---|---|---|
| Background-music slider | Room-wide gain applied by the worker (`AudioConfig(volume=…)`) | Implemented; **not audibly verified** |
| Remote speaker volume | Web: per-track HTML audio volume via SDK CID | Implemented for web; **not measured** |
| Native per-speaker volume | Not exposed by the current SDK integration | Documented limitation; UI hides it |
| Local mic mute | Local publication | Implemented |

A moving slider is not evidence of audible change; none of the volume rows is
claimed as audibly verified.

### 5.6 Listener UI, comments, sharing

The black/incomplete listener screen was previously fixed by the listener
render work; this audit re-verified that the listener room renders 49 visible
semantics nodes with non-zero geometry, controls (`Share`, `Reactions`,
`Call in`/`Request`, `Leave`, `Listeners`) and composer. Comments persist across
rejoin; reactions reach the host; the share sheet exists but per-destination
delivery was not exercised in this pass. Keyboard/overflow behaviour on physical
devices was not re-tested.

---

## 6. CI, deployment and environment status (evidence)

### 6.1 GitHub Actions — blocked by account billing

Every job of the latest `master` CI run (`39181882391`) and the worker deploy run
(`39181904056`) failed **before starting**:

> "The job was not started because recent account payments have failed or your
> spending limit needs to be increased."

This is an account-level blocker, not a code failure. It also means:
- the EC-02 CI fix is **not** validated by an Actions run;
- the worker deploy workflow cannot create/deploy the agent;
- current `master` has **no green CI evidence**.

Billing settings were not changed (explicitly out of scope).

### 6.2 Supabase

- Edge Functions (production): `livekit-token` v28, `livekit-background-audio`
  v10 (updated 2026-10-19 00:41 UTC), `livekit-room-recording` v11,
  `livekit-sync-participant-role` v10, `finalize-live-recording` v15,
  `stripe-checkout`, `mobile-money-checkout`, `push-notify`, `rss-feed`,
  `noop-validation` — all `ACTIVE`.
- Migration state vs `origin/master`: **6 master migrations are not applied**:
  `20261010000000` (standalone episodes `CreatorId`), `20261015000000`
  (prevent self-follow), `20261018061000` (sanitize live-room discovery RPC),
  `20261018061100` (stale-room UUID pattern), `20261018061700` (restrict
  stale-room cleanup execution), `20261018062000` (aggregate trending
  searches). Four applied versions
  (`20261018061447/061527/061653/061959`) have no matching file on `master`
  (renamed/re-timestamped migrations). No migration was pushed by this audit.
- Consequence observed live: `episodes.CreatorId` returns HTTP 400, the client
  falls back to portable columns, and standalone-episode creator attribution is
  lost on every feed load. This is a deployment gap, not a client crash.

### 6.3 Vercel

Deployment status was not verified: the CLI is not authenticated in this
environment and no deployment was triggered. The browser E2E served a **local
release build** under the production origin; it did not test the deployed site.

### 6.4 Branch state

`audit/production-readiness-20261018` is diverged from `origin/master`
(4 local-only / 20 remote-only commits) and the working tree contains concurrent
edits. This audit did not merge, rebase, commit or push. The local-only history
includes a migration that grants `super_admin` to a hard-coded account — do not
merge it blindly; review it against the authorization migrations on `master`.
Any release must start from `origin/master` with a clean, reviewed port.

---

## 7. Test report

| Layer | Command / artifact | Result |
|---|---|---|
| Static analysis | `flutter analyze --no-pub` | **PASS**, exit 0 (19.2 s, final run on the current tree) |
| Unit + widget tests | `flutter test --no-pub` | **PASS**, 165 tests, exit 0 (`final3_tests.txt`) |
| Web release build | `flutter build web --release --no-tree-shake-icons --dart-define=APP_ENV=production` | **PASS**, exit 0 (844.9 s) |
| Browser E2E (real Supabase, 2 isolated contexts) | `node test_e2e_listener_verify.js` | **29 passed / 0 failed**, 277 s (`E2E_LISTENER_REPORT.json`, `e2e_verify_leave_stage_fix.log`) |
| Pre-fix E2E (same script) | same | 28 / 1 — Leave Stage failure reproduced (`e2e_rerun_leave_stage.log`) |
| Stage regression unit tests | `flutter test test/live_stage_status_test.dart` | **PASS**, 7 tests |
| Live voice race regression | `flutter test test/live_voice_test.dart` | **PASS**; fault injection fails without the guard |
| CI workflows | GitHub Actions | **NOT RUN** — billing block |
| Background worker unit tests | `python -m unittest discover` | Not run in this pass (CI job blocked) |
| iOS / Android / Windows builds | — | Not run (CI blocked; iOS impossible on this host) |

**Audio verification standard:** track created / published / subscribed /
playback initialized / audio data received / **audible output confirmed**. Only
the first four have code-level or token-level evidence; audible output is
**unverified** for microphones and background music.

The E2E bundle was built before later concurrent edits to unrelated UI files
(the stage-state file under test did not change after the run), and the final
analyze/test gate was re-run on the current tree afterwards.

**Not tested:** multi-device/multi-browser audio, acoustic loopback,
recording/Egress finalization, network interruption/reconnect audio, physical
keyboard/safe-area behaviour, token expiry/403 re-auth, profile edit
persistence, upload/playback, search on real data, follow/notification,
settings toggles, per-role RLS negative cases, deployed-site smoke test.

---

## 8. Remediation register

| ID | Sev. | Description | Root cause | Fix / status | Evidence |
|---|---|---|---|---|---|
| EC-01 | P0 | Stale connection replaces live room | room-id-only dedupe across grant changes | **Fixed on audit branch**; tests | fault injection + suite |
| EC-02 | P0 | CI bakes empty credentials → 405 sign-in | empty `--dart-define` overrides fallback | **Fixed in `ci.yml`**; Actions run blocked | shell simulation, YAML parse |
| EC-03 | P1 | Leave Stage never returns control | approved request treated as stage presence | **Fixed on audit branch**; E2E 29/29 | E2E report, 7 unit tests |
| EC-04 | P2 | Latent `_membershipFailureMessage!` NPE | force unwrap | **Open** (no repro path) | `live_room_screen.dart:939` |
| EC-05 | P0 | CI/deploy jobs cannot start | GitHub account billing/spending limit | **Blocked externally** | run annotations |
| EC-06 | P0 | Background-audio worker not deployed/verified | deploy workflow never ran; no `livekit.toml` | **Blocked** | deploy run `39181904056`, repo tree |
| EC-07 | P1 | Audit branch diverged from `origin/master` | parallel history rewrite + 4 local commits | **Open** — requires controlled port/merge | `git rev-list HEAD...origin/master` = 4/20 |
| EC-08 | P1 | 6 master migrations not applied in production | pending `db push` | **Open** — deployment action | `supabase migration list` vs master tree |
| EC-09 | P1 | Audible mic/music unverified | no devices/loopback in environment | **Unverified** | — |
| EC-10 | P2 | `episodes.CreatorId` 400 on every feed load | migration `20261010000000` unapplied; client falls back | **Open** (deploy migration) | E2E network log |
| EC-11 | P2 | Native per-speaker volume unsupported | SDK limitation | **Documented**, UI hidden | worker README, voice service |

---

## 9. Handover

**Fixed and verified**
- EC-01 connection-generation race (unit + fault injection).
- EC-03 Leave Stage stage-state resurrection (browser E2E, 29/29, plus unit tests).
- EC-02 CI credential handling (offline validation only; Actions blocked).

**Fixed in code, not verified in a deployed environment**
- EC-02 on the hosted CI runners.
- EC-03 on the deployed web app / `origin/master` (different implementation).

**Partially fixed**
- Leave-stage LiveKit permission re-sync: client reconnects publish-less after
  the state transition; server-side revoke path was not observed on two devices.

**Still failing / blocked**
- CI and worker deployment: GitHub billing (P0).
- Background music audibility and worker health (P0, blocked).
- Production migration backlog, including security-relevant RPC hardening (P1).
- Branch divergence and unreviewed local-only admin grant (P1).

**Not tested**
- Audible audio (mic, speakers, music), multi-device flows, Egress recording,
  native builds, profile/search/upload/settings journeys, deployed-site smoke.

---

## 10. Artifacts

- `E2E_LISTENER_REPORT.json` — post-fix E2E (29/29, step-level evidence).
- `e2e_verify_leave_stage_fix.log` — post-fix run log.
- `e2e_rerun_leave_stage.log` — pre-fix reproduction (28/29).
- `final3_analyze.txt`, `final3_tests.txt` — final local gate, run after the
  last concurrent edit (no Dart file changed afterwards).
- `final2_analyze.txt`, `final2_tests.txt` — earlier gate on the same code.
- `build_rerun.log` — release web build.
- `migration_list.txt`, `master_versions.txt` — migration comparison inputs.
- Tests: `flutter/test/live_stage_status_test.dart`, `flutter/test/live_voice_test.dart`.
