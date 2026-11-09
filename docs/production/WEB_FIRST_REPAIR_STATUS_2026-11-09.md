# EcoCast web-first audit repair status — 9 November 2026

**Branch:** `fix/general-audit-security-release-20261109`  
**PR:** [#84](https://github.com/Gogovai/EcoCast/pull/84)  
**Release:** draft, not merged into `master`  
**Scope:** Flutter Web + Supabase + LiveKit. Do not begin Android/iOS releases or modify Play Store, Paystack, Mobile Money, or GitHub Actions.

## Deployed and verified

1. **Supabase public RSS function v18:** Removed columns `OwnerEmail` and `OwnerName` from its anonymous query, filters `IsPublic=true`, rejects malformed podcast IDs, and emits `/podcast/:id` instead of `/show/:id`.
   - Verified with a real HTTP GET for public show 32 from the database's outbound HTTP extension: **HTTP 200, RSS XML, correct public link, no owner tag or private field keys**.
2. **Supabase atomic recording review migration:** `20261109100823_atomic_owner_live_recording_publication_20261109.sql` applied.
   - Owner-only, row-locking function `public.save_live_recording_review` publishes the episode and optional parent show in a **single database transaction**. Authenticated EXECUTE yes, anonymous EXECUTE no.
   - The expanded SQL privacy regression block ran successfully in production.
3. **Supabase LiveKit background audio v21:** Increased bounded cold-worker confirmation window and returns `audio_agent_not_ready`, `retryable=true` rather than silently claiming music is audible. Deployed; **real listener playback not verified**.
4. Previous security migrations remain applied: public-table TRUNCATE removed, public discovery privacy enforced, sensitive profile/publisher fields restricted, and private `recording-drafts` bucket created.

## Committed but not deployed as a coordinated web release

- Clean Flutter web paths using `usePathUrlStrategy`; OAuth callback and reset email redirect targets aligned with those paths. **Supabase Auth allowlisted redirect URLs and real browser login/restore must still be verified**.
- Share links for audiobooks use `/audiobooks/:id`; `/post/:id` loads a real community post by ID. Unknown pages and malformed numeric IDs show friendly invalid-link messages.
- The editor uses the new atomic Supabase review RPC, verifies owner-selected destinations, checks existing public file size before retrying a copy, and checks the server state before compensating cleanup.
- Legacy publicly hosted unpublished audio is migrated into owner-only private storage on an authenticated creator's editor visit. **Until the owner opens the updated editor and the old file is gone, the old direct URL remains exposed.** A failed metadata update can be resumed without destroying private audio.
- Egress startup refuses any bucket other than `recording-drafts` and stores the bucket name with recording metadata. Older Egress jobs still look up legacy `audio` files.
  **Do not deploy this code until `LIVEKIT_EGRESS_S3_BUCKET=recording-drafts` and S3 write access have been tested with a LiveKit host+listener.**
- Web Firebase messaging worker suppresses duplicate auto-displayed FCM notifications, validates click URLs to the local origin, and registers its click event before importing Firebase.
- Audiobook listings are sample previews without licensed audio. The UI no longer claims that pressing Play adds playable audio to a queue. **Real audiobooks cannot be implemented without a licensed audio catalog.**
- Added/extended regression tests, refreshed SQL authorization tests, and a web-first Windows QA script.

## Existing exposed draft — attempted one-time remediation (not applied)

A read-only preflight confirmed exactly one unpublished episode with a public
audio object, no published episodes using that object, and a valid creator-owned
path. A restricted one-time maintenance function was deployed and its
non-destructive check returned HTTP 200. **The actual repair request was blocked
before execution.** The temporary function was then replaced by an inert HTTP
410 handler with JWT verification enabled (function version 2).

A follow-up SQL read confirmed **one public draft object remains** and the
private draft bucket remains empty. This is a **remaining production privacy
issue**; no migration or deletion can be claimed.

After the paired frontend/finalizer release, a signed-in creator can open the
recording editor, which performs the owner-only migration. Verify the episode
locator, destination object, old source deletion, and public URL revocation.
Do not attempt direct SQL updates of storage.objects, and do not infer that
a draft is private just because the episode row is unpublished.

## Still blocking release

1. **New branch needs Flutter analyzer, full test suite, and release web build**; the user's earlier 230 passing tests were on an older commit. Use `scripts/verify_audit_repairs.ps1`, now web-first (Android opt-in).
2. **Committed `flutter/pubspec.lock` is stale.** The latest source requires `crop_your_image` and `image`. Re-run `flutter pub get` with the newest branch and commit the generated lockfile only after successful web tests. The QA script supports `-CommitAndPushLockfile` to push it with fast-forward protection.
3. **Production finalizer still version 28 (old public audio and implicit podcast association).** Coordinate replacement with the reviewed web frontend and tested private Egress, not independently.
4. **One existing unpublished episode still references an existing public audio object.** The new owner-only migration path is in code but not live. Do not claim the file secured until an authenticated owner completes it and the public URL no longer works. Supabase Storage public CDN may retain cached responses temporarily.
5. **Vercel latest READY production deployment remains pre-merge**, GitHub checks report Vercel build-rate-limit failures, and the API previously denied preview creation with HTTP 403. The Netlify preview returned HTTP 401 during an unauthenticated infrastructure probe. Hosting and preview permissions must be resolved.
6. **Worker/FCM web integration and end-to-end Auth flows** cannot be proven by unit tests. Run real Chrome host and separate-listener tests with test accounts.
7. **Supabase advisor backlog** (SECURITY DEFINER visibility, RLS init plans, overlapping permissive policies, unused indexes) must be audited against each query/permission model. Do not revoke public discovery functions or drop indexes blindly. Enable Auth leaked-password protection in project settings where available.
8. **Licenses and catalog assets for audiobooks** are not available. The display is identified as preview, not production audio playback.

## Windows QA, web only

From PowerShell in `D:\Projects\EcoCast`, where Flutter is installed:

```powershell
git fetch origin
if ($LASTEXITCODE -ne 0) { throw "Git fetch failed" }
$script = Join-Path $env:TEMP "EcoCast-Web-Repair-QA.ps1"
git show origin/fix/general-audit-security-release-20261109:scripts/verify_audit_repairs.ps1 |
  Set-Content -Path $script -Encoding UTF8
if ($LASTEXITCODE -ne 0) { throw "Could not fetch QA script" }
powershell -ExecutionPolicy Bypass -File $script -RepoPath "D:\Projects\EcoCast" -CommitAndPushLockfile
```

That script creates a **new isolated worktree**, tests JavaScript syntax, runs `flutter pub get`, `flutter analyze`, the complete `flutter test` suite, `flutter build web --release`, optional Python LiveKit worker tests, and **only on success** commits/pushes `flutter/pubspec.lock` if changed. It never force-pushes or edits `master`.

After QA, test in Chrome: full signup/reset/OAuth, direct clean links and refresh, Discover/Library, Creator Studio, LiveKit audio/recording from two users, draft migration to private, publishing three destination types, correct RSS and service-worker push. Verify exact deployed SHA and maintain rollback for paired frontend+finalizer release.

**Do not merge the PR or deploy the new finalizer/Egress until the paired frontend is verified.**
