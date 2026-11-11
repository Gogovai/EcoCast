/// Difference between the Flutter layout viewport and the actually visible
/// mobile-browser viewport. Returns zero when Flutter has already resized or
/// reported an onscreen-keyboard inset, preventing double keyboard padding.
double liveBrowserKeyboardInset({
  required double flutterHeight,
  required double visualHeight,
  required double visualTop,
  required double frameworkInset,
}) {
  if (!flutterHeight.isFinite || !visualHeight.isFinite ||
      !visualTop.isFinite || frameworkInset > 0 ||
      flutterHeight <= 0 || visualHeight <= 0) {
    return 0;
  }
  final obscured = flutterHeight - visualHeight - visualTop;
  // Ignore URL-bar/toolbar changes; these are much smaller than a keyboard.
  if (obscured < 120) return 0;
  return obscured.clamp(0.0, flutterHeight * 0.65).toDouble();
}
