import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

// Kept in sync with the Android package by the release regression test.
const installedBuild = 7;
const _host = 'ecocast.vercel.app';
final _checks = AndroidUpdateGate();

class AndroidUpdateGate {
  bool _busy = false;
  DateTime? _prompted;

  bool start(DateTime now) {
    final last = _prompted;
    if (_busy ||
        (last != null && now.difference(last) < const Duration(hours: 12))) {
      return false;
    }
    _busy = true;
    return true;
  }

  void finish({DateTime? prompted}) {
    _busy = false;
    _prompted = prompted;
  }
}

bool offersAndroidUpdate(Object? data, int installed) {
  if (data is! Map || data['package'] != 'com.ecocast.ecocast') return false;
  final build = data['build'];
  return build is int && build > installed;
}

/// Never block startup, follow a remote install URL, or interrupt a live room.
Future<void> checkAndroidUpdate(BuildContext context) async {
  if (kIsWeb ||
      defaultTargetPlatform != TargetPlatform.android ||
      ModalRoute.of(context)?.isCurrent != true ||
      !_checks.start(DateTime.now())) {
    return;
  }
  DateTime? prompted;
  final client = http.Client();
  try {
    final metadata = await client
        .get(
          Uri.https(_host, '/android-release.json'),
          headers: {'Cache-Control': 'no-cache'},
        )
        .timeout(const Duration(seconds: 6));
    if (metadata.statusCode != 200 ||
        metadata.bodyBytes.length > 2048 ||
        !offersAndroidUpdate(jsonDecode(metadata.body), installedBuild))
      return;
    final apk = Uri.https(_host, '/downloads/EcoCast.apk');
    final response = await client
        .send(http.Request('HEAD', apk)..followRedirects = false)
        .timeout(const Duration(seconds: 6));
    if (response.statusCode != 200 ||
        (response.contentLength ?? 0) < 1000000 ||
        response.headers['content-type']?.startsWith(
              'application/vnd.android.package-archive',
            ) !=
            true)
      return;
    if (!context.mounted ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    final download = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Update EcoCast'),
        content: const Text(
          'A newer version is ready. Download it to update this app on your phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Download update'),
          ),
        ],
      ),
    );
    if (download == true) {
      bool opened = false;
      try {
        opened = await launchUrl(apk, mode: LaunchMode.externalApplication);
      } catch (_) {
        // Some Android devices have no default browser.
      }
      if (!opened) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text(
                'Could not open the download. Check your browser and try again.',
              ),
            ),
          );
        }
        return;
      }
    }
    prompted = DateTime.now();
  } catch (_) {
    // Offline launches and older website releases must still open normally.
  } finally {
    _checks.finish(prompted: prompted);
    client.close();
  }
}
