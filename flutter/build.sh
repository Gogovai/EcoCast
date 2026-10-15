#!/bin/bash
set -e

# Install Flutter
git clone https://github.com/flutter/flutter.git -b stable --depth 1 /tmp/flutter
export PATH="/tmp/flutter/bin:$PATH"

# Disable analytics
flutter config --no-analytics

# Get dependencies
flutter pub get

# Build for web (production env, Supabase credentials from environment)
flutter build web --release \
  --no-tree-shake-icons \
  --dart-define=APP_ENV=production \
  --dart-define=SUPABASE_URL="${SUPABASE_URL}" \
  --dart-define=SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY}" \
  --dart-define=LIVEKIT_URL="${LIVEKIT_URL}"
