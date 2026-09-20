import 'package:flutter/foundation.dart';

/// Audiobooks (Podbean 2025 §2 `Audiobook support`, §24 section 6, §25
/// `Audiobooks` filter chip).
///
/// Podbean surfaces audiobooks as an optional library alongside podcasts:
/// a horizontal Home carousel, a Discover filter chip, and its own browse
/// grid. Cover art is rendered from [coverHue]/[coverInitials] rather than a
/// remote image so the section works offline and in tests.
@immutable
class Audiobook {
  const Audiobook({
    required this.id,
    required this.title,
    required this.author,
    required this.narrator,
    required this.genre,
    required this.length,
    required this.rating,
    required this.chapters,
    this.series,
    this.isFree = false,
    this.coverHue = 0,
    this.coverInitials = '',
  });

  final String id;
  final String title;
  final String author;
  final String narrator;
  final AudiobookGenre genre;

  /// Total runtime.
  final Duration length;
  final double rating;
  final List<AudiobookChapter> chapters;

  /// Series name, when the title belongs to one.
  final String? series;

  /// Included without a Premium+ subscription.
  final bool isFree;

  /// Hue (0–360) used for the generated cover gradient.
  final double coverHue;
  final String coverInitials;
}

@immutable
class AudiobookChapter {
  const AudiobookChapter({
    required this.number,
    required this.title,
    required this.length,
  });

  final int number;
  final String title;
  final Duration length;
}

enum AudiobookGenre {
  all('All'),
  fiction('Fiction'),
  business('Business'),
  selfHelp('Self-Help'),
  history('History'),
  science('Science'),
  biography('Biography');

  const AudiobookGenre(this.label);

  final String label;
}

const List<Audiobook> audiobooks = [
  Audiobook(
    id: 'ab-quiet-signal',
    title: 'The Quiet Signal',
    author: 'Marta Reyes',
    narrator: 'Dana Whitfield',
    genre: AudiobookGenre.fiction,
    length: Duration(hours: 9, minutes: 12),
    rating: 4.8,
    series: 'Signal Trilogy',
    isFree: true,
    coverHue: 205,
    coverInitials: 'QS',
    chapters: [
      AudiobookChapter(number: 1, title: 'Chapter 1 — Static', length: Duration(minutes: 41)),
      AudiobookChapter(number: 2, title: 'Chapter 2 — The Relay', length: Duration(minutes: 48)),
      AudiobookChapter(number: 3, title: 'Chapter 3 — Night Shift', length: Duration(minutes: 39)),
      AudiobookChapter(number: 4, title: 'Chapter 4 — Carrier Wave', length: Duration(minutes: 52)),
    ],
  ),
  Audiobook(
    id: 'ab-compounding-hours',
    title: 'Compounding Hours',
    author: 'Idris Bello',
    narrator: 'Idris Bello',
    genre: AudiobookGenre.business,
    length: Duration(hours: 6, minutes: 40),
    rating: 4.6,
    coverHue: 158,
    coverInitials: 'CH',
    chapters: [
      AudiobookChapter(number: 1, title: 'The Ninety-Minute Rule', length: Duration(minutes: 34)),
      AudiobookChapter(number: 2, title: 'Deep Work Ledgers', length: Duration(minutes: 42)),
      AudiobookChapter(number: 3, title: 'Saying No Gently', length: Duration(minutes: 31)),
    ],
  ),
  Audiobook(
    id: 'ab-slow-mornings',
    title: 'Slow Mornings',
    author: 'Hana Okada',
    narrator: 'Grace Lindqvist',
    genre: AudiobookGenre.selfHelp,
    length: Duration(hours: 4, minutes: 55),
    rating: 4.4,
    isFree: true,
    coverHue: 32,
    coverInitials: 'SM',
    chapters: [
      AudiobookChapter(number: 1, title: 'Before the First Screen', length: Duration(minutes: 28)),
      AudiobookChapter(number: 2, title: 'Light, Water, Air', length: Duration(minutes: 33)),
      AudiobookChapter(number: 3, title: 'The Long Breakfast', length: Duration(minutes: 26)),
    ],
  ),
  Audiobook(
    id: 'ab-cartographers-debt',
    title: "The Cartographer's Debt",
    author: 'Piotr Nowak',
    narrator: 'Alan Mercer',
    genre: AudiobookGenre.history,
    length: Duration(hours: 11, minutes: 5),
    rating: 4.7,
    coverHue: 275,
    coverInitials: 'CD',
    chapters: [
      AudiobookChapter(number: 1, title: 'Margins and Errors', length: Duration(minutes: 46)),
      AudiobookChapter(number: 2, title: 'The Survey of 1812', length: Duration(minutes: 55)),
      AudiobookChapter(number: 3, title: 'Border Rivers', length: Duration(minutes: 51)),
    ],
  ),
  Audiobook(
    id: 'ab-fungal-mind',
    title: 'The Fungal Mind',
    author: 'Dr. Amara Osei',
    narrator: 'Dr. Amara Osei',
    genre: AudiobookGenre.science,
    length: Duration(hours: 7, minutes: 22),
    rating: 4.9,
    coverHue: 92,
    coverInitials: 'FM',
    chapters: [
      AudiobookChapter(number: 1, title: 'Networks Underground', length: Duration(minutes: 44)),
      AudiobookChapter(number: 2, title: 'Exchange Rates', length: Duration(minutes: 38)),
      AudiobookChapter(number: 3, title: 'Signals or Noise', length: Duration(minutes: 49)),
    ],
  ),
  Audiobook(
    id: 'ab-wire-and-ash',
    title: 'Wire and Ash',
    author: 'Tomas Bergen',
    narrator: 'Reuben Hale',
    genre: AudiobookGenre.biography,
    length: Duration(hours: 8, minutes: 30),
    rating: 4.5,
    coverHue: 12,
    coverInitials: 'WA',
    chapters: [
      AudiobookChapter(number: 1, title: 'Apprentice', length: Duration(minutes: 37)),
      AudiobookChapter(number: 2, title: 'The Great Rewire', length: Duration(minutes: 47)),
      AudiobookChapter(number: 3, title: 'Fault Lines', length: Duration(minutes: 40)),
    ],
  ),
  Audiobook(
    id: 'ab-lantern-district',
    title: 'Lantern District',
    author: 'Marta Reyes',
    narrator: 'Dana Whitfield',
    genre: AudiobookGenre.fiction,
    length: Duration(hours: 10, minutes: 2),
    rating: 4.6,
    series: 'Signal Trilogy',
    coverHue: 315,
    coverInitials: 'LD',
    chapters: [
      AudiobookChapter(number: 1, title: 'Chapter 1 — Arrivals', length: Duration(minutes: 43)),
      AudiobookChapter(number: 2, title: 'Chapter 2 — The Registry', length: Duration(minutes: 50)),
      AudiobookChapter(number: 3, title: 'Chapter 3 — Blackout', length: Duration(minutes: 44)),
    ],
  ),
  Audiobook(
    id: 'ab-negotiating-calm',
    title: 'Negotiating Calm',
    author: 'Idris Bello',
    narrator: 'Priya Raman',
    genre: AudiobookGenre.business,
    length: Duration(hours: 5, minutes: 18),
    rating: 4.3,
    coverHue: 190,
    coverInitials: 'NC',
    chapters: [
      AudiobookChapter(number: 1, title: 'Positions', length: Duration(minutes: 30)),
      AudiobookChapter(number: 2, title: 'Interests', length: Duration(minutes: 36)),
      AudiobookChapter(number: 3, title: 'Closing Quietly', length: Duration(minutes: 27)),
    ],
  ),
];

/// Formats a runtime the way the library rows do, e.g. `9h 12m`.
String formatAudiobookLength(Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  if (hours == 0) return '${minutes}m';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}
