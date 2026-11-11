import 'package:ecocast/core/share/share_models.dart';
import 'package:ecocast/core/share/share_service.dart';
import 'package:ecocast/features/live/widgets/share_sheet.dart' as live;
import 'package:ecocast/features/share/widgets/universal_share_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingShareService extends ProductionShareService {
  int nativeCalls = 0;
  ShareContent? lastContent;
  SharePlatform? lastPlatform;
  int? lastPositionSeconds;
  String? lastReferrerId;
  ShareResult response = ShareResult.success(SharePlatform.nativeShare);

  @override
  Future<ShareResult> shareToPlatform(
    SharePlatform platform,
    ShareContent content, {
    int? positionSeconds,
    String? referrerId,
  }) async {
    nativeCalls++;
    lastPlatform = platform;
    lastContent = content;
    lastPositionSeconds = positionSeconds;
    lastReferrerId = referrerId;
    return response;
  }
}

void main() {
  const episode = ShareContent(
    type: ShareContentType.episode,
    id: '49',
    title: 'Sample episode',
  );

  testWidgets('one share tap invokes native sharing without EcoCast modal', (
    tester,
  ) async {
    final service = _RecordingShareService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Builder(builder: (context) {
            return Scaffold(
              body: ElevatedButton(
                onPressed: () => showUniversalShare(
                  context,
                  content: episode,
                ),
                child: const Text('Share'),
              ),
            );
          }),
        ),
      ),
    );

    await tester.tap(find.text('Share'));
    await tester.pump();

    expect(service.nativeCalls, 1);
    expect(service.lastPlatform, SharePlatform.nativeShare);
    expect(service.lastContent?.id, '49');
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('episode share keeps timestamp and referral arguments', (
    tester,
  ) async {
    final service = _RecordingShareService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Builder(builder: (context) {
            return Scaffold(
              body: ElevatedButton(
                onPressed: () => showUniversalShare(
                  context,
                  content: episode,
                  initialPositionSeconds: 93,
                  referrerId: 'creator1',
                ),
                child: const Text('Share episode'),
              ),
            );
          }),
        ),
      ),
    );

    await tester.tap(find.text('Share episode'));
    await tester.pump();

    expect(service.nativeCalls, 1);
    expect(service.lastPositionSeconds, 93);
    expect(service.lastReferrerId, 'creator1');
  });

  testWidgets('live-room Share also invokes native sharing directly', (
    tester,
  ) async {
    final service = _RecordingShareService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Builder(builder: (context) {
            return Scaffold(
              body: ElevatedButton(
                onPressed: () => live.showShareSheet(
                  context,
                  roomId: 42,
                  roomTitle: 'Sunday Talk',
                ),
                child: const Text('Share room'),
              ),
            );
          }),
        ),
      ),
    );

    await tester.tap(find.text('Share room'));
    await tester.pump();

    expect(service.nativeCalls, 1);
    expect(service.lastPlatform, SharePlatform.nativeShare);
    expect(service.lastContent?.type, ShareContentType.liveRoom);
    expect(service.lastContent?.id, '42');
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('copy-link fallback is visible when system sharing unavailable', (
    tester,
  ) async {
    final service = _RecordingShareService()
      ..response = ShareResult.copied();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Builder(builder: (context) {
            return Scaffold(
              body: ElevatedButton(
                onPressed: () => showUniversalShare(
                  context,
                  content: episode,
                ),
                child: const Text('Share'),
              ),
            );
          }),
        ),
      ),
    );

    await tester.tap(find.text('Share'));
    await tester.pump();

    expect(service.nativeCalls, 1);
    expect(find.textContaining('link copied instead'), findsOneWidget);
  });
  testWidgets('legacy universal sheet and dialog APIs both invoke native', (
    tester,
  ) async {
    final service = _RecordingShareService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shareServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          home: Builder(builder: (context) {
            return Scaffold(
              body: Column(
                children: [
                  ElevatedButton(
                    onPressed: () => showUniversalShareSheet(
                      context,
                      content: episode,
                    ),
                    child: const Text('Sheet entry'),
                  ),
                  ElevatedButton(
                    onPressed: () => showUniversalShareDialog(
                      context,
                      content: episode,
                    ),
                    child: const Text('Dialog entry'),
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );

    await tester.tap(find.text('Sheet entry'));
    await tester.pump();
    await tester.tap(find.text('Dialog entry'));
    await tester.pump();

    expect(service.nativeCalls, 2);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsNothing);
  });

}
