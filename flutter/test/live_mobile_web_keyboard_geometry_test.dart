import 'package:ecocast/features/live/comments/live_keyboard_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mobile Safari keyboard clears the actual visible viewport', () {
    expect(liveBrowserKeyboardInset(
      flutterHeight: 844, visualHeight: 544, visualTop: 0,
      frameworkInset: 0,
    ), 300);
    expect(liveBrowserKeyboardInset(
      flutterHeight: 844, visualHeight: 544, visualTop: 40,
      frameworkInset: 0,
    ), 260);
  });

  test('no duplicate clearance when Flutter handles the keyboard', () {
    expect(liveBrowserKeyboardInset(
      flutterHeight: 844, visualHeight: 544, visualTop: 0,
      frameworkInset: 300,
    ), 0);
    expect(liveBrowserKeyboardInset(
      flutterHeight: 544, visualHeight: 544, visualTop: 0,
      frameworkInset: 0,
    ), 0);
  });

  test('browser address-bar changes are not treated as keyboard', () {
    expect(liveBrowserKeyboardInset(
      flutterHeight: 844, visualHeight: 790, visualTop: 0,
      frameworkInset: 0,
    ), 0);
    expect(liveBrowserKeyboardInset(
      flutterHeight: 844, visualHeight: 805, visualTop: 15,
      frameworkInset: 0,
    ), 0);
  });

  test('invalid viewport measurements never move the composer', () {
    expect(liveBrowserKeyboardInset(
      flutterHeight: 0, visualHeight: 500, visualTop: 0,
      frameworkInset: 0,
    ), 0);
    expect(liveBrowserKeyboardInset(
      flutterHeight: 844, visualHeight: double.nan, visualTop: 0,
      frameworkInset: 0,
    ), 0);
    expect(liveBrowserKeyboardInset(
      flutterHeight: 844, visualHeight: 500, visualTop: 0,
      frameworkInset: 320,
    ), 0);
  });
}
