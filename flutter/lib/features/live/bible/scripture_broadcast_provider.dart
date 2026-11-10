import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import 'bible_models.dart';

class ScriptureBroadcastNotifier extends Notifier<ScripturePassage?> {
  ScriptureBroadcastNotifier({this.publishSource});

  @visibleForTesting
  final Future<void> Function(
    int roomId,
    String event,
    Map<String, dynamic> payload,
  )?
  publishSource;

  RealtimeChannel? _channel;
  int _roomId = 0;
  bool _subscribedToRoom = false;
  Object? _lease;
  int _generation = 0;
  int _publishGeneration = 0;

  ({int roomId, int generation, Object? lease}) get roomSession =>
      (roomId: _roomId, generation: _generation, lease: _lease);

  @override
  ScripturePassage? build() {
    ref.onDispose(() {
      _generation++;
      _channel?.unsubscribe();
      _channel = null;
    });
    return null;
  }

  void subscribe(int roomId, {Object? lease}) {
    // Re-subscribing for the same room (overlay remount, layout rebuild)
    // must NOT tear down a passage that is currently on screen.
    if (_subscribedToRoom && _roomId == roomId) {
      _lease = lease;
      return;
    }
    _dispose();
    _roomId = roomId;
    _lease = lease;
    final generation = _generation;
    _subscribedToRoom = true;
    final client = SupabaseConfig.tryResolveClient();
    if (client == null) return;

    _channel = client.channel(
      'scripture:$roomId',
      opts: const RealtimeChannelConfig(private: true),
    );
    _channel!
        .onBroadcast(
          event: 'scripture_shared',
          callback: (payload) {
            if (!ref.mounted || generation != _generation) return;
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
            if (!ref.mounted || generation != _generation) return;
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

  Future<bool> broadcast(ScripturePassage passage) =>
      _publish('scripture_shared', _passageToJson(passage), passage);

  Future<bool> clear() =>
      _publish('scripture_clear', <String, dynamic>{}, null);

  Future<bool> _publish(
    String event,
    Map<String, dynamic> payload,
    ScripturePassage? next,
  ) async {
    final session = roomSession;
    final operation = ++_publishGeneration;
    final previous = state;
    state = next;
    final submitted = await _send(event, payload);
    final current = ref.mounted && session == roomSession;
    if (!submitted && current && operation == _publishGeneration) {
      state = previous;
    }
    return submitted && current;
  }

  /// Local-only dismissal (listener tapping "Tap to dismiss") — must not
  /// clear the host's overlay for everyone else.
  void dismissLocal() {
    state = null;
  }

  /// Publishing always rechecks the current database host role. A private
  /// channel's cached admission permission only permits receiving messages.
  Future<bool> _send(String event, Map<String, dynamic> payload) async {
    final client = SupabaseConfig.tryResolveClient();
    try {
      final publish = publishSource;
      if (publish != null) {
        await publish(
          _roomId,
          event,
          payload,
        ).timeout(const Duration(seconds: 20));
        return true;
      }
      if (client == null)
        return !kReleaseMode && SupabaseConfig.env.label != 'production';
      if (_roomId == 0) return false;
      await client
          .rpc(
            'broadcast_live_scripture',
            params: {
              'p_room_id': _roomId,
              'p_event': event,
              'p_payload': payload,
            },
          )
          .timeout(const Duration(seconds: 20));
      return true;
    } catch (error) {
      debugPrint('[scripture_broadcast] publishing failed: $error');
      return false;
    }
  }

  void _dispose() {
    _generation++;
    _channel?.unsubscribe();
    _channel = null;
    _subscribedToRoom = false;
    _roomId = 0;
    _lease = null;
    state = null;
  }

  void unsubscribe({int? expectedRoomId, Object? expectedLease}) {
    if (!ref.mounted ||
        (expectedRoomId != null && expectedRoomId != _roomId) ||
        (expectedLease != null && !identical(expectedLease, _lease)))
      return;
    _dispose();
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
