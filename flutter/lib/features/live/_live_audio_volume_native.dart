/// No-op on native platforms — LiveKit's native audio engine does not expose
/// per-track volume control through the public API. The volume value is still
/// stored and reflected in the UI; actual audio mixing happens server-side.
void setAudioTrackVolume(String cid, double volume) {}
