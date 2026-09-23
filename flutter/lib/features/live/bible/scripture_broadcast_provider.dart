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
            } catch (_) {}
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
    final verses = (json['verses'] as List? ?? []).map((v) {
      final m = v as Map<String, dynamic>;
      return BibleVerse(
        version: version,
        book: m['book'] as String? ?? '',
        chapter: m['chapter'] as int? ?? 0,
        verse: m['verse'] as int? ?? 0,
        text: m['text'] as String? ?? '',
      );
    }).toList();
    return ScripturePassage(
      version: json['version'] as String? ?? 'KJV',
      book: json['book'] as String? ?? '',
      chapter: json['chapter'] as int? ?? 0,
      verseStart: json['verseStart'] as int? ?? 0,
      verseEnd: json['verseEnd'] as int? ?? 0,
      verses: verses,
    );
  }
}

final scriptureBroadcastProvider =
    NotifierProvider<ScriptureBroadcastNotifier, ScripturePassage?>(
  ScriptureBroadcastNotifier.new,
);
