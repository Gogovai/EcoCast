#!/bin/bash
set -e

# Install Flutter
git clone https://github.com/flutter/flutter.git -b 3.47.2 --depth 1 /tmp/flutter
export PATH="/tmp/flutter/bin:$PATH"

# Disable analytics
flutter config --no-analytics

# Get dependencies
flutter pub get

# Credentials: fall back to the EcoCast production project when the Vercel
# environment variables are unset OR empty. Baking an EMPTY define here
# overrides the Dart fallback in supabase_config.dart (defaultValue only
# applies when the define is absent) and previously produced a build whose
# auth client pointed at the app's own origin â€” sign-in then POSTed to the
# SPA catch-all rewrite and failed with `405 Method Not Allowed`.
node scripts/check-public-auth-key.cjs
USE_SUPABASE_OVERRIDES=false
if [[ -n "${SUPABASE_URL:-}" || -n "${SUPABASE_ANON_KEY:-}" ]]; then
  if [[ -z "${SUPABASE_URL:-}" || -z "${SUPABASE_ANON_KEY:-}" ]]; then
    echo "SUPABASE_URL and SUPABASE_ANON_KEY must both be set." >&2
    exit 1
  fi
  USE_SUPABASE_OVERRIDES=true
fi

SUPABASE_URL="${SUPABASE_URL:-https://rxhtbajuimtfnjbqhfji.supabase.co}"
SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJ4aHRiYWp1aW10Zm5qYnFoZmppIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU1Njg0MDgsImV4cCI6MjEwMTE0NDQwOH0.DDUX42kUvnnFxsWotV5qr1eP6Vc5gXJhF3_EDHeQwio}"

DEFINES=(
  --dart-define=APP_ENV=production
)
if [[ "${USE_SUPABASE_OVERRIDES}" == true ]]; then
  DEFINES+=(
    --dart-define=SUPABASE_URL="${SUPABASE_URL}"
    --dart-define=SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY}"
  )
fi
# LIVEKIT_URL may legitimately be empty (the app asks the server for rooms
# later), but only pass the define when it is actually set.
if [ -n "${LIVEKIT_URL:-}" ]; then
  DEFINES+=(--dart-define=LIVEKIT_URL="${LIVEKIT_URL}")
fi

# Browser push uses the public Firebase Web Push key when configured.
if [ -n "${FCM_VAPID_KEY:-}" ]; then
  DEFINES+=(--dart-define=FCM_VAPID_KEY="${FCM_VAPID_KEY}")
fi

# Build for web (production env, Supabase credentials from environment)
flutter build web --release \
  --no-tree-shake-icons \
  "${DEFINES[@]}"

mkdir -p build/web/.well-known
cp web/.well-known/assetlinks.json build/web/.well-known/assetlinks.json

# Fail deployment if the signed installer is missing or changed.
(cd build/web && sha256sum -c ../../android-release.sha256)
