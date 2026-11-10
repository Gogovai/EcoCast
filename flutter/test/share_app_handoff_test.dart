import 'package:ecocast/core/share/share_models.dart';
import 'package:ecocast/core/share/share_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const episode = ShareContent(
    type: ShareContentType.episode,
    id: '49',
    title: 'Live & Loud',
  );

  test(
    'sharing preserves timestamp and referral in one destination link',
    () async {
      final opened = <Uri>[];
      final service = ProductionShareService(
        openExternalUrl: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      final result = await service.shareToPlatform(
        SharePlatform.telegram,
        episode,
        positionSeconds: 93,
        referrerId: 'creator-7',
      );
      expect(result.success, isTrue);
      final link = Uri.parse(opened.single.queryParameters['url']!);
      expect(link.path, '/episode/49');
      expect(link.queryParameters, {'t': '93', 'ref': 'creator-7'});
    },
  );

  test('a timestamp does not bypass invalid referral validation', () async {
    final opened = <Uri>[];
    final service = ProductionShareService(
      openExternalUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    final result = await service.shareToPlatform(
      SharePlatform.telegram,
      episode,
      positionSeconds: 93,
      referrerId: '../private',
    );
    expect(result.success, isFalse);
    expect(opened, isEmpty);
  });

  test('WhatsApp opens native composer first on Android', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final opened = <Uri>[];
    final service = ProductionShareService(
      openExternalUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );

    final result = await service.shareToPlatform(
      SharePlatform.whatsApp,
      episode,
      positionSeconds: 90,
    );

    expect(result.success, isTrue);
    expect(result.copiedToClipboard, isFalse);
    expect(opened, hasLength(1));
    expect(opened.single.scheme, 'whatsapp');
    expect(opened.single.host, 'send');
    expect(
      opened.single.queryParameters['text'],
      contains('https://ecocast.vercel.app/episode/49?t=90'),
    );
  });

  test('WhatsApp falls back to official contact chooser link', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final opened = <Uri>[];
    final service = ProductionShareService(
      openExternalUrl: (uri) async {
        opened.add(uri);
        if (uri.scheme == 'whatsapp') return false;
        return true;
      },
    );

    final result = await service.shareToPlatform(
      SharePlatform.whatsApp,
      episode,
    );

    expect(result.success, isTrue);
    expect(opened, hasLength(2));
    expect(opened[0].scheme, 'whatsapp');
    expect(opened[1].scheme, 'https');
    expect(opened[1].host, 'wa.me');
    expect(
      opened[1].queryParameters['text'],
      contains('https://ecocast.vercel.app/episode/49'),
    );
  });

  test('Telegram HTTPS sharing opens directly on desktop', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final opened = <Uri>[];
    final service = ProductionShareService(
      openExternalUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );

    final result = await service.shareToPlatform(
      SharePlatform.telegram,
      episode,
    );
    expect(result.success, isTrue);
    expect(opened, hasLength(1));
    expect(opened.single.scheme, 'https');
    expect(opened.single.host, 't.me');
    expect(
      opened.single.queryParameters['url'],
      'https://ecocast.vercel.app/episode/49',
    );
  });

  test('Telegram opens its native chat picker on Android', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final opened = <Uri>[];
    final service = ProductionShareService(
      openExternalUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    final result = await service.shareToPlatform(
      SharePlatform.telegram,
      episode,
    );

    expect(result.success, isTrue);
    expect(opened, hasLength(1));
    expect(opened.single.scheme, 'tg');
    expect(opened.single.host, 'msg_url');
    expect(
      opened.single.queryParameters['url'],
      'https://ecocast.vercel.app/episode/49',
    );
    expect(opened.single.queryParameters['text'], 'Live & Loud');
  });

  test(
    'Telegram falls back to HTTPS when the native app is unavailable',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final opened = <Uri>[];
      final service = ProductionShareService(
        openExternalUrl: (uri) async {
          opened.add(uri);
          return uri.scheme == 'https';
        },
      );

      final result = await service.shareToPlatform(
        SharePlatform.telegram,
        episode,
      );

      expect(result.success, isTrue);
      expect(opened, hasLength(2));
      expect(opened[0].scheme, 'tg');
      expect(opened[1].scheme, 'https');
      expect(opened[1].host, 't.me');
      expect(
        opened[1].queryParameters['url'],
        'https://ecocast.vercel.app/episode/49',
      );
    },
  );

  test('unavailable destination copies the safe link instead', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    String? clipboardText;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboardText = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final opened = <Uri>[];
    final service = ProductionShareService(
      openExternalUrl: (uri) async {
        opened.add(uri);
        return false;
      },
    );
    final result = await service.shareToPlatform(
      SharePlatform.whatsApp,
      episode,
    );

    expect(result.success, isTrue);
    expect(result.copiedToClipboard, isTrue);
    expect(opened, hasLength(2));
    expect(clipboardText, 'https://ecocast.vercel.app/episode/49');
  });
}
