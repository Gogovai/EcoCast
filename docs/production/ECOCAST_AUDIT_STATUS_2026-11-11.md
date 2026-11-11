# EcoCast source, infrastructure and Live Room audit — 11 November 2026

**Repository:** Gogovai/EcoCast; reviewed GitHub master starting at `7cdb9ba6c98850b710ee9630002f2ff4440ad485`. **Supabase project:** `rxhtbajuimtfnjbqhfji`. No secrets were read or copied. No production episode, user, payment, recording or room data was mutated by this audit.

## Evidence versus verification

This audit inspected Flutter repository code, the currently deployed Supabase Edge Function, the separate Python LiveKit worker source, Edge request logs, storage metadata, SQL functions, Supabase database advisors and connected Vercel/GitHub statuses. It is **not a passing full-app test run**: the connected environment lacks the Flutter/Dart SDK and cannot test Android/iOS hardware, a live listener or the LiveKit Cloud worker. Do not announce 100% production readiness.

## Critical — live background music

- Deployed Supabase `livekit-background-audio` was ACTIVE **v22**, with JWT verification enabled, but its Nov 11 function logs returned **503** at approximately 06:27, 08:00, 10:50 UTC and **200** on later attempts, plus **401** around 09:08 and 09:12. The source returns 503 when the worker does not acknowledge the exact command within 25 seconds. HTTP 200 is not independently sufficient to prove audible playback to a separate listener.
- The audio bucket is public and supports the formats the uploader permits; 26 uploaded `bg-music` files were all classified as `audio/mpeg` (mean ~3.5 MB, maximum ~12.3 MB), below the app's 25 MB upload limit. This reduces the likelihood of a missing bucket or oversized files causing all errors.
- The app previously committed a tentative `BackgroundAudioPlaying` state and rolled it back on 503, forcing a manual re-upload/retry even when the worker might later publish. The new **backward-compatible** code adds a 503 `command_id` and host-only, read-only `action=status`. Flutter now polls that existing command without a second dispatch or reupload for up to 40 seconds, then rolls back if still unconfirmed. Explicit worker decoder failures return non-retryable 422; other 401/403/503/500 errors remain errors.
- The Python worker previously re-downloaded the same audio object on each resume. It now reuses the already downloaded file and retains it on failed replacement. **This worker change requires a separate LiveKit Cloud deployment.**
- The repository has `services/livekit-background-audio/livekit.toml` with an agent ID and expected dispatch name `ecocast-background-audio`, but **that file does not prove the agent is currently running, registered or healthy**. A Supabase Edge deployment cannot deploy the LiveKit worker. Verify agent status and logs in the account used by EcoCast.

## Broader audit findings

| Area | Verified evidence | Remaining action |
|---|---|---|
| Supabase RLS | **106/106** public tables have row-level security enabled | Review policies and SECURITY DEFINER grants individually before any change |
| Database health | Supabase health advisor returned no notices | Not a complete end-to-end database test |
| Security advisors | Warnings: public `pg_net` extension (1); anonymous-executable SECURITY DEFINER functions (19); authenticated SECURITY DEFINER functions (118); breached-password protection not enabled (1) | Prioritize functions exposed to untrusted callers. Do not blindly revoke public Discover RPCs or weaken RLS. Enable leaked-password protection in Auth settings |
| Performance advisors | 151 RLS init-plan warnings, 130 multiple permissive policy warnings, 87 currently unused-index notices | Benchmark and review in batches; do not drop indexes based only on usage counts |
| Discover API | Sampled Discover RPCs filter published/public podcast items; not evidence that every private-data path is safe | Full function-by-function authorization audit |
| Live / episode lifecycle | The recent merged code routes recorded audio to private draft review rather than automatic podcast publication | Test with real host, recording and a second account |
| Android Web / iPhone Safari | PR #94 contains limited reaction repaint and keyboard viewport fallback | Test actual Chrome Android + Safari iPhone; widgets alone cannot reproduce GPU/Safari behavior |
| Flutter player and background playback | PR #92 integrated media-service and Live Room audio focus | Test app-switching/lockscreen controls and podcast-to-Live transitions on real devices |
| Vercel | Current connected account lists no EcoCast project; linked Vercel checks point to a build-rate-limit error | Owner must resolve Vercel project permissions/team and build quota, then verify a READY deployment from the exact master SHA |
| GitHub CI | Previous actions runs showed failures without executed steps | Run the full local suite and investigate account-level runner availability before treating CI as a compile signal |
| Payments / mobile store | Credential-dependent Paystack/Mobile Money/store configuration was deferred by the owner | No secret or payment changes made |

Supabase advisor remediation:
- https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable
- https://supabase.com/docs/guides/database/database-linter?lint=0003_auth_rls_initplan
- https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection

## Required verification

### Code checks (Windows VS Code)

```powershell
cd D:\Projects\EcoCast
git status
git fetch origin
git pull --ff-only origin master
npm test

cd flutter
flutter pub get
flutter analyze
flutter test
flutter build web --release --no-tree-shake-icons
```

Do not force-reset an uncommitted working tree.

### LiveKit worker (authenticated CLI; no credentials in chat)

```powershell
cd D:\Projects\EcoCast\services\livekit-background-audio
lk cloud auth
lk agent status
lk agent logs
# If status/logs confirm the deployed worker is missing or stale:
lk agent deploy .
lk agent status
```

See https://docs.livekit.io/reference/developer-tools/livekit-cli/agent/deployment/manage/ for the CLI status values (Running, Sleeping, CrashLoop, Error, etc.). Verify that worker and Supabase Edge Function use the **same LiveKit project and API secret** using protected configuration rather than pasting secret values.

### Real app acceptance tests

1. Host creates a Live Room, uploads an MP3 and waits for confirmed playback; second user verifies audio is audible. Test a slow worker startup, failed/unsupported audio, volume, pause and resume of the **same** track.
2. End an unrecorded live: no podcast or episode should be created. End a recorded live: only a private draft; test standalone/existing podcast publication with explicit approval.
3. Test playback full-screen navigation, mini player after Back, app backgrounding and pause when entering Live.
4. Test creator/listener comment fields on iPhone Safari with keyboard open/closed, and repeated reactions on Android Chrome for flashing.
5. Confirm successful Web build/deployment is actually READY at the final master SHA. Do not equate a GitHub merge or Supabase ACTIVE status with successful app playback.

## Release gate

**Not yet verified:** Flutter analyzer + all widget/unit tests + release Web build on merged master, LiveKit agent cloud health/deployment, physical-device audio, audio Egress mixing, and Vercel READY status. Keep payment credentials separate. 
