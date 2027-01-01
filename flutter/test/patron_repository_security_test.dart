import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ecocast/repositories/patron_repository.dart';

void main() {
  test('patron subscription creation is blocked until verified billing exists', () async {
    final client = SupabaseClient('http://127.0.0.1:54321', 'test-anon-key');
    final repository = SupabasePatronRepository(client: client);

    await expectLater(
      repository.subscribe('tier-id'),
      throwsA(isA<StateError>()),
    );
  });
}
