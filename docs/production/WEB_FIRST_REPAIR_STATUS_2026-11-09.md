# EcoCast web-first audit repair status — 9 November 2026

> **Historical snapshot — superseded 10 November 2026.** Use [the current application audit and release gates](FULL_APP_AUDIT_2026-11-10.md) for the integrated repair scope, validation state and deployment dependencies. The 242-test count and production observations below describe the earlier run. Three subsequent security migrations are applied and five additional SQL migrations remain pending; final verification and hosted-service checks are tracked in the current report. Payments are now explicitly authorized in scope; the former no-payment-modification restriction no longer applies.

**Branch:** `fix/general-audit-security-release-20261109`  
**PR:** [#84](https://github.com/Gogovai/EcoCast/pull/84)  
**Release:** draft, not merged into `master`  
**Current scope:** Flutter Web + Supabase + LiveKit, including the now-authorized Stripe/Paystack/Mobile Money and wallet/ledger safety repairs described in the superseding report. Do not begin Android/iOS releases or modify Play Store or GitHub Actions. The remaining sections retain the 9 November historical snapshot.

## Deployed and verified

1. **Supabase public RSS function v18:** Removed columns `OwnerEmail` and `OwnerName` from its anonymous query, filters `IsPublic=true`, rejects malformed podcast IDs, and emits `/podcast/:id` instead of `/show/:id`.
   - Verified with a real HTTP GET for public show 32 from the database's outbound HTTP extension: **HTTP 200, RSS XML, correct public link, no owner tag or private field keys**.
2. **Supabase atomic recording review migration:** `20261109100823_atomic_owner_live_recording_publication_20261109.sql` applied.
   - Owner-only, row-locking function `public.save_live_recording_review` publishes the episode and optional parent show in a **single database transaction**. Authenticated EXECUTE yes, anonymous EXECUTE no.
   - The expanded SQL privacy regression block ran successfully in production.
3. **Supabase LiveKit background audio v21:** Increased bounded cold-worker confirmation window and returns `audio_agent_not_ready`, `retryable=true` rather than silently claiming music is audible. Deployed; **real listener playback not verified**.
4. Previous security migrations remain applied: public-table TRUNCATE removed, public discovery privacy enforced, sensitive profile/publisher fields restricted, and private `recording-drafts` bucket created.

## Automated web QA completed in cloud

Flutter 3.47.6 / Dart 3.13.5: **242 tests pass**, analyzer reports no issues, and the production web release build succeeds. The generated `flutter/pubspec.lock` now includes the required crop/image packages. Five Deno recording-recovery tests, eight web-push behavior tests and thirteen Python audio-worker tests pass. Both finalizer source mirrors match; live SQL privacy assertions pass in a read-only transaction. See [cloud QA evidence and remaining integration limits](CLOUD_WEB_QA_2026-11-09.md).

## Committed but not deployed as a coordinated web release

- Clean Flutter web paths using `usePathUrlStrategy`; OAuth callback and reset email redirect targets aligned with those paths. **Supabase Auth allowlisted redirect URLs and real browser login/restore must still be verified**.
- Direct auth links have safe Back destinations when no navigation stack exists; existing pushed navigation still returns to its previous page.
- Share links for audiobooks use `/audiobooks/:id`; `/post/:id` loads a real community post by ID. Unknown pages and malformed numeric IDs show friendly invalid-link messages.
- The editor uses the new atomic Supabase review RPC and verifies owner-selected destinations. Each publication attempt copies the private source to a fresh public path; it never substitutes a same-sized existing file or deletes media after an ambiguous response. Retained private sources and unused public copies require coordinated server cleanup.
- An authenticated creator's editor visit copies legacy publicly hosted unpublished audio into owner-only private storage and conditionally updates the episode locator. It preserves the original because a concurrent publication may still reference it. **Opening the editor does not revoke the old public URL.** The cleanup warning persists after reload; coordinated server/support cleanup must verify references before removing the original.
- Finalizer retries recognize both legacy public-URL GUIDs and private-locator GUIDs, scope every recovery lookup to the creator, and stop on failed or ambiguous lookups. This avoids duplicating a previously finalized episode or moving its existing audio during rollout.
- Egress startup refuses any bucket other than `recording-drafts` and stores the bucket name with recording metadata. Older Egress jobs still look up legacy `audio` files.
  **Do not deploy this code until `LIVEKIT_EGRESS_S3_BUCKET=recording-drafts` and S3 write access have been tested with a LiveKit host+listener.**
- Web Firebase messaging worker suppresses duplicate auto-displayed FCM notifications, validates click URLs to the local origin, reads FCM-wrapped routing data, prevents Firebase's second click handler, and returns the data-only display promise.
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
recording editor to create a private review copy. The original remains public
even after that step. A coordinated server/support operation must verify all
references and in-flight publication state before deleting the original, then
verify the episode locator, destination object, and public URL revocation.
Do not attempt direct SQL updates of storage.objects, and do not infer that
a draft is private just because the episode row is unpublished.

## Still blocking release

1. **Production finalizer still version 28 (old public audio and implicit podcast association).** Coordinate replacement with the reviewed web frontend and tested private Egress, not independently.
2. **One existing unpublished episode still references an existing public audio object.** The owner-only private review-copy path is in code but not live and intentionally preserves the public original. Do not claim the file secured until coordinated cleanup completes and the public URL no longer works. Supabase Storage public CDN may retain cached responses temporarily.
3. **Vercel latest READY production deployment remains pre-merge**, GitHub checks report Vercel build-rate-limit failures, and the API previously denied preview creation with HTTP 403. The Netlify preview returned HTTP 401 during an unauthenticated infrastructure probe. Hosting and preview permissions must be resolved.
4. **Worker/FCM web integration and end-to-end Auth flows** cannot be proven by unit tests. Run real Chrome host and separate-listener tests with test accounts. Shared Desktop was unavailable in this cloud session.
5. **Supabase advisor backlog** (SECURITY DEFINER visibility, RLS init plans, overlapping permissive policies, unused indexes) must be audited against each query/permission model. Do not revoke public discovery functions or drop indexes blindly. Enable Auth leaked-password protection in project settings where available. The latest security-only check returned 139 warnings; details are in the cloud QA report.
6. **Licenses and catalog assets for audiobooks** are not available. The display is identified as preview, not production audio playback.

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

That script creates a **new isolated worktree**, verifies both finalizer source mirrors, runs pinned Deno TypeScript/recovery checks and JavaScript behavior checks, then runs `flutter pub get`, `flutter analyze`, the complete `flutter test` suite, `flutter build web --release`, optional Python LiveKit worker tests, and **only on success** commits/pushes `flutter/pubspec.lock` if changed. It requires Node/npm for the pinned Deno runner. It never force-pushes or edits `master`.

After QA, test in Chrome: full signup/reset/OAuth, direct clean links and refresh, Discover/Library, Creator Studio, LiveKit audio/recording from two users, draft migration to private, publishing three destination types, correct RSS and service-worker push. Verify exact deployed SHA and maintain rollback for paired frontend+finalizer release.

**Do not merge the PR or deploy the new finalizer/Egress until the paired frontend is verified.**
