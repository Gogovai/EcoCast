# EcoCast LiveKit background-audio publisher

The Flutter `just_audio` widget only plays sound on the device running it. It
does not publish that sound into a LiveKit room. This worker joins the room as
a separate LiveKit Agent and publishes the selected music as a LiveKit audio
track, so remote listeners can hear it alongside the host and stage speakers.

## Deploy

## Deploy to LiveKit Cloud

The agent must be deployed into the **same LiveKit Cloud project** used by
EcoCast's `livekit-token` Edge Function. From this directory on a machine
where the LiveKit CLI is installed and authenticated:

```sh
lk cloud auth
lk agent create .
```

The first create registers the agent and writes `livekit.toml`; subsequent
code updates use `lk agent deploy .`. Confirm the registered agent name is
`ecocast-background-audio` (the dispatch name in `agent.py`). If the project
requires manual environment secrets, configure the same LiveKit URL/API key/API
secret used by EcoCast, without committing them.

For a non-LiveKit-Cloud server, run the container as a persistent worker and
set `LIVEKIT_URL`, `LIVEKIT_API_KEY`, and `LIVEKIT_API_SECRET` in the
container's secret environment.

Deploy this directory as a persistent LiveKit Agents worker (LiveKit Cloud
Agents or a long-running container). The agent must be registered under the
exact name `ecocast-background-audio`.

Required worker environment variables:

- `LIVEKIT_URL`: WebSocket LiveKit URL for the Agents worker (typically `wss://...`).
- `LIVEKIT_API_KEY`
- `LIVEKIT_API_SECRET`

The Edge Function `livekit-background-audio` also needs the existing
`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`,
`LIVEKIT_URL`, `LIVEKIT_API_KEY`, and `LIVEKIT_API_SECRET` secrets. Set
`LIVEKIT_BACKGROUND_AUDIO_AGENT_NAME=ecocast-background-audio` if using a
non-default worker name. Never commit credentials.

Deploy the Edge Function with:

```sh
supabase functions deploy livekit-background-audio
supabase secrets set LIVEKIT_URL=... LIVEKIT_API_KEY=... LIVEKIT_API_SECRET=...
```

The worker needs outbound access to the LiveKit server and HTTPS access to the
host-selected audio URL. Supported formats are the common formats decoded by
LiveKit Agents' FFmpeg/PyAV audio source. Use public HTTPS URLs accessible to
the worker; authenticated app-only URLs will not work unless the worker is
given a server-side signed URL.

## Behavior and recording

The publisher uses a separate audio track rather than replacing/mutating the
host microphone. Pause and volume/source changes are sent as reliable room
data messages. The existing client-side recording implementation is not a
room mix: on web it captures the creator's local audio track, and on native it
records the device microphone. To make saved recordings contain host speech,
guest speech, and music together, configure LiveKit Egress composite audio
recording or a server-side mixed-track recording pipeline separately. This
worker intentionally does not claim to fix that recording limitation.
