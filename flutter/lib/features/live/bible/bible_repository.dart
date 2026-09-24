import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'bible_models.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Bible Repository — fetches scriptures from the Midvash Bible API.
///
/// API: https://api.midvash.com (free, no auth required)
/// Caches fetched scriptures locally to minimize API calls.
/// ═══════════════════════════════════════════════════════════════════════

class BibleRepository {
  BibleRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _baseUrl = 'https://api.midvash.com';

  // ── In-memory cache ────────────────────────────────────────────────
  final Map<String, BibleVerse> _verseCache = {};
  final Map<String, ScripturePassage> _passageCache = {};

  String _verseKey(String version, String book, int chapter, int verse) =>
      '$version:$book:$chapter:$verse';

  String _passageKey(String version, String book, int chapter, int start, int end) =>
      '$version:$book:$chapter:$start-$end';

  /// Fetch a single verse.
  Future<BibleVerse?> getVerse({
    required String version,
    required String book,
    required int chapter,
    required int verse,
  }) async {
    final key = _verseKey(version, book, chapter, verse);
    if (_verseCache.containsKey(key)) return _verseCache[key];

    try {
      final uri = Uri.parse('$_baseUrl/$version/$book/$chapter/$verse');
      final response = await _client.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text = data['text']?.toString() ?? data['verse']?.toString() ?? '';
        if (text.isNotEmpty) {
          final bibleVerse = BibleVerse(
            version: version,
            book: book,
            chapter: chapter,
            verse: verse,
            text: text,
          );
          _verseCache[key] = bibleVerse;
          return bibleVerse;
        }
      }
    } catch (e) {
      // API error — return null
    }
    return null;
  }

  /// Fetch a passage (range of consecutive verses).
  Future<ScripturePassage?> getPassage({
    required String version,
    required String book,
    required int chapter,
    required int verseStart,
    required int verseEnd,
  }) async {
    final key = _passageKey(version, book, chapter, verseStart, verseEnd);
    if (_passageCache.containsKey(key)) return _passageCache[key];

    try {
      final verses = <BibleVerse>[];
      for (var v = verseStart; v <= verseEnd; v++) {
        final verse = await getVerse(
          version: version,
          book: book,
          chapter: chapter,
          verse: v,
        );
        if (verse != null) {
          verses.add(verse);
        }
      }

      if (verses.isNotEmpty) {
        final passage = ScripturePassage(
          version: version,
          book: book,
          chapter: chapter,
          verseStart: verseStart,
          verseEnd: verseEnd,
          verses: verses,
        );
        _passageCache[key] = passage;
        return passage;
      }
    } catch (e) {
      // API error — return null
    }
    return null;
  }

  /// Parse a reference string like "John 3:16" or "Psalm 23:1-6" into components.
  static ({String book, int chapter, int verseStart, int verseEnd})? parseReference(
    String reference,
  ) {
    final trimmed = reference.trim();
    // Match patterns like "John 3:16", "1 John 3:16", "Psalm 23:1-6"
    final regex = RegExp(r'^(\d?\s?\w+(?:\s\w+)?)\s+(\d+):(\d+)(?:-(\d+))?$');
    final match = regex.firstMatch(trimmed);
    if (match == null) return null;

    final book = match.group(1)!.trim();
    final chapter = int.tryParse(match.group(2) ?? '');
    final verseStart = int.tryParse(match.group(3) ?? '');

    if (chapter == null || verseStart == null) return null;

    final verseEnd = int.tryParse(match.group(4) ?? '') ?? verseStart;

    return (book: book, chapter: chapter, verseStart: verseStart, verseEnd: verseEnd);
  }

  /// Search for a reference and return the passage.
  Future<ScripturePassage?> searchReference({
    required String version,
    required String reference,
  }) async {
    final parsed = parseReference(reference);
    if (parsed == null) return null;

    return getPassage(
      version: version,
      book: parsed.book,
      chapter: parsed.chapter,
      verseStart: parsed.verseStart,
      verseEnd: parsed.verseEnd,
    );
  }

  /// Get the last N cached scriptures (for offline quick access).
  List<BibleVerse> getRecentVerses({int limit = 20}) {
    return _verseCache.values.toList().reversed.take(limit).toList();
  }

  // ── Verse navigation ──────────────────────────────────────────────

  /// Max verses per chapter used for boundary detection when navigating.
  /// Indexed by 1-based book position (Genesis=1 … Revelation=66).
  static const _maxVersesPerBook = [
    0, // placeholder for 0-index
    50, 40, 27, 36, 34, 24, 21, 4, 31, 24, // Gen–1Sam
    22, 25, 29, 10, 13, 10, 14, 42, 150, 31, // 1Kings–Prov
    12, 14, 8, 12, 1, 3, 14, 3, 14, 10, // Ecc–Dan
    3, 3, 5, 3, 3, 3, 2, 1, 3, 1, // Hos–Obad
    4, 7, 8, 3, 2, 1, 1, // Jon–Mal
    28, 16, 24, 21, 28, 16, 16, 13, 6, 6, // Matt–2Cor
    4, 4, 5, 5, 6, 5, 6, 4, 7, // Gal–Phlm
    13, 5, 5, 3, 5, 1, 1, 1, 22 // Heb–Rev
  ];

  int _bookIndex(String book) {
    final names = BibleBook.all.map((b) => b.name).toList();
    for (var i = 0; i < names.length; i++) {
      if (names[i].toLowerCase() == book.toLowerCase()) return i + 1;
    }
    return 1;
  }

  int _chapterVerseCount(String book, int chapter) {
    final idx = _bookIndex(book);
    if (idx < _maxVersesPerBook.length) return _maxVersesPerBook[idx];
    return 50; // safe fallback
  }

  /// Navigate to the previous verse. Returns the verse, or null if at Gen 1:1.
  Future<BibleVerse?> previousVerse({
    required String version,
    required String book,
    required int chapter,
    required int verse,
  }) async {
    if (verse > 1) {
      return getVerse(version: version, book: book, chapter: chapter, verse: verse - 1);
    }
    // At first verse of chapter → go to last verse of previous chapter.
    final bookIdx = _bookIndex(book);
    if (chapter > 1) {
      final prevChapterMax = _chapterVerseCount(book, chapter - 1);
      return getVerse(version: version, book: book, chapter: chapter - 1, verse: prevChapterMax);
    }
    if (bookIdx > 1) {
      final prevBook = BibleBook.all[bookIdx - 2].name;
      final prevBookChapters = BibleBook.all[bookIdx - 2].chapters;
      final lastVerseInPrevBook = _chapterVerseCount(prevBook, prevBookChapters);
      return getVerse(version: version, book: prevBook, chapter: prevBookChapters, verse: lastVerseInPrevBook);
    }
    return null;
  }

  /// Navigate to the next verse. Returns null if beyond Revelation 22:21.
  Future<BibleVerse?> nextVerse({
    required String version,
    required String book,
    required int chapter,
    required int verse,
  }) async {
    final maxV = _chapterVerseCount(book, chapter);
    if (verse < maxV) {
      // Try the next verse — if null, chapter actually has fewer verses.
      final v = await getVerse(version: version, book: book, chapter: chapter, verse: verse + 1);
      if (v != null) return v;
    }
    // At last verse of chapter → go to first verse of next chapter.
    final bookIdx = _bookIndex(book);
    final bookData = BibleBook.all[bookIdx - 1];
    if (chapter < bookData.chapters) {
      return getVerse(version: version, book: book, chapter: chapter + 1, verse: 1);
    }
    // At last chapter of book → first verse of next book.
    if (bookIdx < BibleBook.all.length) {
      final nextBook = BibleBook.all[bookIdx].name;
      return getVerse(version: version, book: nextBook, chapter: 1, verse: 1);
    }
    return null;
  }

  /// Clear the cache.
  void clearCache() {
    _verseCache.clear();
    _passageCache.clear();
  }
}

/// Provider for the Bible repository.
final bibleRepositoryProvider = Provider<BibleRepository>((ref) {
  return BibleRepository();
});
