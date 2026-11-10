import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Screen ownership and ordered presence writes for the same live room.
/// A late join/leave from a replaced route must never remove its successor.
class LiveRoomSessions {
  final Map<int, Object> _owners = {};
  final Map<int, Future<void>> _membershipWrites = {};
  final Map<Object, int> _leaseOrder = {};
  int _nextLeaseOrder = 0;

  /// Register before asynchronous room lookup so a late older route cannot
  /// reclaim a room already opened by its replacement.
  void register(Object lease) =>
      _leaseOrder.putIfAbsent(lease, () => ++_nextLeaseOrder);

  bool claim(int roomId, Object lease) {
    register(lease);
    final owner = _owners[roomId];
    if (owner != null && (_leaseOrder[owner] ?? 0) > _leaseOrder[lease]!) {
      return false;
    }
    _owners[roomId] = lease;
    return true;
  }

  bool owns(int roomId, Object lease) => identical(_owners[roomId], lease);

  void release(int roomId, Object lease) {
    if (owns(roomId, lease)) _owners.remove(roomId);
    _leaseOrder.remove(lease);
  }

  Future<void> writeMembership(
    int roomId,
    Object lease,
    Future<void> Function() operation,
  ) {
    final previous = _membershipWrites[roomId] ?? Future<void>.value();
    late final Future<void> next;
    next = previous
        .catchError((Object _) {})
        .then((_) async {
          if (owns(roomId, lease)) await operation();
        })
        .whenComplete(() {
          if (identical(_membershipWrites[roomId], next)) {
            _membershipWrites.remove(roomId);
          }
        });
    _membershipWrites[roomId] = next;
    return next;
  }
}

final liveRoomSessionsProvider = Provider((ref) => LiveRoomSessions());
