# EcoCast Live Room Production Audit — 12 October 2026

## Scope

Reviewed creator/listener room entry and exit, persisted host authorization, listener membership, LiveKit token/audio connection flow, background music publication, Egress mixed recording, recording finalization, and creator controls. This audit covers source changes on PR #8; it is not evidence of a completed production smoke test.

## Code fixes on this branch

- Derive creator controls from the persisted room owner rather than trusting a route argument.
- Prevent listener layouts from opening creator-only controls.
- Require successful listener membership before connecting listener audio; separate best-effort stale stage-request cleanup from membership.
- Show a retryable entry error and preserve the failure reason instead of leaving a listener in a partially connected room.
- Stop/finalize server-side mixed Egress recording before the host ends the room, stop background audio, delete the LiveKit room to disconnect listeners/speakers, retry transient Egress-stop/finalization errors, and preserve a post-room-end recovery attempt when the two-hour cap forces shutdown. New recordings use MP3 for broad native/web playback compatibility; duration is derived from Egress start/stop timestamps when the client does not provide a valid duration.
- Use the actual MIME type for local fallback uploads and prevent release builds from silently recording only the host microphone when mixed Egress is unavailable.
- Remove the legacy control-panel microphone-only recording toggle; it now directs creators to the main room recording control.
- Correct session extension scheduling and invoke the room-ending flow at the two-hour limit.
- Authenticate background-audio control packets with HMAC, bind them to the correct room, reject stale/replayed commands, restrict audio downloads to the EcoCast Supabase project's public audio bucket, cap downloads at 25 MB, reject redirects, and decode a local file.
- Restrict LiveKit tokens to microphone publishing and synchronize stage promotions/demotions with server-side participant permissions so demotion revokes publishing rights and unpublishes tracks.
- Scope recording-finalizer idempotency to the exact uploaded storage path, so a second recording in the same room is not incorrectly treated as a retry of the first. Add a partial unique index on non-null `episodes.Guid` and recover concurrent unique-key conflicts by returning the already-created episode. Keep the creator's stop control active if finalization fails so they can retry without starting a second recording.
- Correct PostgREST mutation keys and filters in recording finalization, and supply all required non-null podcast/episode fields discovered from the live schema.
- Require active room membership at LiveKit token mint time; a direct authenticated function call can no longer obtain a listener token without joining the room first. The token endpoint also rejects locked-room entry and active room bans.
- Route signed background-audio commands to the LiveKit participant identity (not its session SID), and preserve the server Egress MIME type and duration on recording finalization.
- Prevent invalid room deep links from silently falling back to a different active hosted room.
- Roll back optimistic room music state if the server rejects publication.
- Hide native per-speaker volume sliders because native per-track gain is not implemented; the UI states the limitation rather than pretending the slider works.
- Add the missing `live_room_members."IsForceMuted"` column (migration `20261012173749_add_live_room_force_mute.sql`) required by the existing host-state query and force-mute controls.
- Add unit tests for agent packet parsing, signatures, and audio URL validation.
- Persist generated LiveKit agent configuration during first-time creation and wait for readiness.

## Verification evidence

- GitHub Actions run [38291015903](https://github.com/Gogovai/EcoCast/actions/runs/38291015903) (CI, attempt 2) and [38291015580](https://github.com/Gogovai/EcoCast/actions/runs/38291015580) (background-agent workflow, attempt 2) still fail before any step starts. Every job reports `runner_id: 0`, an empty runner name, and `steps: []`; Flutter analysis/tests/builds, Edge Function checks, worker tests, and the container build are therefore not verified. This points to a GitHub Actions runner/account availability blocker rather than an observed application-test failure, but the exact account-side cause is not exposed by the available API.
- Verified active Supabase Edge Function versions: `finalize-live-recording` v12, `livekit-room-recording` v8, `livekit-token` v24, `livekit-sync-participant-role` v7, and `livekit-background-audio` v5. The deployed `finalize-live-recording` v12 source now exactly matches this branch, including concurrent unique-key recovery. The deployed recording, token, and participant-role functions also exactly match this branch. The `livekit-background-audio` v5 source is older and does not verify HMAC-signed commands; it has intentionally not been replaced until the matching agent is deployed. The `IsForceMuted` column and `UX_episodes_Guid_not_null` index are applied and verified; a live query found zero duplicate non-null episode GUID groups.
- The updated `livekit-background-audio` Edge Function has intentionally not been deployed yet: the currently running LiveKit agent must first be updated to verify signed command envelopes, or the old agent and new function would be incompatible. No `livekit.toml` is present in the repository yet, so the first-time LiveKit Cloud agent creation workflow must run successfully and generate its config before deployment can complete.
- Workflow retry requests were accepted, but both reruns again failed before runner assignment. No passing test result is available.
- Recent production Edge Function logs previously showed successful livekit-token calls but no recent calls to livekit-background-audio or livekit-room-recording.
- No verified real-room test is available showing a creator and a remote listener hearing host speech, invited speaker speech, and background music, followed by a finalized playable mixed recording.

## Release blockers

### Critical

1. Restore GitHub Actions runner execution and obtain green results for Flutter analyze/tests, web and native builds, Edge Function checks, and Python worker tests/container build. The current runs have no job steps or logs, so this cannot be repaired by changing application code alone; repository/account Actions availability or billing limits need to be checked.
2. Deploy and verify the LiveKit background-audio worker first, then deploy its matching signed-command Edge Function. The token and participant-permission functions are deployed; verify their authenticated behavior before rolling out the client. Verify worker registration and healthy logs. Do not paste secrets into issues or chat.
3. Verify Egress storage credentials, endpoint, bucket, permissions, start/stop lifecycle, object upload, retry behavior, and episode finalization.
4. Run a real two-device creator/listener test on separate networks. Verify host and guest audio, background music, mute/unmute, stage approval/demotion, reconnects, and playback of the final mixed recording.
5. Test room ending, interrupted recording finalization, duplicate end taps, and recovery after network loss against real Supabase data. The database now rejects duplicate non-null episode GUIDs; the client/server retry path still needs to be exercised end to end.

### Known limitation

- Native per-speaker volume control is not implemented; it is hidden and explicitly labelled unavailable on native. Do not advertise this capability for native builds until a supported gain implementation is added and tested.

## Release decision

**Not yet cleared for production.** Source fixes are available for review, but CI has not executed successfully, deployment of the reviewed code is unverified, and creator-to-listener end-to-end audio/recording has not passed a real-room test. “100% production-ready” cannot be claimed until those external checks pass.