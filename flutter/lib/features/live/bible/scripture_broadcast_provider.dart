import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import 'bible_models.dart';

class ScriptureBroadcastNotifier extends Notifier<ScripturePassage?> {
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  int _roomId = 0;
  bool _subscribedToRoom = false;

  @override
  ScripturePassage? build() {
    ref.onDispose(() => _subscription?.cancel());
    return null;
  }

  void subscribe(int roomId) {
    // Re-subscribing for the same room (overlay remount, layout rebuild)
    // must NOT tear down a passage that is currently on screen.
    if (_subscribedToRoom && _roomId == roomId) return;
    _dispose();
    _roomId = roomId;
    _subscribedToRoom = true;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;

    _subscription = client
        .from('live_room_scriptures')
        .stream(primaryKey: ['room_id'])
        .eq('room_id', roomId)
        .listen(
          (rows) {
            if (_roomId != roomId) return;
            final passage = rows.firstOrNull?['passage'];
            if (passage is Map) {
              applySharedPayload(Map<String, dynamic>.from(passage));
            } else {
              state = null;
            }
          },
          onError: (Object error) {
            debugPrint('Live scripture subscription unavailable');
          },
        );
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

  Future<void> broadcast(ScripturePassage passage) async {
    final previous = state;
    final room = _roomId;
    state = passage;
    try {
      await _persist(_passageToJson(passage), passage);
    } catch (_) {
      if (_roomId == room && identical(state, passage)) state = previous;
      rethrow;
    }
  }

  Future<void> clear() => _persist(null, null);
  void dismissLocal() => state = null;

  Future<void> _persist(
    Map<String, dynamic>? data,
    ScripturePassage? passage,
  ) async {
    final client = SupabaseConfig.tryResolveClient();
    final room = _roomId;
    if (client != null) {
      if (room == 0) throw StateError('Select a live room first');
      await client.from('live_room_scriptures').upsert({
        'room_id': room,
        'passage': data,
      });
    }
    if (_roomId == room) state = passage;
  }

  void _dispose() {
    _subscription?.cancel();
    _subscription = null;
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
        .map(
          (v) => {
            'book': v.book,
            'chapter': v.chapter,
            'verse': v.verse,
            'text': v.text,
          },
        )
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
          verses.add(
            BibleVerse(
              version: version,
              book: book,
              chapter: chapter,
              verse: verse,
              text: text,
            ),
          );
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
