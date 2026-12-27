/// Shared auth error mapping — used by all auth screens to display
/// human-readable error messages.
abstract final class AuthErrors {
  // Matches the production policy for new passwords only.
  static const minimumLength = 15;
  static const passwordHint = 'At least $minimumLength characters';
  static const passwordMessage = 'Password must be at least $minimumLength characters';
  static bool tooShort(String value) => value.runes.length < minimumLength;

  /// Maps a Supabase/auth exception to a user-friendly message.
  static String map(Object error) {
    final msg = error.toString();

    if (msg.contains('AuthUnknownException') && msg.contains('405')) {
      return 'The authentication service is temporarily unavailable. Please try again later.';
    }
    if (msg.contains('Invalid login credentials')) {
      return 'Invalid email or password. Please try again.';
    }
    if (msg.contains('User already registered')) {
      return 'An account with this email already exists.';
    }
    if (msg.contains('Email not confirmed')) {
      return 'Please check your inbox and confirm your email.';
    }
    if (msg.contains('Password should be at least')) {
      return '$passwordMessage.';
    }
    if (msg.contains('New password should be different')) {
      return 'Your new password must be different from the current one.';
    }
    if (msg.contains('Unable to validate email address')) {
      return 'Please enter a valid email address.';
    }
    if (msg.contains('Too many requests') ||
        msg.contains('rate limit') ||
        msg.contains('429')) {
      return 'Too many attempts. Please wait a few minutes and try again.';
    }
    if (msg.contains('Email rate limit exceeded')) {
      return 'Too many emails sent. Please wait a minute and try again.';
    }
    if ((msg.contains('expired') || msg.contains('invalid')) &&
        (msg.contains('link') || msg.contains('token') || msg.contains('recovery'))) {
      return 'This reset link is invalid or has expired. Please request a new one.';
    }
    if (msg.contains('timed out')) {
      return 'Sign-in timed out. Please try again.';
    }
    if (msg.contains('cancelled') || msg.contains('canceled')) {
      return ''; // User cancelled — no error shown.
    }
    if (msg.contains('offline') || msg.contains('network')) {
      return 'No internet connection. Please check your network.';
    }
    return 'Something went wrong. Please try again.';
  }
}
