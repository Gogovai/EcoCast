/// LiveKit configuration for EcoCast.
///
/// The LiveKit server URL can be overridden at build time with
/// `--dart-define=LIVEKIT_URL=wss://...`. When empty, the app asks the
/// `livekit-token` Supabase edge function for both the token AND the server
/// URL, so the URL never has to ship in the binary. When LiveKit is not
/// configured at all, the live voice layer degrades to a simulated
/// connection (demo mode / widget tests).
abstract final class LiveKitConfig {
  /// Optional LiveKit WebSocket URL (LiveKit Cloud `wss://<project>.livekit.cloud`).
  static const String url = String.fromEnvironment('LIVEKIT_URL');
}
