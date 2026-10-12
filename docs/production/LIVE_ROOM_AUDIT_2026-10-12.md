# EcoCast Live Room Production Audit — 12 October 2026

## Scope

Reviewed creator/listener room entry and exit, persisted host authorization, listener membership, LiveKit token/audio connection flow, background music publication, Egress mixed recording, recording finalization, and creator controls. This audit covers source changes on PR #8; it is not evidence of a completed production smoke test.

## Code fixes on this branch

- Derive creator controls from the persisted room owner rather than trusting a route argument.
- Prevent listener layouts from opening creator-only controls.
- Require successful listener membership before connecting listener audio; separate best-effort stale stage-request cleanup from membership.
- Show a retryable entry error and preserve the failure reason instead of leaving a listener in a partially connected room.
- Stop/finalize server-side mixed Egress recording before the host ends the room, stop background audio, and retain retry paths when finalization fails. New recordings use MP3 for broad native/web playback compatibility; duration is derived from Egress start/stop timestamps when the client does not provide a valid duration.
- Use the actual MIME type for local fallback uploads and prevent release builds from silently recording only the host microphone when mixed Egress is unavailable.
- Remove the legacy control-panel microphone-only recording toggle; it now directs creators to the main room recording control.
- Correct session extension scheduling and invoke the room-ending flow at the two-hour limit.
- Authenticate background-audio control packets with HMAC, bind them to the correct room, reject stale/replayed commands, restrict audio downloads to the EcoCast Supabase project's public audio bucket, cap downloads at 25 MB, reject redirects, and decode a local file.
- Restrict LiveKit tokens to microphone publishing and synchronize stage promotions/demotions with server-side participant permissions so demotion revokes publishing rights and unpublishes tracks.
- Scope recording-finalizer idempotency to the exact uploaded storage path, so a second recording in the same room is not incorrectly treated as a retry of the first.
- Prevent invalid room deep links from silently falling back to a different active hosted room.
- Roll back optimistic room music state if the server rejects publication.
- Hide native per-speaker volume sliders because native per-track gain is not implemented; the UI states the limitation rather than pretending the slider works.
- Add unit tests for agent packet parsing, signatures, and audio URL validation.
- Persist generated LiveKit agent configuration during first-time creation and wait for readiness.

## Verification evidence

- GitHub Actions runs continue to fail before any job steps execute. Recent job snapshots report steps as null; therefore Flutter analysis/tests/builds, Edge Function checks, and worker tests are not verified by CI.
- Workflow retry requests were accepted, but subsequent runs again failed before steps. This is a runner/workflow execution blocker, not a passing test result.
- Supabase previously reported livekit-background-audio and livekit-room-recording active at version 3. This does not prove the new branch code is deployed.
- Recent production Edge Function logs previously showed successful livekit-token calls but no recent calls to livekit-background-audio or livekit-room-recording.
- No verified real-room test is available showing a creator and a remote listener hearing host speech, invited speaker speech, and background music, followed by a finalized playable mixed recording.

## Release blockers

### Critical

1. Restore functioning CI execution and obtain green results for Flutter analyze/tests, web and native builds, Edge Function checks, and Python worker tests/container build.
2. Deploy in compatibility order: deploy and verify the LiveKit background-audio worker first, then deploy its matching signed-command Edge Function. Deploy the participant-permission sync and microphone-only token changes before rolling out the client. Verify worker registration and healthy logs. Do not paste secrets into issues or chat.
3. Verify Egress storage credentials, endpoint, bucket, permissions, start/stop lifecycle, object upload, retry behavior, and episode finalization.
4. Run a real two-device creator/listener test on separate networks. Verify host and guest audio, background music, mute/unmute, stage approval/demotion, reconnects, and playback of the final mixed recording.
5. Test room ending, interrupted recording finalization, duplicate end taps, and recovery after network loss against real Supabase data.

### Known limitation

- Native per-speaker volume control is not implemented; it is hidden and explicitly labelled unavailable on native. Do not advertise this capability for native builds until a supported gain implementation is added and tested.

## Release decision

**Not yet cleared for production.** Source fixes are available for review, but CI has not executed successfully, deployment of the reviewed code is unverified, and creator-to-listener end-to-end audio/recording has not passed a real-room test. “100% production-ready” cannot be claimed until those external checks pass.