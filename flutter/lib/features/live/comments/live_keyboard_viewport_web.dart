import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'live_keyboard_geometry.dart';

/// iOS Safari does not always deliver Flutter keyboard insets when its
/// visualViewport shrinks. Listen directly to browser viewport events, and
/// use only the *unaccounted* hidden area below the Flutter layout.
class LiveKeyboardViewport {
  web.VisualViewport? _viewport;
  JSFunction? _listener;

  void listen(void Function() onChange) {
    final callback = ((web.Event _) => onChange()).toJS;
    _listener = callback;
    final viewport = web.window.visualViewport;
    _viewport = viewport;
    viewport?.addEventListener('resize', callback);
    viewport?.addEventListener('scroll', callback);
    web.window.addEventListener('resize', callback);
  }

  double bottomInset({
    required double flutterHeight,
    required double frameworkInset,
  }) {
    final viewport = web.window.visualViewport;
    if (viewport == null) return 0;
    return liveBrowserKeyboardInset(
      flutterHeight: flutterHeight,
      visualHeight: viewport.height,
      visualTop: viewport.offsetTop,
      frameworkInset: frameworkInset,
    );
  }

  void dispose() {
    final listener = _listener;
    if (listener == null) return;
    _viewport?.removeEventListener('resize', listener);
    _viewport?.removeEventListener('scroll', listener);
    web.window.removeEventListener('resize', listener);
    _viewport = null;
    _listener = null;
  }
}
