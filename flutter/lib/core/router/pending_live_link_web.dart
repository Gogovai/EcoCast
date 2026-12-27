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
