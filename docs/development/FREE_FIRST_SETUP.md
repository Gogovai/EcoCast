# EcoCast Free-First Development Setup

This guide keeps local development independent of deferred paid/proprietary production credentials.

## Active now

- Flutter application
- Supabase backend
- Supabase Auth / database / storage / realtime
- Self-hosted LiveKit for development and later production hosting
- Firebase Cloud Messaging where platform configuration is available
- Google OAuth through Supabase

## Deferred

Do not block development on these integrations:

- Apple Sign-In
- APNs production configuration
- iOS signing / App Store distribution
- Stripe
- Live payment credentials and production payment webhooks

## Flutter environment selection

The app defaults to `APP_ENV=development` and refuses to connect a non-production build to the production Supabase project.

Demo mode:

```powershell
flutter run --dart-define=APP_ENV=development
```

Development Supabase project:

```powershell
flutter run `
  --dart-define=APP_ENV=development `
  --dart-define=SUPABASE_URL=https://YOUR-DEV-PROJECT.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=YOUR-DEV-ANON-KEY
```

Production configuration should only be used for an explicitly marked production build and should never be committed to source control.

## LiveKit development

EcoCast keeps LiveKit credentials server-side. The Flutter client may receive only the LiveKit WebSocket URL through `LIVEKIT_URL`; the LiveKit API key and secret must not be bundled into the app.

For local/self-hosted development, run a LiveKit server separately and provide its reachable WebSocket URL to Flutter:

```powershell
flutter run `
  --dart-define=APP_ENV=development `
  --dart-define=LIVEKIT_URL=ws://YOUR-DEVELOPMENT-LIVEKIT-HOST:7880
```

The existing `livekit-token` Supabase Edge Function remains the token boundary. Its server-side LiveKit credentials are configured later in the Supabase environment; they are never placed in Flutter source code.

## Quality gate

Every push to `master` or a `codex/**` branch and every pull request to `master` runs:

1. `flutter pub get`
2. `flutter analyze`
3. `flutter test`

Workflow: `.github/workflows/flutter-quality.yml`.

A passing CI run is required before a phase is considered complete. Physical Android/iOS/Web LiveKit microphone testing remains a separate manual release gate.
