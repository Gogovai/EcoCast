import 'package:flutter_test/flutter_test.dart';

import 'package:ecocast/features/discover/category_photography.dart';

void main() {
  const liveCategorySlugs = <String>[
    'technology',
    'business',
    'health',
    'finance',
    'education',
    'faith',
    'comedy',
    'sports',
    'science',
    'news',
    'music',
    'gaming',
    'history',
    'true-crime',
    'arts',
  ];

  test('all current backend categories have distinct professional photos', () {
    expect(categoryPhotoIds.keys.toSet(), containsAll(liveCategorySlugs));
    final covers = <String>{};
    for (final slug in liveCategorySlugs) {
      final cover = categoryPhotoUrl(slug);
      expect(cover, startsWith('https://images.unsplash.com/photo-'));
      expect(cover, contains('fit=crop'));
      expect(cover, contains('w=480&h=480'));
      expect(covers.add(cover), isTrue, reason: '$slug reused another cover');
    }
  });

  test('slugs are trimmed and normalized; names support old cached rows', () {
    expect(
      categoryPhotoUrl('  TRUE-CRIME  '),
      categoryPhotoUrl('true-crime'),
    );
    expect(
      categoryPhotoUrl('', name: 'Gaming'),
      categoryPhotoUrl('gaming'),
    );
  });

  test('unknown backend categories show a reliable photographic fallback', () {
    final cover = categoryPhotoUrl('new-uncurated-category');
    expect(cover, startsWith('https://images.unsplash.com/photo-'));
    expect(cover, isNotEmpty);
  });
}
