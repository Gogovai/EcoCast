# EcoCast LiveKit background-audio publisher

This service publishes the creator-selected background track into the **same LiveKit room** as a separate audio track. LiveKit subscribers receive that track alongside the creator microphone, so the listener hears both sources concurrently. Music playback and volume are driven by the existing `live_audio_rooms` columns:

- `Id` — LiveKit room name (the room UUID)
- `Status` — service publishes only while the room is live
- `BackgroundAudioUrl`
- `BackgroundAudioVolume` (0.0–1.0)
- `BackgroundAudioPlaying`

It intentionally does not play the file locally on each Flutter device; that would duplicate the music after the LiveKit track is published.

## Run

Requirements: Docker, a configured LiveKit server, Supabase URL and a server-only Supabase service-role key. Never put these secrets in Flutter or commit real values.

```sh
cp .env.example .env
# Set the real values in .env or the deployment secret store.
docker build -t ecocast-livekit-background-audio .
docker run --env-file .env --restart unless-stopped ecocast-livekit-background-audio
```

Deploy this as a persistent worker/container, not a Supabase Edge Function: it must keep a realtime LiveKit participant connected and stream audio frames continuously. Keep at least one worker running. The worker polls Supabase and reconnects/publishes when a room has a configured URL and playback is enabled.

The worker uses FFmpeg to decode remote audio to 48 kHz mono signed 16-bit PCM. The URL must be HTTPS and its hostname must be either the configured Supabase project host or listed in `AUDIO_ALLOWED_HOSTS`. Use public Supabase Storage URLs for creator uploads.

## Current scope and limitations

- Music is a dedicated LiveKit audio track, not a single PCM track mixed with the microphone before publication. Listeners hear the tracks concurrently through LiveKit's normal audio playback.
- Music volume is applied to the music track; the creator microphone level remains independent.
- Pause/resume retains an approximate in-memory playback position while the worker stays alive. If the worker restarts, a paused track starts from the beginning when resumed.
- This worker does **not** change the current local recording implementation. The existing client-side recording captures the host microphone/local audio track and does not guarantee music or remote speakers are included. Complete mixed-room recording requires a separate LiveKit Egress/recording pipeline and must not be claimed until implemented and tested.
- Real-device audio delivery, room reconnect behavior, and long-running worker stability still require integration testing before production rollout.
