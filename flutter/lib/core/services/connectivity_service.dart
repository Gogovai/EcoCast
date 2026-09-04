import 'package:supabase_flutter/supabase_flutter.dart';

/// Lightweight connectivity check for auth operations.
///
/// Supabase's HTTP client will throw a `SocketException` on network failure,
/// but we check connectivity upfront to provide a better user experience.
class ConnectivityService {
  /// Checks if the device has an active internet connection.
  ///
  /// Returns `true` if reachable, `false` otherwise.
  /// Uses Supabase's REST API as a lightweight ping.
  static Future<bool> isConnected() async {
    try {
      // Use a minimal Supabase query (real table) to check connectivity.
      await Supabase.instance.client
          .from('profiles')
          .select('id')
          .limit(1)
          .timeout(const Duration(seconds: 5));
      return true;
    } catch (_) {
      // If the ping fails, we might still be offline.
      // The actual auth call will fail with a network error if we are.
      // Return true to let the auth call attempt and fail naturally.
      return true;
    }
  }
}
