import 'package:ecocast/core/router/app_transitions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('push and pop expose the destination without advancing time', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          pageBuilder: (context, _) => instantPage(
            TextButton(
              onPressed: () => context.push('/next'),
              child: const Text('Open'),
            ),
            '/',
          ),
        ),
        GoRoute(
          path: '/next',
          pageBuilder: (context, _) => instantPage(
            TextButton(
              onPressed: () => context.pop(),
              child: const Text('Return'),
            ),
            '/next',
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(find.text('Return').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Return'));
    await tester.pump();
    expect(find.text('Open').hitTestable(), findsOneWidget);
  });
}
