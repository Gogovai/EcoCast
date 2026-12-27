import 'dart:js_interop';

import 'package:web/web.dart' as web;

const _key = 'ecocast.pendingLiveRoom';
final _roomPath = RegExp(
  r'^/(?:(?:live-room|episode|podcast|playlist)/(?:[1-9][0-9]{0,14}|s_[A-Za-z0-9_-]{22})(?:[?]t=[0-9]{1,9})?|profile/s_[A-Za-z0-9_-]{22})$',
);

void remember(String path) {
  try {
    final storage = web.window.sessionStorage;
    if (_roomPath.hasMatch(path)) {
      storage.setItem(_key, '${DateTime.now().millisecondsSinceEpoch}|$path');
    } else {
      storage.removeItem(_key);
    }
  } catch (_) {
    // Private browsing may disable storage. In-memory routing still works.
  }
}

String? take() {
  try {
    final storage = web.window.sessionStorage;
    final value = storage.getItem(_key);
    storage.removeItem(_key);
    final parts = value?.split('|');
    if (parts == null || parts.length != 2 || !_roomPath.hasMatch(parts[1])) {
      return null;
    }
    final savedAt = int.tryParse(parts[0]);
    if (savedAt == null) return null;
    final age = DateTime.now().millisecondsSinceEpoch - savedAt;
    return age >= 0 && age <= const Duration(minutes: 30).inMilliseconds
        ? parts[1]
        : null;
  } catch (_) {
    return null;
  }
}

int? _reloadId;
bool consumeReload(int id) {
  final matches = _reloadId == id;
  _reloadId = null;
  return matches;
}

const _activeKey = 'ecocast.activeLiveRoom';

void enterRoom(int id, String user) {
  try {
    if (id > 0 && user.isNotEmpty) {
      web.window.sessionStorage.setItem(_activeKey, '$user|$id');
    }
  } catch (_) {}
}

void leaveRoom(int id) {
  try {
    final storage = web.window.sessionStorage;
    if (storage.getItem(_activeKey)?.endsWith('|$id') == true) {
      storage.removeItem(_activeKey);
    }
  } catch (_) {}
}

// A push with route extras can leave the browser address on Discover.
// Only resume a real reload in this tab for the same signed-in account.
String? takeReload(String? user, {bool Function()? wasReload}) {
  _reloadId = null;
  try {
    final storage = web.window.sessionStorage;
    final saved = storage.getItem(_activeKey);
    storage.removeItem(_activeKey);
    if (user == null || saved == null) return null;
    final parts = saved.split('|');
    if (parts.length != 2 ||
        parts.first != user ||
        !RegExp(r'^[1-9][0-9]{0,14}$').hasMatch(parts.last))
      return null;
    if (!(wasReload ?? _wasReload)()) return null;
    _reloadId = int.parse(parts.last);
    return '/live-room/${parts.last}';
  } catch (_) {
    return null;
  }
}

bool _wasReload() {
  final entries = web.window.performance.getEntriesByType('navigation').toDart;
  return entries.isNotEmpty &&
      (entries.first as web.PerformanceNavigationTiming).type == 'reload';
}
