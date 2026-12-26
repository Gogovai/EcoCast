import 'package:ecocast/core/share/content_key.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/core/share/share_models.dart';
import 'package:ecocast/core/share/share_urls.dart';

void main() {
  ContentKey.remember('episode', 49, '25a600ff-90d8-4c2b-b400-8080ab1fffff');
  ContentKey.remember('podcast', 23, '25a600ff-90d8-4c2b-b400-8080ab1fffff');
  ContentKey.remember('live-room', 42, '25a600ff-90d8-4c2b-b400-8080ab1fffff');
  ContentKey.remember('playlist', 11, '25a600ff-90d8-4c2b-b400-8080ab1fffff');

  test(
    'podcast, episode, profile and live-room links use working app paths',
    () {
      final cases = <(ShareContent, String)>[
        (
          ShareContent.podcast(id: '23', title: 'Podcast'),
          'https://ecocast.vercel.app/podcast/s_JaYA_5DYTCu0AICAqx___w',
        ),
        (
          ShareContent.episode(id: '49', title: 'Episode'),
          'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w',
        ),
        (
          ShareContent.creatorProfile(id: 'creator_1', title: 'Creator'),
          'https://ecocast.vercel.app/profile/creator_1',
        ),
        (
          ShareContent.liveRoom(id: '42', title: 'Live'),
          'https://ecocast.vercel.app/live-room/s_JaYA_5DYTCu0AICAqx___w',
        ),
        (
          ShareContent.playlist(id: '11', title: 'Playlist'),
          'https://ecocast.vercel.app/playlist/s_JaYA_5DYTCu0AICAqx___w',
        ),
        (
          const ShareContent(
            type: ShareContentType.audiobook,
            id: '18',
            title: 'Audiobook',
          ),
          'https://ecocast.vercel.app/audiobook/18',
        ),
      ];
      for (final entry in cases) {
        final url = generateShareUrl(entry.$1);
        expect(url, entry.$2);
        expect(isValidEcoCastShareUrl(url), isTrue);
        expect(parseShareUrl(url).$1, entry.$1.type);
      }
    },
  );

  test('episode timestamp and referral URLs remain parseable', () {
    final content = ShareContent.episode(id: '49', title: 'Episode');
    final at90 = generateTimestampShareUrl(content, 90);
    expect(
      at90,
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w?t=90',
    );
    expect(isValidEcoCastShareUrl(at90), isTrue);
    final referred = generateReferralShareUrl(content, 'creator1');
    expect(
      referred,
      'https://ecocast.vercel.app/episode/s_JaYA_5DYTCu0AICAqx___w?ref=creator1',
    );
    expect(isValidEcoCastShareUrl(referred), isTrue);
  });

  test('private episode never gets a public share URL', () {
    expect(
      () => generateShareUrl(
        const ShareContent(
          type: ShareContentType.episode,
          id: '42',
          title: 'Private',
          isPublic: false,
        ),
      ),
      throwsStateError,
    );
  });
}
