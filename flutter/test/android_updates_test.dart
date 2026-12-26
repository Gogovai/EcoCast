import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/core/services/android_updates.dart';

void main() {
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
