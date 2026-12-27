import 'dart:async';

/// Supabase can send only the primary key in oldRecord. Compare consecutive
/// new records instead, ignoring heartbeats, reactions and other counters.
class RoomChanges {
  final Map<Object, List<Object?>> _last = {};
  final List<String> fields;
  RoomChanges(this.fields);

  bool changed(Map<String, dynamic> row) {
    final id = row['Id'];
    if (id == null) return true;
    final values = [for (final field in fields) row[field]];
    final previous = _last[id];
    if (_last.length >= 256 && previous == null) _last.clear();
    _last[id] = values;
    if (previous == null) return true;
    for (var i = 0; i < values.length; i++) {
      if (values[i] != previous[i]) return true;
    }
    return false;
  }

  RoomChanges.catalog()
    : this(const [
        'Status',
        'Title',
        'Description',
        'Category',
        'CoverImageUrl',
        'IsLocked',
        'Language',
        'FollowersOnly',
        'is_explicit',
        'age_rating',
      ]);
}

/// One in-flight read and at most one trailing refresh per burst.
class RoomRefresh {
  final Future<void> Function() read;
  RoomRefresh(this.read);
  Timer? _timer;
  bool _busy = false, _dirty = false, _closed = false;

  void schedule() {
    if (_closed) return;
    _dirty = true;
    if (_busy || _timer != null) return;
    _timer = Timer(const Duration(milliseconds: 500), run);
  }

  Future<void> run() async {
    if (_closed) return;
    if (_busy) {
      _dirty = true;
      return;
    }
    _timer?.cancel();
    _timer = null;
    _busy = true;
    _dirty = false;
    try {
      await read();
    } finally {
      _busy = false;
      if (_dirty) schedule();
    }
  }

  void dispose() {
    _closed = true;
    _timer?.cancel();
  }
}
