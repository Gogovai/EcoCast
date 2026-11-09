import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/core/share/share_models.dart';
import 'package:ecocast/core/share/share_urls.dart';

void main() {
  test('podcast, episode, profile and live-room links use working app paths', () {
    final cases = <(ShareContent, String)>[
      (
        ShareContent.podcast(id: '23', title: 'Podcast'),
        'https://ecocast.vercel.app/podcast/23',
      ),
      (
        ShareContent.episode(id: '49', title: 'Episode'),
        'https://ecocast.vercel.app/episode/49',
      ),
      (
        ShareContent.creatorProfile(id: 'creator_1', title: 'Creator'),
        'https://ecocast.vercel.app/profile/creator_1',
      ),
      (
        ShareContent.liveRoom(id: '42', title: 'Live'),
        'https://ecocast.vercel.app/live-room/42',
      ),
      (
        ShareContent.playlist(id: '11', title: 'Playlist'),
        'https://ecocast.vercel.app/playlist/11',
      ),
      (
        const ShareContent(type: ShareContentType.audiobook, id: '18', title: 'Audiobook'),
        'https://ecocast.vercel.app/audiobooks/18',
      ),
      (
        const ShareContent(
          type: ShareContentType.communityPost,
          id: 'post_23',
          title: 'Community post',
        ),
        'https://ecocast.vercel.app/post/post_23',
      ),
    ];
    for (final entry in cases) {
      final url = generateShareUrl(entry.$1);
      expect(url, entry.$2);
      expect(isValidEcoCastShareUrl(url), isTrue);
      expect(parseShareUrl(url).$1, entry.$1.type);
    }
  });

  test('episode timestamp and referral URLs remain parseable', () {
    final content = ShareContent.episode(id: '49', title: 'Episode');
    final at90 = generateTimestampShareUrl(content, 90);
    expect(at90, 'https://ecocast.vercel.app/episode/49?t=90');
    expect(isValidEcoCastShareUrl(at90), isTrue);
    final referred = generateReferralShareUrl(content, 'creator1');
    expect(referred, 'https://ecocast.vercel.app/episode/49?ref=creator1');
    expect(isValidEcoCastShareUrl(referred), isTrue);
  });

  test('private episode never gets a public share URL', () {
    expect(
      () => generateShareUrl(const ShareContent(
        type: ShareContentType.episode,
        id: '42',
        title: 'Private',
        isPublic: false,
      )),
      throwsStateError,
    );
  });
}
