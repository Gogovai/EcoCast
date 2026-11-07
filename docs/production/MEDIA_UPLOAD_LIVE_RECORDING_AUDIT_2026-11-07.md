# EcoCast Web — Episode Upload, Live Recording and Room Music Audit

**Date:** 2026-11-07  
**Branch:** `fix/web-profile-privacy-rpc-20261107` — draft PR #77; **not merged**.  
**Release state:** **HOLD** — remote code repairs are committed, but Flutter web/browser E2E and LiveKit worker deployment are unverified.

## Diagnosed and repaired in branch

1. **Valid MP3 rejected as unsupported:** Flutter Web file selector may return a `blob:` URL via `XFile.path`. The episode provider previously stored `file.path` and later extracted the last `.` segment to choose its Storage extension, yielding an invalid extension. Use `file.name` and validate accepted extensions before reading/retaining the bytes. Added picker regression tests using `XFile.fromData` with `Sunday Sermon.MP3` and a rejected `.exe`. Episode thumbnail and podcast cover/banner filename handling were also corrected. This code is not yet compiled or browser-tested.
2. **Room backdrop mislabeled:** The repository previously renamed unsupported images (including HEIC) to `.jpg` without transcoding. It now rejects non-JPG/PNG/WebP formats and empty/over-10-MB backdrops instead.
3. **Premature Egress finalize:** A 202 `pending` stop response includes a reserved path, not a completed upload. Host recording controls now keep a recovery/retry state until Storage has a finished object; Egress errors cannot masquerade as a successful episode. Recording MIME and extension are mapped explicitly. Added Safari MP4 support for development-only local capture; production requires mixed Egress.
4. **Public publication without creator review:** `finalize-live-recording` previously inserted `IsPublished=true`, `Status=published` even though the UI promised an edit/review step. Both mirrored source files now insert `IsPublished=false`, `Status=draft`, `PublishedAt=null`. **Deployed live Supabase Edge Function version 28**, `verify_jwt=true`; fetched and verified source settings. No recording E2E executed.
5. **Editor false success / ownership:** Recording editor now verifies authenticated creator on load and update, requires an updated row, and preserves first publication timestamp on re-edits.
6. **Worker could fail on startup:** LiveKit Python `Room.on('data_received', ...)` accepts a synchronous listener, not an `async def` event handler. The agent now registers a sync wrapper and schedules/tracks asynchronous signed music commands. In-flight tasks are cancelled before teardown, cancelled downloads clean temporary files, and failed playback cleans its new temporary file. Added Python regression test. **Worker source is NOT deployed** to LiveKit Cloud. The GitHub deploy workflow targets `master`; CI runners currently fail.
7. **Background music duplicate/incorrect type:** Both music upload UIs enter busy state before the file chooser, reject unsupported extensions instead of silently using MP3, and clear busy state on cancellation/error.
8. **Host End bypassed recording stop:** Creator host layout previously directly called `endLive` before invoking exit handling, skipping mixed Egress finalization and LiveKit close and sometimes showing an extra exit chooser. Settings had the same bypass. Both now delegate to the parent screen's coordinated `_endHostRoom` implementation, which stops recording, ends the room, disconnects LiveKit and retries recovery. Automatic finalization now requires a real positive episode ID. `end_live_room` application-level failure is no longer treated as success.

## Read-only live production evidence

- The public `audio` bucket accepts `audio/mpeg` (MP3), along with other approved audio MIME types; it has a 300-MB bucket limit. The private `premium-audio` bucket permits `audio/mpeg` with a 200-MB limit. The episode form enforces 200 MB.
- Storage policies permit signed-in users to insert within their own first folder, consistent with `{user-uuid}/...` object keys. The production DB has existing MP3, background-music and Egress-labeled audio objects, but that does **not** establish a current successful live recording.
- Production had 97 ended live rooms, six ended rooms still flagged as recording and two ended rooms still flagged as playing music. Applied a narrowly scoped **data-only** production update to set both indicators false for the eight ended rooms; re-queried and verified **0 stale recording flags and 0 stale playing flags**. No audio files or `RecordingMetadata` were modified.
- Ended room `PublicId=204` still has `egress_active=true` metadata from 2026-10-20 with no matching audio object in Storage. This may indicate an abandoned job or failed upload; the metadata is preserved. **Do not assume a remote Egress process remains active based on stored metadata alone.** Requires LiveKit service inspection/recovery.
- The live `end_live_room` and `end_stale_rooms` DB functions did not clear recording/music flags on end. Its invariant was **APPLIED** in live migration `20261107064305_enforce_ended_live_room_media_state`, and a read-only check verified the trigger exists with zero ended-room recording/music flags. Its interactions with live start/stop/heartbeat still need real two-participant E2E validation.

## Not yet verified or blocked

- **Flutter/Chrome:** No `flutter analyze`, new unit-test run, release web build or authenticated real-browser upload was possible from GitHub/Supabase connectors. The latest code must pass the new and existing test suite before the draft PR can merge.
- **LiveKit Cloud worker:** The corrected Python agent is only committed; its deployed version/health cannot be verified with existing connectors. The LiveKit agent deployment workflow and GitHub Actions runner provisioning need repair/availability before any rollout.
- **Mixed-room Egress:** Actual host/guest/background-audio mix, stop, object upload, MP3 playback, draft episode creation and creator publish require a real test room and service credentials. No test room or paid transaction was created in production.
- **Draft audio privacy:** Draft recording database rows are owner-visible under episode RLS, but their objects still use the public `audio` Storage bucket, so anyone possessing the direct URL can retrieve the audio. A private draft-storage plus publish-promotion design must be implemented and staged before promising confidential unpublished recordings.
- **Database staging:** Supabase demanded cost confirmation for a development branch. No staging branch was provisioned or charge accepted. Other pending privacy/feature parity/financial migrations remain unapplied.
- **Payment/API keys and non-web releases:** unchanged/deferred at the user's request.

## Recommended reproducible validation for the later VS Code phase

From `flutter/`: `flutter pub get`, `dart format --output=none --set-exit-if-changed lib/features/creator/episode_upload_provider.dart lib/features/live lib/repositories/live_host_repository.dart`, `flutter analyze`, `flutter test`, `flutter build web --release --no-tree-shake-icons` (with the project's usual non-secret web environment configuration). From `services/livekit-background-audio/`: install pinned Python dependencies in an isolated environment and run `python -m unittest test_agent.py` and `python -m py_compile agent.py`.

Web E2E checklist: upload an ordinary `.mp3` (including uppercase `.MP3`), verify network request MIME `audio/mpeg`, publish then play; test rejected non-audio file; test images; start live host with second listener, publish host-selected music and verify listener hears it, volume/play/pause; start mixed Egress, include speaker and music, stop while upload pending, ensure final draft appears and only publishes after creator action; test ending via both host controls and settings, reconnect/refresh and retry, and check no stale room flags or orphaned LiveKit participants.

**Never mark this PR production-ready solely on the checks above; they are an execution plan, not passing test results.**

## Verified later on 2026-11-07

- The previously staged ended-room invariant is **deployed** as migration `20261107064305`; the canonical SQL was committed to the Flutter migrations directory. Production currently has zero stale ended-room media flags. Historic Egress metadata was preserved.
- Applied separate migration `20261107064723` for two missing indexes on empty podcast-review/settings tables; both were verified and the corresponding Supabase performance warnings disappeared.
- Flutter live stage invitation Accept/Decline and comment/seat layout corrections are committed to the draft branch, **not yet compiled or browser-tested**. See [WEB_RELEASE_HANDOFF_2026-11-07.md](WEB_RELEASE_HANDOFF_2026-11-07.md).

## Standalone episode upload incident — 2026-11-07

- User reported an episode-upload failure during local Chrome E2E. Verified in live PostgreSQL that `trigger_enqueue_episode` calls `public.enqueue_for_moderation()` after every episode insert. Its previous implementation resolved moderation `creator_id` **only** through the episode's parent podcast; standalone uploads have `PodcastId = NULL` and failed with SQLSTATE `23503`, `moderation_content_owner_missing`. Live Postgres logs contained this exact error in the investigation window.
- **Applied and verified** migration `20261107182641_fix_standalone_episode_moderation_owner`. When `PodcastId IS NULL`, it uses the episode's RLS-protected `CreatorId` and regards an otherwise-published standalone episode as public for its existing moderation state calculation. For linked episodes, the original parent podcast owner and publication checks remain unchanged. It keeps the original `SECURITY DEFINER` and locked `search_path` settings.
- Read-only post-migration verification confirms the standalone branch, creator fallback and public visibility branch are present and the episode trigger is still registered. This verification is **not** an authenticated end-to-end upload test.
- The episode Storage buckets and uploader already agree on MIME types and signed-in first-folder ownership. Do **not** loosen ownership/RLS policies to compensate for a failed upload. The app must be signed in as a `creator` or `admin` to satisfy the existing `episodes_insert_own` RLS policy.
- At this checkpoint, `episodes` has 0 rows while `audio` contains 40 objects and `thumbnails` contains 11 objects; do not delete any of these objects blindly, as they may be legitimate legacy/test assets or failed-upload remnants. Investigate ownership/references and use the Storage API before any authorized cleanup.
- **Owner retest pending:** refresh local Chrome, upload a small MP3, choose Standalone, publish; then repeat under an owned podcast. If error persists, collect the exact in-app banner and the request status/code from Chrome DevTools, without sharing tokens.

## Follow-up Flutter episode-form fixes — 2026-11-07

The owner reported further episode-upload errors but did **not yet provide the exact browser error banner/Network response**. The confirmed standalone `moderation_content_owner_missing` backend migration remains applied and verified. Subsequent Dart code fixes on PR #77 are **committed but not yet Flutter-analyzed/tested by the owner**:

- `EpisodeUploadState.copyWith` gained `clearProgress`; changing the selected audio, thumbnail, destination or removing media clears a stale prior error. Previously `progress: null` never cleared the existing state because the copy method used `progress ?? this.progress`.
- `EpisodeUploadNotifier.saveDraft` explicitly transitions from `savingDraft` to `idle` after persistence, preventing a permanent blocking progress overlay; concurrent draft/save and publish requests are rejected.
- Both the form's success heading and notifier's message now distinguish **published**, **scheduled** and **saved as draft** outcomes; a private episode is not mislabeled as already public.
- `SupabaseEpisodeUploadRepository` calls the deployed authenticated `is_creator()` RPC **before uploading media** in both `saveDraft` and `publish`. This prevents listener-role accounts from transferring large files and only then being rejected by `episodes_insert_own` RLS. The RPC's EXECUTE privilege was read-only verified for `authenticated` and not `anon`. No RLS loosening or media deletion occurred.
- Regression tests added to `flutter/test/episode_upload_progress_test.dart`: stale-error recovery, draft progress completion, draft/scheduled outcomes, unsigned-in upload preflight, prevention of repeated submit taps and ignoring late broadcast progress. These tests still require local execution.
- The notifier now tracks in-flight draft/publish operations and ignores late progress events that would otherwise reopen an already-completed saving/uploading overlay. A separate negative authorization test for a valid JWT without creator status still requires a staging auth fixture or authenticated browser verification.

**Local sync caution:** The VS Code worktree `D:\\Projects\\EcoCast-Validation` still has formatter-edited files from earlier successful validation. Back up and selectively restore **only** `flutter/lib/features/creator/episode_upload_provider.dart`, `flutter/lib/features/creator/episode_upload_page.dart`, `flutter/lib/repositories/episode_upload_repository.dart` and `flutter/test/episode_upload_progress_test.dart` from the newest remote repair branch; avoid a blind `git pull`/reset. Run Dart formatting on those four files, `flutter analyze`, the focused episode test, then full tests and a web release build. Browser login, standalone and podcast-backed MP3 upload, thumbnail and draft/schedule verification are still release blockers.

## Public Discover and Creator Studio playback incident — 2026-11-07

**Observed:** Owner reported successful uploaded episode not appearing in Discover and an inert play control on the Creator page. Read-only production verification found one new standalone episode, PublicId 49, with `Status=published`, `IsPublished=true`, `IsPremium=false`, `PodcastId=NULL`, an `audio/mpeg` object in the public `audio` bucket and a PNG thumbnail. The episode passes `episodes_select_public`'s policy predicate. The MP3's *actual bytes/decodability* were not verified from this connector; Storage MIME metadata alone does not prove valid playback.

**Code causes and commits on draft PR:**

- Creator Studio's latest-episode row rendered a decorative play icon **without an `onTap` or playback callback**. It now exposes a real `IconButton` and calls `playEpisodeAndOpen` after resolving the published episode by its `PublicId` through `SupabasePodcastRepository.getPublishedEpisodeForPlayback`. That method fetches the audio URL and matching podcast (or a standalone stand-in), rather than using the metadata-only `StudioEpisode` row. This also supports older creator episodes not on the public latest-10 shelf.
- Discover's `newEpisodesProvider` previously cached a pre-publication empty/error result; successful publishing now invalidates the latest episodes and discovery shelves, and attempts a **best-effort** Studio refresh. The latter cannot roll back or report failure for a successfully published episode.
- The public standalone `getNewEpisodes()` feed previously treated optional creator-profile lookup failure as fatal. In production, the `profiles` table is selectable by `authenticated`, **not** by `anon`. When fetching the optional profile fails, the feed now retains the published standalone episode with the fallback display name rather than failing the shelf. **No profile grants or RLS rules were relaxed.**
- Regression tests added to `flutter/test/repositories/new_episodes_repository_test.dart`: anonymous profile-denial fallback, targeted standalone playback lookup by PublicId.

**Validation status:** GitHub changes have NOT been rerun through the local Flutter analyzer/tests/release build or browser since these new commits. Owner must selectively update `flutter/lib/repositories/podcast_repository.dart`, `flutter/lib/features/creator/creator_studio_page.dart`, `flutter/lib/features/creator/episode_upload_provider.dart`, and `flutter/test/repositories/new_episodes_repository_test.dart` in the isolated VS Code worktree (back up first). Run targeted tests, full analyzer/test, web release build, then Chrome end-to-end. Verify public Discover displays the newly published episode and both Discover and Creator Studio play real sound. If actual media playback still fails, collect sanitized browser Console/Network errors plus the object's status/content type; **do not** assume the MP3 bytes, duration or browser CORS were verified.

**No destructive data changes, policy broadening, production web deployment, merge or financial changes were made.**
