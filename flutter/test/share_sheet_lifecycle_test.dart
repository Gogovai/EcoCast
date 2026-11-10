import 'dart:async';

import 'package:ecocast/core/share/share.dart';
import 'package:ecocast/features/share/widgets/universal_share_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('closing share options during copy ignores its late response', (
    tester,
  ) async {
    final service = _DelayedCopyService();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          navigatorKey: navigator,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showUniversalShareDialog(
                  context,
                  content: const ShareContent(
                    type: ShareContentType.episode,
                    id: '49',
                    title: 'Episode',
                  ),
                  initialPositionSeconds: 93,
                  referrerId: 'creator-7',
                ),
                child: const Text('Open sharing'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open sharing'));
    await tester.pumpAndSettle();
    expect(
      find.text('https://ecocast.vercel.app/episode/49?t=93&ref=creator-7'),
      findsOneWidget,
    );
    final copy = find.widgetWithText(TextButton, 'Copy');
    expect(tester.getSize(copy).height, greaterThanOrEqualTo(44));
    await tester.tap(copy);
    await tester.pump();
    await tester.tap(copy);
    expect(service.calls, 1);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    service.response.complete(ShareResult.copied());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _DelayedCopyService extends ProductionShareService {
  final response = Completer<ShareResult>();
  int calls = 0;
  @override
  Future<ShareResult> shareToPlatform(
    SharePlatform platform,
    ShareContent content, {
    int? positionSeconds,
    String? referrerId,
  }) {
    calls++;
    return response.future;
  }
}
