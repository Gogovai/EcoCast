/// No-op on native platforms — LiveKit's native audio engine does not expose
/// per-track volume control through the public API. The volume value is stored
/// and reflected in the UI, but the slider is disabled on native platforms.
/// On web, this sets the HTML `<audio>` element's volume property.
void setAudioTrackVolume(String cid, double volume) {}
