const livePresenceTtl = Duration(seconds: 90);

Set<String> activePresenceUserIds(
  Iterable<Map<String, dynamic>> rows, {
  DateTime? now,
  Duration ttl = livePresenceTtl,
}) {
  final cutoff = (now ?? DateTime.now().toUtc()).toUtc().subtract(ttl);
  return {
    for (final row in rows)
      if (row['Status'] == 'online' &&
          row['UserId'] is String &&
          _isRecent(row['LastSeen'], cutoff))
        row['UserId'] as String,
  };
}

Set<String> connectedListenerIds({
  required Iterable<Map<String, dynamic>> presence,
  required Iterable<Map<String, dynamic>> members,
  required String? hostId,
  DateTime? now,
  Duration ttl = livePresenceTtl,
}) {
  final listeners = {
    for (final row in presence)
      if (row['Role'] == 'listener' && row['UserId'] is String)
        row['UserId'] as String,
  };
  final stage = {
    for (final row in members)
      if (row['LeftAt'] == null &&
          const {'host', 'co_host', 'speaker'}.contains(row['Role']) &&
          row['UserId'] is String)
        row['UserId'] as String,
  };
  final active = activePresenceUserIds(presence, now: now, ttl: ttl);
  active.removeWhere((id) => id == hostId || stage.contains(id));
  return active.intersection(listeners);
}

bool _isRecent(Object? lastSeen, DateTime cutoff) {
  if (lastSeen is! String) return false;
  final timestamp = DateTime.tryParse(lastSeen)?.toUtc();
  return timestamp != null && !timestamp.isBefore(cutoff);
}
