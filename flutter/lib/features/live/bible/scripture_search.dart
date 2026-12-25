import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'bible_models.dart';

// World English Bible, Protestant Edition (public domain), from eBible.org.
class ScriptureIndex {
  ScriptureIndex([this._asset='assets/bible/engwebp_vpl.txt']);
  final String _asset;
  static final shared = ScriptureIndex();
  static final kjv = ScriptureIndex('assets/bible/kjv_vpl.txt');
  final _text = <String, String>{};
  final _terms = <String, List<String>>{};
  Future<void>? _loading;
  Future<void> load() => _loading ??= _load();
  static final _codes = 'GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SOL ISA JER LAM EZE DAN HOS JOE AMO OBA JON MIC NAH HAB ZEP HAG ZEC MAL MAT MAR LUK JOH ACT ROM 1CO 2CO GAL EPH PHI COL 1TH 2TH 1TI 2TI TIT PHM HEB JAM 1PE 2PE 1JO 2JO 3JO JUD REV'
      .split(' ');
  static final _books = {
    for (final b in BibleBook.all) b.name.toLowerCase().replaceAll(' ', ''): b,
    for (final (i, c) in _codes.indexed) c.toLowerCase(): BibleBook.all[i],
    for (final (name, book) in [
      ('mt', 'Matthew'),
      ('mk', 'Mark'),
      ('lk', 'Luke'),
      ('jn', 'John'),
      ('ps', 'Psalms'),
      ('psalm', 'Psalms'),
      ('phil', 'Philippians'),
      ('jas', 'James'),
      ('1jn', '1 John'),
      ('2jn', '2 John'),
      ('3jn', '3 John'),
    ])
      name: BibleBook.all.firstWhere((b) => b.name == book),
  };
  static BibleBook? book(String name) {
    final key = name.toLowerCase().replaceAll(RegExp(r'[.\s]'), '');
    if (_books[key] != null) return _books[key];
    if (key.length < 3) return null;
    final matches = BibleBook.all
        .where((b) => b.name.toLowerCase().replaceAll(' ', '').startsWith(key))
        .toList();
    return matches.length == 1 ? matches.single : null;
  }

  static const _stop = {
    'the',
    'and',
    'that',
    'with',
    'for',
    'you',
    'your',
    'from',
    'who',
    'will',
    'not',
    'are',
    'was',
    'his',
    'her',
    'all',
    'but',
    'him',
    'have',
    'they',
    'said',
    'them',
    'this',
    'she',
    'has',
    'let',
    'can',
    'its',
    'shall',
    'unto',
    'what',
    'when',
    'there',
    'their',
    'about',
    'says',
    'verse',
    'bible',
  };
  static final _words = RegExp('[a-z]+');
  static const _related = {
    'worry': 'anxious',
    'worried': 'anxious',
    'anxiety': 'anxious',
    'scared': 'afraid',
    'fearful': 'afraid',
    'strengthens': 'strength',
    'strengthened': 'strength',
    'loved': 'love',
    'loves': 'love',
    'enemies': 'enemy',
    'forgives': 'forgive',
    'forgiven': 'forgive',
    'tired': 'weary',
    'burdened': 'burden',
    'burdens': 'burden',
    'clothes': 'clothing',
    'shepherds': 'shepherd',
    'needs': 'need',
    'praying': 'pray',
    'prayer': 'pray',
    'light': 'light',
  };
  static Set<String> _tokens(String text) => _words
      .allMatches(text.toLowerCase())
      .map((m) => m[0]!)
      .where((w) => w.length > 2 && !_stop.contains(w))
      .map((w) => _related[w] ?? w)
      .toSet();
  Future<void> _load() async {
    try {
      final content = await rootBundle.loadString(
        _asset,
      );
      for (final line in content.split('\n')) {
        final first = line.indexOf(' '), second = line.indexOf(' ', first + 1);
        if (first < 0 || second < 0) continue;
        final name = _books[line.substring(0, first).toLowerCase()]!.name;
        final ref = '$name ${line.substring(first + 1, second)}';
        final verse = line.substring(second + 1).trim();
        _text[ref] = verse;
        if (identical(this,kjv)) continue;
        for (final term in _tokens(verse)) {
          (_terms[term] ??= []).add(ref);
        }
      }
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }

  Future<String?> verse(String reference) async {
    await load();
    return _text[reference];
  }

  Future<List<String>> suggest(String query, {bool automatic = false}) async {
    final tokens = _tokens(query);
    if (tokens.length < 2) return [];
    await load();
    final scores = <String, double>{}, hits = <String, int>{};
    for (final term in tokens.take(30)) {
      final refs = _terms[term];
      if (refs == null) continue;
      final weight = math.log(1 + _text.length / refs.length);
      for (final ref in refs) {
        scores[ref] = (scores[ref] ?? 0) + weight;
        hits[ref] = (hits[ref] ?? 0) + 1;
      }
    }
    // Familiar retellings can share little vocabulary with the translation.
    const paraphrases = {
      'Philippians 4:13': 'through Christ who gives me strength I can do anything accomplish everything',
      'Psalms 23:1': 'the Lord takes care of me like a shepherd provides everything I need lack nothing',
      'John 3:16': 'God loved the whole world so much he gave his only son whoever believes has eternal life',
      'Matthew 11:28': 'come to Jesus tired exhausted carrying heavy burdens he will give you rest',
      '1 Peter 5:7': 'give God all your worries anxiety because he cares about you',
      'Matthew 6:34': 'stop worrying about tomorrow today has enough trouble of its own',
      'Matthew 7:12': 'treat other people the way you want them to treat you',
      'Luke 6:27': 'love your enemies do good to people who hate you',
    };
    for(final entry in paraphrases.entries){
      final overlap=tokens.intersection(_tokens(entry.value)).length;
      if(overlap>=3 && overlap>=tokens.length*.5){
        scores[entry.key]=(scores[entry.key]??0)+overlap*8;
        hits[entry.key]=math.max(hits[entry.key]??0,overlap);
      }
    }
    final ranked =
        scores.keys
            .where(
              (r) =>
                  hits[r]! >=
                  (automatic ? math.max(3, (tokens.length * 0.55).ceil()) : 2),
            )
            .toList()
          ..sort((a, b) => scores[b]!.compareTo(scores[a]!));
    return ranked.take(4).toList();
  }
}
