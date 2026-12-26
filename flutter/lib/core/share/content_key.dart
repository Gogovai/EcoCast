import 'dart:convert';

/// Public, opaque aliases of existing UUIDs. Never use these as authorization.
/// Only immutable ID pairs are cached. Access is checked on every open.
class ContentKey {
  static const tables = {
    'playlist': 'playlists',
    'podcast': 'podcasts',
    'episode': 'episodes',
    'live-room': 'live_audio_rooms',
  };
  static final _known = <(String, int), String>{};
  static final _uuid = RegExp(
    r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$',
  );
  static final _alias = RegExp(r'^s_[A-Za-z0-9_-]{22}$');

  static String fromUuid(String uuid) {
    if (!_uuid.hasMatch(uuid))
      throw const FormatException('Invalid content ID');
    final hex = uuid.replaceAll('-', '');
    final bytes = [
      for (int i = 0; i < 32; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ];
    return 's_${base64Url.encode(bytes).substring(0, 22)}';
  }

  static String idColumn(String kind) => kind == 'playlist' ? 'id' : 'Id';

  static bool needsLookup(String kind, String id) {
    final n = int.tryParse(id);
    return n != null &&
        tables.containsKey(kind) &&
        !_known.containsKey((kind, n));
  }

  static int? remember(String kind, Object? publicId, Object? uuid) {
    final id = (publicId as num?)?.toInt();
    if (id != null &&
        uuid is String &&
        _uuid.hasMatch(uuid) &&
        tables.containsKey(kind)) {
      _known[(kind, id)] = fromUuid(uuid);
      if (_known.length > 4096) _known.remove(_known.keys.first);
    }
    return id;
  }

  static String forId(String kind, String id) {
    final n = int.tryParse(id);
    if (kind == 'profile' && _uuid.hasMatch(id)) return fromUuid(id);
    if (n == null || !tables.containsKey(kind)) return id;
    return _known[(kind, n)] ??
        (throw StateError('Missing public content key'));
  }

  static String profileHandle(String value) {
    final uuid = uuidFor(value);
    return uuid == null ? value : '~$uuid';
  }

  static String? uuidFor(String key) {
    if (!_alias.hasMatch(key)) return null;
    try {
      final bytes = base64Url.decode('${key.substring(2)}==');
      if (base64Url.encode(bytes).substring(0, 22) != key.substring(2))
        return null;
      final h = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
      return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
    } on FormatException {
      return null;
    }
  }
}
