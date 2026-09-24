// Throwaway probe: round-trip the app's exact `scripture_shared` broadcast
// through Supabase Realtime using the same client library the app uses.
// Read-only wrt the database (realtime broadcast only).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase/supabase.dart';

Future<void> main() async {
  final sh = File('build.sh').readAsStringSync();
  final anon = RegExp(r'--dart-define=SUPABASE_ANON_KEY=([^\s]+)').firstMatch(sh)!.group(1)!;
  final url = RegExp(r'--dart-define=SUPABASE_URL=([^\s]+)').firstMatch(sh)!.group(1)!;
  final room = 'rt-probe-${DateTime.now().millisecondsSinceEpoch}';

  final a = SupabaseClient(url, anon); // listener
  final b = SupabaseClient(url, anon); // host (sender)

  final chA = a.channel('scripture:$room');
  chA
      .onBroadcast(event: 'scripture_shared', callback: (payload) {
        print('[A] scripture_shared received:');
        print('  runtimeType=${payload.runtimeType}');
        print('  keys=${payload.keys}');
        final p = payload['passage'];
        print('  passage runtimeType=${p.runtimeType}');
        if (p is Map) {
          print('  passage.passage=${p['passage']}');
          print('  passage.fullText len=${(p['fullText'] ?? '').toString().length}');
          print('  passage.verses runtimeType=${p['verses'].runtimeType}');
          final v = p['verses'];
          if (v is List) {
            print('  verses.length=${v.length}');
            for (final x in v.take(3)) {
              if (x is Map) {
                print('    verse keys=${x.keys} textLen=${(x['text'] ?? '').toString().length}');
              } else {
                print('    verse runtimeType=${x.runtimeType} value=$x');
              }
            }
          }
          final ref = payload['reference'];
          print('  reference runtimeType=${ref.runtimeType} value=$ref');
        } else {
          print('  raw payload=${jsonEncode(payload)}');
        }
      })
      .onBroadcast(event: 'scripture_clear', callback: (payload) {
        print('[A] scripture_clear received: $payload');
      });

  final statusA = await chA.subscribe((ev, _) => print('[A] channel event: $ev'));
  print('[A] subscribe status: $status');
  await Future.delayed(const Duration(seconds: 2));

  final chB = b.channel('scripture:$room');
  await chB.subscribe((ev, _) => print('[B] channel event: $ev'));

  // Exactly what ScriptureBroadcastNotifier.broadcast sends:
  final payload = {
    'passage': {
      'book': 43,
      'bookName': 'John',
      'chapter': 3,
      'verses': [
        {'verse': 16, 'text': 'For God so loved the world, that he gave his only begotten Son.'},
        {'verse': 17, 'text': 'For God sent not his Son into the world to condemn the world.'},
      ],
      'passage': 'John 3:16-17',
      'fullText': 'For God so loved the world... (KJV)',
    },
    'reference': 'John 3:16-17',
    'hostName': 'probe-host',
    'hostAvatar': 'https://example.com/a.png',
    'isHost': true,
    'ts': DateTime.now().millisecondsSinceEpoch,
  };

  final sent = await chB.sendBroadcastMessage(event: 'scripture_shared', payload: payload);
  print('[B] sendBroadcastMessage (own echo) => $sent');
  await Future.delayed(const Duration(seconds: 3));

  // Now clear, exactly as the host's close button does:
  final sentClear = await chB.sendBroadcastMessage(event: 'scripture_clear', payload: {'reason': 'probe'});
  print('[B] send scripture_clear => $sentClear');
  await Future.delayed(const Duration(seconds: 2));

  await chA.unsubscribe();
  await chB.unsubscribe();
  await a.dispose();
  await b.dispose();
  exit(0);
}
