import 'package:ecocast/core/share/share_models.dart' as universal;
import 'package:ecocast/core/widgets/share_destination_icon.dart';
import 'package:ecocast/features/live/share_data.dart' as live;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every share destination has a bundled SVG path', () {
    for (final platform in universal.SharePlatform.values) {
      expect(platform.assetPath, startsWith('assets/icons/share/'));
      expect(platform.assetPath, endsWith('.svg'));
    }
    for (final platform in live.SharePlatform.values) {
      expect(platform.assetPath, startsWith('assets/icons/share/'));
      expect(platform.assetPath, endsWith('.svg'));
    }
  });

  test('platform share URLs retain canonical content links', () {
    const content = universal.ShareContent(
      type: universal.ShareContentType.episode,
      id: 'episode-123',
      title: 'Live & Loud',
    );
    const url = 'https://example.org/episode/123?t=45&ref=guest';
    final whatsapp =
        universal.SharePlatform.whatsApp.buildUrl(content, url);
    final telegram =
        universal.SharePlatform.telegram.buildUrl(content, url);
    expect(whatsapp, contains(Uri.encodeComponent(url)));
    expect(telegram, contains(Uri.encodeComponent(url)));
    expect(whatsapp, contains('Live%20%26%20Loud'));
    final xUrl = universal.SharePlatform.x.buildUrl(content, url);
    expect(xUrl, startsWith('https://x.com/intent/post?'));
    expect(xUrl, contains(Uri.encodeComponent(url)));
    expect(universal.SharePlatform.x.label, 'X');
    expect(live.SharePlatform.x.label, 'X');
  });

  testWidgets('branded SVG share icon is vector-rendered and accessible',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Semantics(
              label: 'Share via WhatsApp',
              button: true,
              child: ShareDestinationIcon(
                assetPath: 'assets/icons/share/share_whatsapp.svg',
                brandColor: Color(0xFF25D366),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
