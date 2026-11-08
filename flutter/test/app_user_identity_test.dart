import 'package:ecocast/core/services/app_user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an OAuth account without a name or email has safe initials', () {
    const user = AppUser(id: 'abc', email: '', fullName: '');
    expect(user.displayName, 'Listener');
    expect(user.initials, 'L');
  });

  test('name whitespace is removed and initials use meaningful words', () {
    const user = AppUser(
      id: 'abc',
      email: 'listener@example.com',
      fullName: '  Ada   Kofi  ',
    );
    expect(user.displayName, 'Ada   Kofi');
    expect(user.initials, 'AK');
  });

  test('role refresh preserves non-role contact details', () {
    const user = AppUser(
      id: 'abc',
      email: 'listener@example.com',
      fullName: 'Listener',
      phone: '+233000000000',
    );
    final promoted = user.copyWith(role: UserRole.creator);
    expect(promoted.isCreator, isTrue);
    expect(promoted.phone, user.phone);
  });
}
