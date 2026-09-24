import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import 'bible_models.dart';

class ScriptureBroadcastNotifier extends Notifier<ScripturePassage?> {
  RealtimeChannel? _channel;
  int _roomId = 0;

  @override
  ScripturePassage? build() => null;

  void subscribe(int roomId) {
    _dispose();
    _roomId = roomId;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;

    _channel = client.channel('scripture:$roomId');
    _channel!
        .onBroadcast(
          event: 'scripture_shared',
          callback: (payload) {
            try {
              final data = Map<String, dynamic>.from(payload as Map);
              state = _passageFromJson(data);
            } catch (e) {
              debugPrint('[scripture_broadcast] parse error: $e');
            }
          },
        )
        .onBroadcast(
          event: 'scripture_clear',
          callback: (_) {
            state = null;
          },
        )
        .subscribe();
  }

  void broadcast(ScripturePassage passage) {
    state = passage;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;
    final ch = client.channel('scripture:$_roomId');
    ch.sendBroadcastMessage(
      event: 'scripture_shared',
      payload: _passageToJson(passage),
    );
  }

  void clear() {
    state = null;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;
    client.channel('scripture:$_roomId').sendBroadcastMessage(
          event: 'scripture_clear',
          payload: <String, dynamic>{},
        );
  }

  void _dispose() {
    _channel?.unsubscribe();
    _channel = null;
    state = null;
  }

  static Map<String, dynamic> _passageToJson(ScripturePassage p) => {
        'version': p.version,
        'book': p.book,
        'chapter': p.chapter,
        'verseStart': p.verseStart,
        'verseEnd': p.verseEnd,
        'reference': p.reference,
        'fullText': p.fullText,
        'verses': p.verses
            .map((v) => {
                  'book': v.book,
                  'chapter': v.chapter,
                  'verse': v.verse,
                  'text': v.text,
                })
            .toList(),
      };

  static ScripturePassage _passageFromJson(Map<String, dynamic> json) {
    final version = json['version'] as String? ?? 'KJV';
    final rawVerses = json['verses'];
    final verses = <BibleVerse>[];
    if (rawVerses is List) {
      for (final v in rawVerses) {
        final m = v is Map ? v : <String, dynamic>{};
        final String book = '${m['book'] ?? ''}';
        final int chapter = m['chapter'] is int
            ? m['chapter'] as int
            : int.tryParse('${m['chapter']}') ?? 0;
        final int verse = m['verse'] is int
            ? m['verse'] as int
            : int.tryParse('${m['verse']}') ?? 0;
        final String text = '${m['text'] ?? ''}';
        if (text.isNotEmpty) {
          verses.add(BibleVerse(
            version: version,
            book: book,
            chapter: chapter,
            verse: verse,
            text: text,
          ));
        }
      }
    }
    return ScripturePassage(
      version: version,
      book: json['book'] as String? ?? '',
      chapter: json['chapter'] is int
          ? json['chapter'] as int
          : int.tryParse('${json['chapter']}') ?? 0,
      verseStart: json['verseStart'] is int
          ? json['verseStart'] as int
          : int.tryParse('${json['verseStart']}') ?? 0,
      verseEnd: json['verseEnd'] is int
          ? json['verseEnd'] as int
          : int.tryParse('${json['verseEnd']}') ?? 0,
      verses: verses,
    );
  }
}

final scriptureBroadcastProvider =
    NotifierProvider<ScriptureBroadcastNotifier, ScripturePassage?>(
  ScriptureBroadcastNotifier.new,
);
