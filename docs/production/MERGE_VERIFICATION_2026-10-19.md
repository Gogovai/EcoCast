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
