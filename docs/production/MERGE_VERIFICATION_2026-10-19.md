# Production Hardening Merge — 2026-10-19

**Purpose:** record what was merged into `master` after the forensic audit
(`FORENSIC_AUDIT_2026-10-19.md`), what was deliberately left out, the gates
that were run, and what still blocks a release.

---

## 1. What happened

The audit work was reconciled onto `origin/master` via a dedicated port branch
so that no divergent history was rewritten:

| Ref | Before | After |
|---|---|---|
| `origin/master` | `41cd725` | `728d536` (fast-forward, 6 commits) |
| `fix/production-readiness-20261019` | — | `c9be8a4`, pushed |
| `audit/production-readiness-20261018` | `4f9f61d` local | `708355d`, pushed (historical record) |

No force-push, no history rewrite. The audit branch's local-only lineage
(the parallel admin / creator-application feature) remains available there.

### Merged commits (master)

| Commit | Change |
|---|---|
| `d48db06` | **ci:** only pass non-empty `--dart-define` values (EC-02 — empty define caused HTTP 405 sign-in). pgTAP jobs on master were kept. |
| `f879b0c` | **fix(player,ambient):** real-engine-only playback, verified ad handoff with per-session cancellation, serialized engine loads; unavailable ambient sound stops playback instead of faking state; regression tests. |
| `b8e9e9b` | **fix(library,offline,network):** sync success only on acknowledged writes; partial/skipped sync status; loading/error/retry widgets; provider-owned notification router. |
| `232f45c` | **fix(live):** repairs the compile break (below) and stops fabricated stage stats: when telemetry is unavailable the stage renders “Stage details are unavailable.” and counts fall back to the room row's real value; `fallbackRoomStats` removed. |
| `c9be8a4` | **chore/docs:** QA scratch files ignored (incl. E2E reports containing short-lived LiveKit tokens); forensic audit committed. |
| `728d536` | **fix(live):** EC-04 — membership failure banner no longer force-unwraps a null message. |

### Critical finding during the port

**`origin/master` did not compile.** Commit `41cd725` passed
`fireImmediately: true` to `ref.listen`, which Riverpod 3 removed. A fresh
`flutter build web` from unmodified master would fail. CI never caught this
because GitHub Actions is billing-blocked (§4). Fixed in `232f45c`: the current
stage status is applied once per room via `ref.read`; `_syncStageAudio` is
idempotent, so promotion/demotion behaviour is unchanged.

---

## 2. Deliberately not merged

Kept on `audit/production-readiness-20261018` (`708355d`):

- **Admin / creator-application review feature** (`creator_applications_admin_page.dart`,
  `creator_application_repository.dart`, review migration, `super_admin` grant
  migration). A parallel feature stream; merging it blindly was explicitly
  warned against in the audit (hard-coded super-admin grant).
- **Live presence heartbeat migration** — parallel implementation; master's
  own migration set is the source of truth.
- **`resolveLiveStageStatus()` (EC-03 alternative).** Master's `41cd725`
  already ships the equivalent fix (pending-only stage mapping +
  `fix_live_stage_membership_history` migration). The audit-branch resolver and
  its 7 unit tests were not ported; master's version is covered by its own
  suite. The audit branch retains the fuller implementation if a follow-up
  wants self-only remote emits and rejected-state preservation.
- **`simulatedConnectHook` test seam and its one race test.** Master's
  `live_voice_service.dart` already fixes the EC-01 race with its own
  `_connectGeneration` guard; the seam existed only for the audit-branch
  implementation. The teardown-safety regression test *was* ported and passes
  against master's real provider seam (`backgroundAudioPublisherProvider`).

---

## 3. Verification run on merged master

| Gate | Command | Result |
|---|---|---|
| Static analysis | `flutter analyze` | **PASS** — "No issues found!", exit 0 |
| Unit/widget tests | `flutter test` | **PASS** — 148 tests, exit 0 |
| Environment | Flutter 3.47.6 stable / Dart 3.13.5 / Windows | — |

These are **local** gates. GitHub Actions has not run (§4), so there is no CI
evidence for `728d536` or any earlier commit.

---

## 4. Remaining release blockers (external)

1. **GitHub Actions is billing-blocked.** Every run fails before starting
   ("recent account payments have failed or your spending limit needs to be
   increased"). Until resolved: no CI gating, no worker deploy workflow.
2. **Background-audio worker not deployed.** The Edge Function is `ACTIVE`, but
   no `livekit.toml` exists for `services/livekit-background-audio` and the
   deploy run never started (§1). Music playback is unverified.
3. **Six master migrations are not applied to the linked production database**
   (incl. standalone-episode `CreatorId`, live-room discovery sanitization,
   stale-room restrictions, trending searches). Observable effect:
   `episodes.CreatorId` HTTP 400 on feed loads (EC-10). Also, four applied
   versions have no matching file on master (renamed migrations) — reconcile
   before any `supabase db push`, and review each migration first.
4. **Audible audio not verified on devices.** Mic capture, speaker output and
   volume controls were never measured acoustically (EC-09).
5. **Deployed-site state unverified.** Vercel CLI was not authenticated; the
   E2E ran against a local release build under the production origin.

Completing items 1–3 is dashboard/credential work that only the account owner
can do. Recommended order: fix GitHub billing → let CI run on `master` →
deploy the worker → review and push migrations → device audio pass → Vercel
deploy check.

---

## 5. Where the evidence lives

- `FORENSIC_AUDIT_2026-10-19.md` — full audit (EC-01…EC-11 register, E2E
  results, CI/DB evidence). Point-in-time record of the audit branch; see §2
  here for how each item is handled on master.
- `E2E_*` artifacts and QA logs are intentionally **not** committed (tokens /
  scratch output; see `.gitignore`).

---

## 6. Live audio and recording follow-up — 2026-10-20

Merged `fix/live-audio-state-truthfulness` into `master` without rewriting
history:

| Ref | Before | After |
|---|---|---|
| `origin/master` | `4e5ee5a` | `08d236e` (fast-forward) |
| `fix/live-audio-state-truthfulness` | `ef02041` | `08d236e`, pushed |

The branch had already reconciled an earlier `origin/master` (`4b869f0`); this
merge brought master's parallel live-room work (`4e5ee5a`) and the remaining
fixes together.

### Root causes fixed

1. **Approved speaker not audible.** The stage stream and live-stats stream
   subscribed to channel names that did not match the canonical room channels,
   and role changes could be missed between membership and speaker-request
   events. Both repositories now use the canonical channel names
   (`live-stage-status:<roomUuid>`, `live-stats-members:<roomUuid>`) and re-read
   membership before granting audio. On-stage listeners got real mic/unmute and
   Leave Stage controls, and reconnect is driven by the authoritative stage
   state (`forceReconnect`).
2. **`invalid token: revoked` on stage rejoin.** `livekit-server-sdk@2.10.1`
   minted LiveKit grants with `nbf: 0` and no `jti`. After
   `livekit-sync-participant-role` updated permissions, LiveKit revoked tokens
   whose `nbf` predated the update, so the next reconnect failed. `livekit-token`
   now re-signs the grant with `nbf = issuedAt` and a unique `jti` (the SDK
   2.15.4 behaviour) using `jose`.
3. **`HTTP 500: LiveKit did not return an egress ID`.** Egress was configured
   with Supabase's new-format storage keys, which Storage rejects for S3
   session authentication (`SignatureDoesNotMatch … session token should be a
   valid JWT token`). `livekit-room-recording` now supports
   `LIVEKIT_EGRESS_S3_MODE=session` (`access_key` = project ref, `secret` =
   legacy anon JWT, `session_token` = legacy service-role JWT), validates the
   mode/credentials, fails fast when Egress does not start, reports Egress
   status on failure, and keeps stop requests idempotent: while the upload is
   still pending it returns `202` so the client can retry, and it returns a
   meaningful error if Egress reports `EGRESS_FAILED`/`EGRESS_ABORTED`.

### Verification on merged master

| Gate | Command | Result |
|---|---|---|
| Static analysis | `flutter analyze` | **PASS** — "No issues found!" |
| Unit/widget tests | `flutter test` | **PASS** — 154 tests |
| Edge type check | `npx -y deno check --no-lock …` | **PASS** for `livekit-token` and `livekit-room-recording` |
| Live E2E (local release build, production origin) | `node test_e2e_listener_verify.js` | **31 passed / 2 failed** |

The two failures are the pre-existing participants-list name-display checks
(`e2e-listener` names not rendered in the card); they are unrelated to audio or
recording and were not changed here.

Live evidence from the final runs:

- Host audio reaches listeners (Web Audio peak 1.0); an approved speaker
  publishes a real track and the host receives it; mute drops the peak below
  0.01 and unmute restores it above 0.02.
- After the `nbf`/`jti` fix, leaving the stage and reconnecting succeeds with
  `canPublish=false` and remote host audio still audible — no `revoked` error.
- Mixed recording start/stop/finalize produced
  `EG_SeuAs3h4bTDs` / 104,227 bytes with `RecordingMetadata.egress_active=false`
  on the merged function; the preceding run produced `EG_WFPbnyKLVez4` /
  129,723 bytes. Three consecutive recording runs finalized successfully.

### Deployment state

- `livekit-token` and `livekit-room-recording` were deployed to project
  `rxhtbajuimtfnjbqhfji` from `flutter/supabase/functions` (the canonical copy;
  root `supabase/functions` mirrors are byte-identical).
- Egress secrets were set through `supabase secrets set --env-file` and are
  server-side only. Names: `LIVEKIT_EGRESS_S3_MODE`,
  `LIVEKIT_EGRESS_S3_SESSION_SECRET`, `LIVEKIT_EGRESS_S3_SESSION_TOKEN`. The
  older static S3 pair is inert in session mode. No secret values are recorded
  in the repository or this document. Credentials pasted into chat during
  debugging should still be rotated.

### Remaining blockers (unchanged)

- GitHub Actions is still billing-blocked; the new worker deploy workflow and
  the recording/token functions were verified by manual deploy, not CI.
- The background-audio worker is still not deployed, so live music remains
  unverified.
- Master's migrations remain unapplied to the linked production database.
- Audio was measured through Web Audio energy in headless Chromium; no physical
  device or acoustic pass has been performed.

