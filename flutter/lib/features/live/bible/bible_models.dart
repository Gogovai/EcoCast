/// ═══════════════════════════════════════════════════════════════════════
/// Bible data models for the Bible Control feature.
///
/// Uses the Midvash Bible API (free, no auth required).
/// Supports 5 versions: KJV, NKJV, NIV, NASB, NLT.
/// ═══════════════════════════════════════════════════════════════════════
library;

/// A Bible version (e.g., KJV, NKJV, NIV, NASB, NLT).
class BibleVersion {
  const BibleVersion({
    required this.id,
    required this.name,
    required this.abbreviation,
  });

  final String id;
  final String name;
  final String abbreviation;

  static const all = [
    BibleVersion(id: 'kjv', name: 'King James Version', abbreviation: 'KJV'),
    BibleVersion(id: 'nkjv', name: 'New King James Version', abbreviation: 'NKJV'),
    BibleVersion(id: 'niv', name: 'New International Version', abbreviation: 'NIV'),
    BibleVersion(id: 'nasb', name: 'New American Standard Bible', abbreviation: 'NASB'),
    BibleVersion(id: 'nlt', name: 'New Living Translation', abbreviation: 'NLT'),
  ];
}

/// A Bible book (e.g., Genesis, John, Psalms).
class BibleBook {
  const BibleBook({
    required this.name,
    required this.chapters,
    this.testament = 'OT',
  });

  final String name;
  final int chapters;
  final String testament; // 'OT' or 'NT'

  static const oldTestament = [
    BibleBook(name: 'Genesis', chapters: 50),
    BibleBook(name: 'Exodus', chapters: 40),
    BibleBook(name: 'Leviticus', chapters: 27),
    BibleBook(name: 'Numbers', chapters: 36),
    BibleBook(name: 'Deuteronomy', chapters: 34),
    BibleBook(name: 'Joshua', chapters: 24),
    BibleBook(name: 'Judges', chapters: 21),
    BibleBook(name: 'Ruth', chapters: 4),
    BibleBook(name: '1 Samuel', chapters: 31),
    BibleBook(name: '2 Samuel', chapters: 24),
    BibleBook(name: '1 Kings', chapters: 22),
    BibleBook(name: '2 Kings', chapters: 25),
    BibleBook(name: '1 Chronicles', chapters: 29),
    BibleBook(name: '2 Chronicles', chapters: 36),
    BibleBook(name: 'Ezra', chapters: 10),
    BibleBook(name: 'Nehemiah', chapters: 13),
    BibleBook(name: 'Esther', chapters: 10),
    BibleBook(name: 'Job', chapters: 42),
    BibleBook(name: 'Psalms', chapters: 150),
    BibleBook(name: 'Proverbs', chapters: 31),
    BibleBook(name: 'Ecclesiastes', chapters: 12),
    BibleBook(name: 'Song of Solomon', chapters: 8),
    BibleBook(name: 'Isaiah', chapters: 66),
    BibleBook(name: 'Jeremiah', chapters: 52),
    BibleBook(name: 'Lamentations', chapters: 5),
    BibleBook(name: 'Ezekiel', chapters: 48),
    BibleBook(name: 'Daniel', chapters: 12),
    BibleBook(name: 'Hosea', chapters: 14),
    BibleBook(name: 'Joel', chapters: 3),
    BibleBook(name: 'Amos', chapters: 9),
    BibleBook(name: 'Obadiah', chapters: 1),
    BibleBook(name: 'Jonah', chapters: 4),
    BibleBook(name: 'Micah', chapters: 7),
    BibleBook(name: 'Nahum', chapters: 3),
    BibleBook(name: 'Habakkuk', chapters: 3),
    BibleBook(name: 'Zephaniah', chapters: 3),
    BibleBook(name: 'Haggai', chapters: 2),
    BibleBook(name: 'Zechariah', chapters: 14),
    BibleBook(name: 'Malachi', chapters: 4),
  ];

  static const newTestament = [
    BibleBook(name: 'Matthew', chapters: 28, testament: 'NT'),
    BibleBook(name: 'Mark', chapters: 16, testament: 'NT'),
    BibleBook(name: 'Luke', chapters: 24, testament: 'NT'),
    BibleBook(name: 'John', chapters: 21, testament: 'NT'),
    BibleBook(name: 'Acts', chapters: 28, testament: 'NT'),
    BibleBook(name: 'Romans', chapters: 16, testament: 'NT'),
    BibleBook(name: '1 Corinthians', chapters: 16, testament: 'NT'),
    BibleBook(name: '2 Corinthians', chapters: 13, testament: 'NT'),
    BibleBook(name: 'Galatians', chapters: 6, testament: 'NT'),
    BibleBook(name: 'Ephesians', chapters: 6, testament: 'NT'),
    BibleBook(name: 'Philippians', chapters: 4, testament: 'NT'),
    BibleBook(name: 'Colossians', chapters: 4, testament: 'NT'),
    BibleBook(name: '1 Thessalonians', chapters: 5, testament: 'NT'),
    BibleBook(name: '2 Thessalonians', chapters: 3, testament: 'NT'),
    BibleBook(name: '1 Timothy', chapters: 6, testament: 'NT'),
    BibleBook(name: '2 Timothy', chapters: 4, testament: 'NT'),
    BibleBook(name: 'Titus', chapters: 3, testament: 'NT'),
    BibleBook(name: 'Philemon', chapters: 1, testament: 'NT'),
    BibleBook(name: 'Hebrews', chapters: 13, testament: 'NT'),
    BibleBook(name: 'James', chapters: 5, testament: 'NT'),
    BibleBook(name: '1 Peter', chapters: 5, testament: 'NT'),
    BibleBook(name: '2 Peter', chapters: 3, testament: 'NT'),
    BibleBook(name: '1 John', chapters: 5, testament: 'NT'),
    BibleBook(name: '2 John', chapters: 1, testament: 'NT'),
    BibleBook(name: '3 John', chapters: 1, testament: 'NT'),
    BibleBook(name: 'Jude', chapters: 1, testament: 'NT'),
    BibleBook(name: 'Revelation', chapters: 22, testament: 'NT'),
  ];

  static const all = [...oldTestament, ...newTestament];
}

/// A single Bible verse.
class BibleVerse {
  const BibleVerse({
    required this.version,
    required this.book,
    required this.chapter,
    required this.verse,
    required this.text,
  });

  final String version;
  final String book;
  final int chapter;
  final int verse;
  final String text;

  String get reference => '$book $chapter:$verse';
  String get shortReference => '$book $chapter:$verse';
}

/// A scripture passage (one or more consecutive verses).
class ScripturePassage {
  const ScripturePassage({
    required this.version,
    required this.book,
    required this.chapter,
    required this.verseStart,
    required this.verseEnd,
    required this.verses,
  });

  final String version;
  final String book;
  final int chapter;
  final int verseStart;
  final int verseEnd;
  final List<BibleVerse> verses;

  String get reference {
    if (verseStart == verseEnd) return '$book $chapter:$verseStart';
    return '$book $chapter:$verseStart-$verseEnd';
  }

  String get fullText => verses.map((v) => v.text).join(' ');

  int get verseCount => verseEnd - verseStart + 1;
}
