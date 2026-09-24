import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import 'bible_models.dart';

class ScriptureBroadcastNotifier extends Notifier<ScripturePassage?> {
  RealtimeChannel? _channel;
  int _roomId = 0;
  bool _subscribedToRoom = false;

  @override
  ScripturePassage? build() => null;

  void subscribe(int roomId) {
    // Re-subscribing for the same room (overlay remount, layout rebuild)
    // must NOT tear down a passage that is currently on screen.
    if (_subscribedToRoom && _roomId == roomId) return;
    _dispose();
    _roomId = roomId;
    _subscribedToRoom = true;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;

    _channel = client.channel('scripture:$roomId');
    _channel!
        .onBroadcast(
          event: 'scripture_shared',
          callback: (payload) {
            try {
              final data = Map<String, dynamic>.from(payload as Map);
              applySharedPayload(data);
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

  /// Applies a `scripture_shared` payload to local state.
  ///
  /// Guards: a payload that parses to no verse text must never replace a
  /// passage that is already on screen (that produced the "empty card with
  /// only the reference label" state). If the payload carries `fullText`
  /// but no structured verses, the text is recovered as a single verse.
  @visibleForTesting
  void applySharedPayload(Map<String, dynamic> data) {
    final parsed = _passageFromJson(data);
    if (parsed.verses.isNotEmpty) {
      state = parsed;
      return;
    }
    final fullText = data['fullText']?.toString() ?? '';
    if (fullText.isNotEmpty) {
      state = ScripturePassage(
        version: parsed.version,
        book: parsed.book,
        chapter: parsed.chapter,
        verseStart: parsed.verseStart,
        verseEnd: parsed.verseEnd,
        verses: [
          BibleVerse(
            version: parsed.version,
            book: parsed.book,
            chapter: parsed.chapter,
            verse: parsed.verseStart,
            text: fullText,
          ),
        ],
      );
      return;
    }
    if (state != null) {
      debugPrint(
        '[scripture_broadcast] ignoring empty payload while a passage is on screen',
      );
      return;
    }
    state = parsed;
  }

  void broadcast(ScripturePassage passage) {
    state = passage;
    _send('scripture_shared', _passageToJson(passage));
  }

  void clear() {
    state = null;
    _send('scripture_clear', <String, dynamic>{});
  }

  /// Local-only dismissal (listener tapping "Tap to dismiss") — must not
  /// clear the host's overlay for everyone else.
  void dismissLocal() {
    state = null;
  }

  /// Sends on the already-subscribed channel when possible (websocket push,
  /// no extra channel objects). Falls back to a one-off channel that is
  /// removed again so repeated sends cannot leak channels into the client's
  /// channel list.
  void _send(String event, Map<String, dynamic> payload) {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;
    final subscribed = _channel;
    if (subscribed != null && _roomId != 0) {
      subscribed.sendBroadcastMessage(event: event, payload: payload);
      return;
    }
    if (_roomId == 0) return;
    final oneOff = client.channel('scripture:$_roomId');
    oneOff
        .sendBroadcastMessage(event: event, payload: payload)
        .whenComplete(() => client.removeChannel(oneOff));
  }

  void _dispose() {
    _channel?.unsubscribe();
    _channel = null;
    _subscribedToRoom = false;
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
