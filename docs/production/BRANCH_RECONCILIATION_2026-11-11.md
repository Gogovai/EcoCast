# EcoCast branch and Vercel reconciliation — November 11, 2026

**Repository:** `Gogovai/EcoCast`. **Base master reviewed:** `9bb2062a601fbe704b78bf77291c7528d28a56d7`. **Main branch:** `master`.

## Scope of the review

- Queried all **98 listed GitHub branches** (master plus 97 named branches), and compared each topic-branch head to master by GitHub commit comparison.
- Found eight open legacy PRs (#5, #9, #10, #11, #15, #16, #50 and #84). The recent user-approved feature fixes PRs #86–#92 are already merged into master.
- **Branch commits ahead of master do not necessarily represent missing fixes:** older branches have hundreds of intervening master commits and overlapping/superseded implementations. Unreviewed multi-file PR merges could restore obsolete UI, LiveKit transport or SQL authorization rules.
- This is a commit and changed-path inventory with focused code checks; **not** a full 98-branch Flutter regression-test or code-security certification. Do not falsely report every old commit as merged.

## Open PR reconciliation

| PR | Branch | Finding and decision |
|---|---|---|
| #5 | `feat/livekit-background-audio-publisher` | Legacy TypeScript-based LiveKit audio worker, 673 commits behind master; current master uses the newer Python LiveKit worker and v22 bounded-retry Edge Function. Do not replace active worker. |
| #9 | `design/reference-discover-cards` | Older October podcast/live card styling; current November design and description work is in master (PR #91). Reintegrate only separately identified missing requirements, not obsolete layout. |
| #10 | `fix/fortifycast-reference-cards` | Older Home cards design; overlaps current playback and discovery logic. Do not bulk merge. |
| #11 | `fix/fortifycast-card-consistency` | Older Discover/podcast cards, 666 commits behind; overlaps new description-card design. Do not bulk merge. |
| #15 | `fix/live-room-interaction-reliability` | Early October comment/repository/LiveKit reliability changes; compare individual missing bug fixes against newer Live code and tests before integrating. |
| #16 | `fix/live-room-stage-audio-admin-20261017` | Early October stage/admin/background-audio fixes; conflicts in purpose and files with newer stage controls and deployed audio. Requires feature-by-feature review and real host/listener QA. |
| #50 | `fix/profile-follow-counts` | Its SQL creates `get_followers`, `get_following`, and `search_profiles` counters. Master already has canonical production-matched `20261104151353_fix_profile_follow_counts.sql` and a more recent follow-count realtime refresh. Do **not** replay earlier duplicate SECURITY DEFINER functions. |
| #84 | `fix/general-audit-security-release-20261109` | Substantial November audit and security work (76 ahead, 45 behind master). Includes new security/UI/live-comment/recording modules and generated agent skills. **Requires selective security review and tests**; never merge wholesale without reconciliation. |

All old branches are **preserved**, with their commits accessible. Not closing, deleting, force-pushing, or merging them without the specific code integration and test evidence. An obsolete pull request can be closed as *superseded*, but that is not the same as merging its code.

## Concrete repository problem repaired

The master branch had eight mirrored Supabase function entrypoints (`flutter/supabase/functions/` and `supabase/functions/`). Seven pairs were identical. **`livekit-background-audio/index.ts` was stale in the root copy**, and its imported `dispatch_retry_policy.mjs` helper did not exist there. This would fail the existing `cmp` gate in `.github/workflows/ci.yml` if CI jobs were allowed to execute.

The reconciliation commit:
1. Copies Flutter's v22-compatible background-audio Edge Function entrypoint byte-for-byte into the root `supabase/functions/livekit-background-audio/` mirror.
2. Mirrors the `dispatch_retry_policy.mjs` module to the root path.
3. Extends CI's mirror check to include the helper, preventing a repeat of this error.

This change **does not redeploy Supabase** or modify any recorded episode, role, payment, authorization or financial database rows.

## What is still blocking Vercel automatic deployment

The current connected Vercel team `team_pVE2RNgwtz3Rl0A1Xrf5DdUy` exposes `perfect-store` and `krle-website`, **not EcoCast**. The earlier EcoCast project ID documented in the repo and its previous preview return 404 in this connected team. A request to create/link `Gogovai/EcoCast` returned **403 permission denied**.

GitHub reports three Vercel checks failing at `?upgradeToPro=build-rate-limit`. This is an account build-rate limit, **not proof of a Flutter compile error**. GitHub Actions also reported failure for all six CI jobs with zero executed steps on recent commits. Neither can be fixed by pushing an unrelated empty commit.

- Account owner must open the correct Vercel team, grant access to the EcoCast project/Git integration, and resolve build-rate limits. Do not create duplicate production projects on another team.
- The existing repo-root `vercel.json` runs `bash build.sh` and serves `flutter/build/web`; root directory and environment configuration must be matched in the actual Vercel project.
- Inspect the deployed Git SHA and obtain **READY** for a production/preview deployment before saying auto-deploy works.
- Independently run `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build web --release --no-tree-shake-icons`, and device/browser smoke tests. A commit/merge is not proof of successful app execution.

## Local Windows checks

```powershell
cd D:\Projects\EcoCast
git status
git fetch origin
git switch master
git pull --ff-only origin master
npm test
cd flutter
flutter pub get
flutter analyze
flutter test
flutter build web --release --no-tree-shake-icons
```

If local uncommitted changes exist, stash or commit them intentionally **before** switching or pulling; do not force-reset the working tree. Browser background audio and LiveKit two-account playback require manual device testing.
