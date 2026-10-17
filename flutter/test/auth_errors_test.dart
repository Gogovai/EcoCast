import 'package:ecocast/core/utils/auth_errors.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthErrors.map', () {
    test(
      'maps the empty HTTP 405 response without exposing exception detail',
      () {
        final message = AuthErrors.map(
          Exception(
            'AuthUnknownException: Received an empty response with status code 405',
          ),
        );

        expect(
          message,
          'The authentication service is temporarily unavailable. Please try again later.',
        );
        expect(message, isNot(contains('AuthUnknownException')));
      },
    );

    test('preserves the invalid-credentials message', () {
      expect(
        AuthErrors.map(Exception('Invalid login credentials')),
        'Invalid email or password. Please try again.',
      );
    });
  });
}
