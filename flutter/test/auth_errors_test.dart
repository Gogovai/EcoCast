import 'package:ecocast/core/utils/auth_errors.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('new passwords match the production minimum', () {
    expect(AuthErrors.tooShort('12345678901234'), isTrue);
    expect(AuthErrors.tooShort('123456789012345'), isFalse);
    expect(AuthErrors.map('Password should be at least 15 characters'),
        'Password must be at least 15 characters.');
  });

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
