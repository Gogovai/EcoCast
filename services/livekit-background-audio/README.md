# EcoCast LiveKit background-audio publisher

The Flutter client's local music player is not room audio. This worker joins
the same LiveKit room as a dedicated participant and publishes the selected
track, allowing remote listeners and the room-composite Egress recording to
hear it alongside the host and invited speakers.

## Background audio worker

The agent name must be exactly `ecocast-background-audio`, matching the
dispatch name in `agent.py`. Deploy it into the same LiveKit project used by
EcoCast's Edge Functions.

The worker requires these **server-side** environment variables:

- `LIVEKIT_URL`
- `LIVEKIT_API_KEY`
- `LIVEKIT_API_SECRET`
- `ECOCAST_AUDIO_CONTROL_SECRET`

The worker accepts only HMAC-signed control envelopes from EcoCast's
`livekit-background-audio` Edge Function. It verifies the signature, issue
time, command ID, room name, and owner identity; accepts audio URLs only from
the project's public `audio` bucket; rejects redirects; and caps downloads
at 500 MiB, assembled from bounded 5 MiB parts. Set the same `ECOCAST_AUDIO_CONTROL_SECRET` in LiveKit Cloud and
Supabase. This is a separate signing key shared only by the worker and the
Edge Function. LiveKit Cloud can provision different API credentials for the
worker, even when both services use the same project.
Do not place secrets in Flutter configuration, commit them to Git, or paste
them into chat.

### Deploying the worker

The repository workflow `.github/workflows/deploy-livekit-background-audio.yml`
supports manual `create`, `deploy`, and `status` operations. The first
`create` operation registers the agent and generates `livekit.toml`; the
workflow opens a PR to persist that generated configuration. Merge that
configuration PR before subsequent deploy/status operations. The create
workflow also waits for the agent to become ready.

For a manual LiveKit Cloud deployment, use the LiveKit CLI from this directory:

```sh
lk cloud auth
lk agent create .
```

For later updates:

```sh
lk agent deploy .
```

The worker image is defined by `Dockerfile`. It installs FFmpeg and the Python
dependencies, then starts the LiveKit agent. The automated worker workflow
runs Python unit tests, compiles the Python source, and builds the container.

## Supabase Edge Function configuration

The `livekit-background-audio` function requires:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `LIVEKIT_URL`
- `LIVEKIT_API_KEY`
- `LIVEKIT_API_SECRET`
- `ECOCAST_AUDIO_CONTROL_SECRET`

Deploy this function **only after** the matching signed-command worker is
deployed and healthy. The currently deployed function version must not be
replaced independently of the worker: an old worker cannot process the signed
command envelope.

## Mixed-room recording with LiveKit Egress

The `livekit-room-recording` Edge Function starts an audio-only
room-composite Egress recording and writes an MP3 file to Supabase Storage.
That server-side recording is intended to mix host audio, invited speakers,
and the background-audio participant into one recording. The client waits for
the object to appear in the `audio` bucket and then calls
`finalize-live-recording` to create the episode.

Configure these **server-side Supabase Edge Function secrets** before
starting a mixed recording:

- `LIVEKIT_URL`, `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET`
- `LIVEKIT_EGRESS_S3_ACCESS_KEY`
- `LIVEKIT_EGRESS_S3_SECRET`
- `LIVEKIT_EGRESS_S3_ENDPOINT`: the S3-compatible endpoint from Supabase
  Storage settings (typically the project's direct storage hostname ending
  in `/storage/v1/s3`)
- `LIVEKIT_EGRESS_S3_REGION`: the exact region shown in Supabase Storage S3
  settings
- `LIVEKIT_EGRESS_S3_BUCKET`: optional; defaults to `audio`

Create the S3 access credentials in Supabase Storage settings. They provide
server-side storage access and must never be added to Flutter configuration or
committed to Git. The `audio` bucket must exist and be public if published
episodes use public Storage URLs.

The recording function is already deployed, but a successful deployment does
not prove that Egress credentials, endpoint, bucket permissions, or upload
finalization are configured correctly. A real start/stop/upload/finalize test
is still required. In release builds, EcoCast must not silently substitute a
host-microphone-only recording when mixed Egress fails.

## Verification and known limitation

The worker unit tests cover data-packet parsing, signed-command verification,
stale command rejection, and audio URL validation. GitHub Actions must pass
before the branch can be considered CI-verified.

Native per-speaker volume control is not implemented in the current Flutter
LiveKit SDK integration; the UI hides that control on native platforms. Do not
advertise it as supported until a proper gain implementation is available and
tested.
