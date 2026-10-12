# EcoCast Live Room Production Audit — 12 October 2026

## Scope

Reviewed the current `master` implementation at `39dfbca22cb310b032d06cd4eff5a629803ccf96` and the deployed Supabase project `rxhtbajuimtfnjbqhfji`. Scope covered creator room entry/exit, listener room entry and stage controls, LiveKit audio tokens, background music publication, room recording, upload finalization, and the visible host/listener control paths.

## Verified from live services

- Supabase project status is `ACTIVE_HEALTHY`.
- Edge Functions `livekit-background-audio` and `livekit-room-recording` are active at version 3 with JWT verification enabled.
- The last 24 hours of Edge Function logs show 16 successful `livekit-token` requests (HTTP 200), but no calls to `livekit-background-audio` or `livekit-room-recording`. This means the new music/recording path has not been demonstrated by recent production traffic.
- GitHub Actions jobs repeatedly terminate before starting a runner: runner ID 0, no runner name, no steps. The failures therefore do not reveal whether the Flutter or agent tests pass.

## Issues found and addressed in draft PR #8

1. **Host UI authorization trusted route state.** `LiveRoomScreen` could retain the route's `isHost` flag instead of checking the persisted owner. The draft derives host status from the room owner on every entry.
2. **Creator controls were exposed through a listener notification.** The speaker-request snackbar in `PodbeanLiveRoomLayout` could open the creator control panel without checking the layout role. The draft gates those notifications to host layouts.
3. **Ending a room did not reliably stop/finalize server Egress.** The parent exit path only stopped the local recorder. The draft stops server recording, finalizes the uploaded mixed file, and pauses background audio before ending the room.
4. **Local fallback uploads used the wrong MIME type.** The parent uploaded every recording as `audio/webm`, including native MP4/M4A output. The draft uses the recorder's MIME type.
5. **Production could silently fall back to microphone-only recording.** The draft allows local-only fallback in development but refuses to start an incomplete recording in release builds when Egress is unavailable.
6. **Session extension canceled the end timers without rescheduling them.** The draft schedules a fresh warning/end window when the host extends.
7. **Background-audio control packets were not authenticated.** Any participant with LiveKit data-publish rights could forge the command payload. The draft signs server commands with HMAC and verifies them in the worker.
8. **The worker accepted arbitrary HTTPS URLs and relied on a remote URL as the audio source.** The draft limits downloads to the public Supabase `audio` bucket, enforces a 25 MB cap, rejects redirects, and downloads to a local file before decoding.
9. **First-time worker creation did not persist the generated `livekit.toml`.** The draft workflow opens a PR for the generated config and waits for agent readiness.
10. **Background-music state could remain optimistic after a rejected publish.** The draft restores the prior database values when the server-side command fails.

## Remaining production blockers

### Critical — must resolve before launch

- **CI is unverified.** The GitHub runner-allocation failure prevents tests/builds from running. Fix runner/job startup and get a green CI result for the draft PR.
- **The LiveKit worker is not confirmed deployed.** Run the worker deployment workflow after CI is green; confirm the agent is registered as `ecocast-background-audio` and inspect its startup logs.
- **Egress storage configuration is not end-to-end verified.** Test start, stop, upload, storage listing, and finalization using the configured S3-compatible Supabase Storage endpoint.
- **Real audio test is missing.** Use a creator and at least one remote listener on separate devices/networks. Verify host voice, invited speaker voice, music, mute/unmute, reconnect, and the final saved recording.
- **Native per-speaker volume is currently a no-op.** `_live_audio_volume_native.dart` discards volume changes while the UI still permits slider interaction. Implement a supported native gain path or disable and label this control as unavailable on native.
- **Legacy creator control-panel recording still uses client-side capture.** Confirm whether any active route can reach it; if so, route it through the same Egress lifecycle or remove the duplicate recording control.

### High — fix or explicitly test

- Listener room membership failures are logged and toasted, but the client still proceeds to connect audio. Confirm expected behavior and present a persistent retry/error state when membership fails.
- The initial room-entry error screen offers only “Go Back”; add a retry action and distinguish room lookup, membership, and LiveKit transport failures.
- Verify speaker approval/demotion keeps the LiveKit publish grant in sync with the database role, including reconnects.
- Test chat, reply persistence, reactions, gifts/credits, raise-hand requests, moderation, room-ended deep links, and host reconnects against real Supabase data.
- Review the host/listener/legacy control panels for duplicated recording and audio controls. They use different layout/token systems, which can produce inconsistent spacing, colors, and control behavior across mobile and web.

## Release decision

**Not production-ready yet.** Draft PR #8 addresses several code-level defects, but CI has not run and the worker, remote audio, and mixed recording have not been verified in a real room. Do not describe the live-room feature as production-ready until all critical blockers above have evidence of passing.
