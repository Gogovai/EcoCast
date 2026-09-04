package com.ecocast.ecocast

import com.ryanheise.audioservice.AudioServiceActivity

// audio_service (background playback, lockscreen + headset controls) requires
// its own activity subclass: it caches the FlutterEngine so the audio
// foreground service can drive the player from a separate context. Without
// this, AudioService.init throws ("The Activity class declared in your
// AndroidManifest.xml is wrong or has not provided the correct
// FlutterEngine") and the app silently falls back to simulated playback.
class MainActivity : AudioServiceActivity()
