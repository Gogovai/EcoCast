import 'package:ecocast/core/share/content_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/core/share/share_models.dart';
import 'package:ecocast/core/share/share_urls.dart';

void main() {
  ContentKey.remember('episode', 42, '25a600ff-90d8-4c2b-b400-8080ab1fffff');

  const episode = ShareContent(
    type: ShareContentType.episode,
    id: '42',
    title: 'Episode',
  );

  test('old numeric links still open but a cache miss never shares one', () {
    expect(parseShareUrl('https://ecocast.vercel.app/episode/98'), (
      ShareContentType.episode,
      '98',
    ));
    expect(() => episodeShareUrl('98'), throwsStateError);
    expect(() => playlistShareUrl('98'), throwsStateError);
    expect(() => liveRoomShareUrl('98'), throwsStateError);
    expect(() => podcastShareUrl('98'), throwsStateError);
  });

  test('canonical HTTPS link and timestamp round trip', () {
    expect(
      generateShareUrl(episode),
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w',
    );
    expect(generateDeepLinkUrl(episode), generateShareUrl(episode));
    final timed = generateTimestampShareUrl(episode, 93);
    expect(
      timed,
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w?t=93',
    );
    expect(isValidEcoCastShareUrl(timed), isTrue);
    expect(parseShareUrl(timed), (
      ShareContentType.episode,
      's_JaYA_5DYTCu0AICAqx___w',
    ));
  });

  test('referrals are encoded and validated', () {
    expect(
      generateReferralShareUrl(episode, 'creator_1'),
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w?ref=creator_1',
    );
    expect(
      () => generateReferralShareUrl(episode, 'abc&token=secret'),
      throwsArgumentError,
    );
  });

  test('rejects untrusted, ambiguous and credential-bearing links', () {
    for (final url in [
      'http://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w',
      'https://ecocast.vercel.app.evil.test/episode/s_JaYA_5DYTCu0AICAqx___w',
      'https://evil.test/episode/s_JaYA_5DYTCu0AICAqx___w',
      'https://user@ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w',
      'https://ecocast.vercel.app:8443/episode/s_JaYA_5DYTCu0AICAqx___w',
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w/extra',
      'https://ecocast.vercel.app/episode/%2Fadmin',
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w?access_token=secret',
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w?ref=a&ref=b',
      'https://ecocast.vercel.app/podcast/42?t=12',
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w#fragment',
    ]) {
      expect(isValidEcoCastShareUrl(url), isFalse, reason: url);
      expect(parseShareUrl(url), (null, null), reason: url);
    }
  });

  test('private content and invalid identifiers fail closed', () {
    expect(
      () => generateShareUrl(
        const ShareContent(
          type: ShareContentType.podcast,
          id: '1',
          title: 'Private',
          isPublic: false,
        ),
      ),
      throwsStateError,
    );
    expect(() => podcastShareUrl('../admin'), throwsArgumentError);
  });
}
