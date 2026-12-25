import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'bible_models.dart';
import 'scripture_search.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Bible Repository — fetches scriptures from the Midvash Bible API.
///
/// API: https://api.midvash.com (free, no auth required)
/// Caches fetched scriptures locally to minimize API calls.
/// ═══════════════════════════════════════════════════════════════════════

class BibleRepository {
  BibleRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  // ── In-memory cache ────────────────────────────────────────────────
  final Map<String, BibleVerse> _verseCache = {};
  final Map<String, ScripturePassage> _passageCache = {};

  String _verseKey(String version, String book, int chapter, int verse) =>
      '$version:$book:$chapter:$verse';

  String _passageKey(
    String version,
    String book,
    int chapter,
    int start,
    int end,
  ) => '$version:$book:$chapter:$start-$end';

  /// Fetch a single verse.
  Future<BibleVerse?> getVerse({
    required String version,
    required String book,
    required int chapter,
    required int verse,
  }) async {
    final key = _verseKey(version, book, chapter, verse);
    if (_verseCache.containsKey(key)) return _verseCache[key];

    if (const {'WEB','KJV'}.contains(version.toUpperCase())) {
      final text = await (version.toUpperCase() == 'KJV' ? ScriptureIndex.kjv : ScriptureIndex.shared).verse('$book $chapter:$verse');
      if (text == null || text.isEmpty) return null;
      return _verseCache[key] = BibleVerse(
        version: version.toUpperCase(),
        book: book,
        chapter: chapter,
        verse: verse,
        text: text,
      );
    }
    try {
      final uri = Uri.https(
        'api.midvash.com',
        '${version.toLowerCase()}/$book/$chapter/$verse',
      );
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        if (data['version']?.toString().toUpperCase() != version.toUpperCase())
          return null;
        final text =
            data['text']?.toString() ?? data['verse']?.toString() ?? '';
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
        if (verse == null) return null;
        verses.add(verse);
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
  static ({String book, int chapter, int verseStart, int verseEnd})?
  parseReference(String reference) {
    const numbers = [
      'zero',
      'one',
      'two',
      'three',
      'four',
      'five',
      'six',
      'seven',
      'eight',
      'nine',
      'ten',
      'eleven',
      'twelve',
      'thirteen',
      'fourteen',
      'fifteen',
      'sixteen',
      'seventeen',
      'eighteen',
      'nineteen',
      'twenty',
    ];
    final input = reference
        .toLowerCase()
        .replaceAll(RegExp(r'\bchapter\s+'), '')
        .replaceAll(RegExp(r'\s+verse\s+'), ':')
        .replaceAllMapped(RegExp(r'\b[a-z]+\b'), (m) {
          final n = numbers.indexOf(m[0]!);
          return n < 0 ? m[0]! : n.toString();
        });
    final match = RegExp(
      r'^\s*([1-3]?\s*[a-z][a-z .]*?)\s*(\d+)(?:\s*[:.]\s*|\s+)(\d+)(?:\s*[-–]\s*(\d+))?\s*$',
      caseSensitive: false,
    ).firstMatch(input);
    if (match == null) return null;
    final book = ScriptureIndex.book(match[1]!);
    final chapter = int.tryParse(match[2]!);
    final start = int.tryParse(match[3]!);
    final end = int.tryParse(match[4] ?? match[3]!);
    if (book == null ||
        chapter == null ||
        chapter < 1 ||
        chapter > book.chapters ||
        start == null ||
        end == null ||
        start < 1 ||
        end < start ||
        end > 176 ||
        end - start >= 50)
      return null;
    return (
      book: book.name,
      chapter: chapter,
      verseStart: start,
      verseEnd: end,
    );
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

  int _bookIndex(String book) {
    final names = BibleBook.all.map((b) => b.name).toList();
    for (var i = 0; i < names.length; i++) {
      if (names[i].toLowerCase() == book.toLowerCase()) return i + 1;
    }
    return 1;
  }

  /// Navigate to the previous verse. Returns the verse, or null if at Gen 1:1.
  Future<BibleVerse?> previousVerse({
    required String version,
    required String book,
    required int chapter,
    required int verse,
  }) async {
    if (verse > 1) {
      return getVerse(
        version: version,
        book: book,
        chapter: chapter,
        verse: verse - 1,
      );
    }
    final bookIdx = _bookIndex(book);
    if (chapter == 1 && bookIdx == 1) return null;
    final priorBook = chapter > 1 ? book : BibleBook.all[bookIdx - 2].name;
    final priorChapter = chapter > 1
        ? chapter - 1
        : BibleBook.all[bookIdx - 2].chapters;
    if (const {'WEB','KJV'}.contains(version.toUpperCase())) {
      for (var n = 176; n >= 1; n--) {
        final found = await getVerse(
          version: version,
          book: priorBook,
          chapter: priorChapter,
          verse: n,
        );
        if (found != null) return found;
      }
      return null;
    }
    try {
      final uri = Uri.https(
        'api.midvash.com',
        '${version.toLowerCase()}/$priorBook/$priorChapter',
      );
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final verses = data['verses'];
      if (data['version']?.toString().toUpperCase() != version.toUpperCase() ||
          verses is! List ||
          verses.isEmpty)
        return null;
      return await getVerse(
        version: version,
        book: priorBook,
        chapter: priorChapter,
        verse: verses.length,
      );
    } catch (_) {
      return null;
    }
  }

  /// Navigate to the next verse. Returns null if beyond Revelation 22:21.
  Future<BibleVerse?> nextVerse({
    required String version,
    required String book,
    required int chapter,
    required int verse,
  }) async {
    // Always try the next verse first. If the API says it doesn't exist,
    // fall through to the next chapter — no static table can be trusted
    // for verse counts because they vary per chapter.
    final v = await getVerse(
      version: version,
      book: book,
      chapter: chapter,
      verse: verse + 1,
    );
    if (v != null) return v;
    // At last verse of chapter → go to first verse of next chapter.
    final bookIdx = _bookIndex(book);
    final bookData = BibleBook.all[bookIdx - 1];
    if (chapter < bookData.chapters) {
      return getVerse(
        version: version,
        book: book,
        chapter: chapter + 1,
        verse: 1,
      );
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
