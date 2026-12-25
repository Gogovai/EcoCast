import 'dart:js_interop';

@JS('navigator.vibrate')
external bool _vibrate(int milliseconds);

void reactionHaptic() {
  try {
    _vibrate(12);
  } catch (_) {
    // Safari and devices without vibration retain the visual feedback.
  }
}
