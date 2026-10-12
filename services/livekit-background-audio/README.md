# LiveKit Background Audio Publisher

This service publishes host-selected background music as a real audio track in
an EcoCast LiveKit room. It replaces local-only playback, which could be heard
on the host's device but was not delivered to remote listeners.

## Architecture

1. The host's background-audio controls update the existing live-host state.
2. `LiveRoomBackgroundAudio` detects URL / volume / play-state changes and
   invokes the `livekit-background-audio` Supabase Edge Function.
3. The Edge Function authenticates the Supabase session and allows only the
   room owner or an active co-host to control music.
4. The Edge Function forwards the command to this service using a server-only
   shared secret.
5. This service joins LiveKit as `ecocast-music-<room-id>`, decodes the HTTPS
   audio URL with FFmpeg, and publishes PCM frames on a dedicated
   `background-music` audio track. Subscribed room participants hear it
   alongside the host and other speakers.

The music is a separate LiveKit track, not a locally mixed replacement for the
host microphone. This avoids manipulating or replacing the SDK's microphone
track and allows listeners to hear both voice and music concurrently.

## Required environment variables

Configure these only on the service host and in Supabase Edge Function
secrets. Never put them in Flutter assets or commit real values.

Service:
- `LIVEKIT_URL` — LiveKit WebSocket URL (for example, `wss://...livekit.cloud`).
- `LIVEKIT_API_KEY`
- `LIVEKIT_API_SECRET`
- `ECOCAST_AUDIO_SERVICE_SECRET` — a long random shared secret.

Supabase Edge Function:
- `ECOCAST_AUDIO_SERVICE_URL` — base HTTPS URL of this service.
- `ECOCAST_AUDIO_SERVICE_SECRET` — exactly the same shared secret.

The Edge Function also uses the standard Supabase environment variables. LiveKit
credentials stay on the server and are not returned to clients.

## Run locally

From this directory:

```sh
python -m venv .venv
# Activate the virtual environment for your shell.
pip install -r requirements.txt
# Install FFmpeg separately if it is not already installed.
export LIVEKIT_URL='wss://...'
export LIVEKIT_API_KEY='...'
export LIVEKIT_API_SECRET='...'
export ECOCAST_AUDIO_SERVICE_SECRET='...'
uvicorn app:app --host 127.0.0.1 --port 8080
```

The `/health` endpoint is intended for the deployment platform's health check.
The publisher endpoint must not be exposed without HTTPS and a configured
shared secret.

## Deploy

Build this directory's Dockerfile and deploy it to a persistent container
service with outbound access to LiveKit and the public HTTPS audio source.
Set all four service environment variables above. Deploy one replica unless
room-worker state is moved to a shared coordinator; the current worker registry
is in process memory. Then set the two Supabase Edge Function secrets and
deploy `livekit-background-audio`.

Example Supabase setup (replace values in your terminal; do not commit them):

```sh
supabase secrets set ECOCAST_AUDIO_SERVICE_URL=https://YOUR-SERVICE-HOST
supabase secrets set ECOCAST_AUDIO_SERVICE_SECRET=YOUR_LONG_RANDOM_SECRET
supabase functions deploy livekit-background-audio
```

## Current scope and limitations

- Play, pause/stop, URL changes, and volume changes are sent through the
  authenticated control path.
- The service only accepts HTTPS source URLs and restricts FFmpeg's protocols.
  It should still be deployed behind HTTPS and protected by the shared secret.
- One service instance is required for the in-memory room registry.
- The music is published to LiveKit, but EcoCast's existing client-side
  recording implementation still captures the host's microphone path only.
  This change does **not** guarantee that background music is included in saved
  recordings. Room-mixed recording requires a separate server-side recording
  pipeline (for example, LiveKit Egress) and is not claimed here.
- Physical-device / deployed-room audio verification is required after setting
  the service secrets and deploying the container.
