#!/bin/bash
set -e

# Install Flutter
git clone https://github.com/flutter/flutter.git -b stable --depth 1 /tmp/flutter
export PATH="/tmp/flutter/bin:$PATH"

# Disable analytics
flutter config --no-analytics

# Get dependencies
flutter pub get

# Build for web
flutter build web --release
