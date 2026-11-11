/// Native fallback: only web browsers have a visualViewport API.
class LiveKeyboardViewport {
  void listen(void Function() onChange) {}
  double bottomInset({
    required double flutterHeight,
    required double frameworkInset,
  }) => 0;
  void dispose() {}
}
