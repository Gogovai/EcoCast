import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/core/share/share_models.dart';
import 'package:ecocast/core/share/share_urls.dart';

void main() {
  const episode = ShareContent(
    type: ShareContentType.episode,
    id: '42',
    title: 'Episode',
  );

  test('canonical HTTPS link and timestamp round trip', () {
    expect(generateShareUrl(episode), 'https://ecocast.vercel.app/episode/42');
    expect(generateDeepLinkUrl(episode), generateShareUrl(episode));
    final timed = generateTimestampShareUrl(episode, 93);
    expect(timed, 'https://ecocast.vercel.app/episode/42?t=93');
    expect(isValidEcoCastShareUrl(timed), isTrue);
    expect(parseShareUrl(timed), (ShareContentType.episode, '42'));
  });

  test('referrals are encoded and validated', () {
    expect(
      generateReferralShareUrl(episode, 'creator_1'),
      'https://ecocast.vercel.app/episode/42?ref=creator_1',
    );
    expect(
      () => generateReferralShareUrl(episode, 'abc&token=secret'),
      throwsArgumentError,
    );
  });

  test('rejects untrusted, ambiguous and credential-bearing links', () {
    for (final url in [
      'http://ecocast.vercel.app/episode/42',
      'https://ecocast.vercel.app.evil.test/episode/42',
      'https://evil.test/episode/42',
      'https://user@ecocast.vercel.app/episode/42',
      'https://ecocast.vercel.app:8443/episode/42',
      'https://ecocast.vercel.app/episode/42/extra',
      'https://ecocast.vercel.app/episode/%2Fadmin',
      'https://ecocast.vercel.app/episode/42?access_token=secret',
      'https://ecocast.vercel.app/episode/42?ref=a&ref=b',
      'https://ecocast.vercel.app/podcast/42?t=12',
      'https://ecocast.vercel.app/episode/42#fragment',
    ]) {
      expect(isValidEcoCastShareUrl(url), isFalse, reason: url);
      expect(parseShareUrl(url), (null, null), reason: url);
    }
  });

  test('private content and invalid identifiers fail closed', () {
    expect(
      () => generateShareUrl(const ShareContent(
        type: ShareContentType.podcast,
        id: '1',
        title: 'Private',
        isPublic: false,
      )),
      throwsStateError,
    );
    expect(
      () => podcastShareUrl('../admin'),
      throwsArgumentError,
    );
  });
}
