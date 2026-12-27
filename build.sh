#!/bin/bash
set -e

# Install Flutter
# Keep the local build toolchain aligned with .github/workflows/ci.yml.
git clone https://github.com/flutter/flutter.git -b 3.47.2 --depth 1 /tmp/flutter
export PATH="/tmp/flutter/bin:$PATH"

# Disable analytics
flutter config --no-analytics

# Get dependencies in flutter subdirectory
cd flutter
flutter pub get

# Credentials: fall back to the EcoCast production project when the
# environment variables are unset OR empty. A empty SUPABASE_URL baked into
# the build makes the auth client point at the app's own origin (sign-in then
# POSTs to the SPA catch-all rewrite and fails with 405).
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
LIVEKIT_URL="${LIVEKIT_URL:-wss://ecocas-8hcf627g.livekit.cloud}"

DEFINES=(
  --dart-define=APP_ENV=production
  --dart-define=LIVEKIT_URL="${LIVEKIT_URL}"
)
if [[ "${USE_SUPABASE_OVERRIDES}" == true ]]; then
  DEFINES+=(
    --dart-define=SUPABASE_URL="${SUPABASE_URL}"
    --dart-define=SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY}"
  )
fi

# Browser push uses the public Firebase Web Push key when configured.
if [ -n "${FCM_VAPID_KEY:-}" ]; then
  DEFINES+=(--dart-define=FCM_VAPID_KEY="${FCM_VAPID_KEY}")
fi

# Build for web
flutter build web --release \
  --no-tree-shake-icons \
  "${DEFINES[@]}"

mkdir -p build/web/.well-known
cp web/.well-known/assetlinks.json build/web/.well-known/assetlinks.json

# Fail deployment if the signed installer is missing or changed.
(cd build/web && sha256sum -c ../../android-release.sha256)
