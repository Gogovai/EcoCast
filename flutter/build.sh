#!/bin/bash
set -e

# Install Flutter
git clone https://github.com/flutter/flutter.git -b stable --depth 1 /tmp/flutter
export PATH="/tmp/flutter/bin:$PATH"

# Disable analytics
flutter config --no-analytics

# Get dependencies
flutter pub get

# Build for web (production env, explicit Supabase credentials)
flutter build web --release \
  --no-tree-shake-icons \
  --dart-define=APP_ENV=production \
  --dart-define=SUPABASE_URL="https://rxhtbajuimtfnjbqhfji.supabase.co" \
  --dart-define=SUPABASE_ANON_KEY="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJ4aHRiYWp1aW10Zm5qYnFoZmppIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODU1Njg0MDgsImV4cCI6MjEwMTE0NDQwOH0.DDUX42kUvnnFxsWotV5qr1eP6Vc5gXJhF3_EDHeQwio" \
  --dart-define=LIVEKIT_URL="wss://ecocas-8hcf627g.livekit.cloud"
