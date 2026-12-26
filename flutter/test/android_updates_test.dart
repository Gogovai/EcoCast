import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/core/services/android_updates.dart';

void main() {
  test('retry after an offline launch and avoid overlapping checks', () {
    final gate = AndroidUpdateGate();
    final now = DateTime.utc(2026);
    expect(gate.start(now), isTrue);
    expect(gate.start(now), isFalse);
    gate.finish();
    expect(gate.start(now), isTrue);
    gate.finish(prompted: now);
    expect(gate.start(now.add(const Duration(minutes: 1))), isFalse);
    expect(gate.start(now.add(const Duration(hours: 12))), isTrue);
  });

  test('installer can open outside the app and release data stays fresh', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, isNot(contains('android:pathPrefix="/downloads')));
    for (final path in ['vercel.json', '../vercel.json']) {
      if (!File(path).existsSync() && path.startsWith('../')) continue;
      final rules =
          jsonDecode(File(path).readAsStringSync())['headers'] as List;
      final marker = rules.singleWhere(
        (rule) => rule['source'] == '/android-release.json',
      );
      expect(marker['headers'].toString(), contains('no-store'));
      final apk = rules.singleWhere(
        (rule) => rule['source'] == '/downloads/EcoCast.apk',
      );
      expect(
        apk['headers'].toString(),
        contains('application/vnd.android.package-archive'),
      );
    }
  });

  test('only a newer EcoCast release should offer a download', () {
    final release = jsonDecode(
      File('web/android-release.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(release['build'], installedBuild);
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains("version: ${release['version']}+$installedBuild"),
    );
    expect(offersAndroidUpdate(release, installedBuild - 1), true);
    expect(offersAndroidUpdate(release, installedBuild), false);
    expect(offersAndroidUpdate(release, installedBuild + 1), false);
    expect(offersAndroidUpdate({...release, 'package': 'other.app'}, 0), false);
    expect(offersAndroidUpdate({'build': 'bad'}, 0), false);
  });
}
