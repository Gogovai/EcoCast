// Live-room data models. Production room data comes from Supabase.

import '../home/home_data.dart';

class LiveRoom {
  const LiveRoom({
    required this.id,
    required this.title,
    required this.host,
    required this.category,
    required this.listeners,
    required this.pinnedMessage,
    this.coverUrl,
    this.description = '',
    this.startedAt,
  });
  final int id;
  final String title;
  final Creator host;
  final String category;
  final String listeners;
  final String pinnedMessage;
  final String? coverUrl;

  /// Room summary supplied by the creator during Go Live setup.
  final String description;
  final DateTime? startedAt;

  LiveRoom copyWith({
    String? title,
    String? category,
    String? coverUrl,
    String? description,
    String? hostAvatar,
    String? hostUserId,
  }) => LiveRoom(
    id: id,
    title: title ?? this.title,
    host:
        (hostAvatar == null || hostAvatar == host.avatar) &&
            (hostUserId == null || hostUserId == host.userId)
        ? host
        : Creator(
            id: host.id,
            userId: hostUserId ?? host.userId,
            name: host.name,
            handle: host.handle,
            avatar: hostAvatar ?? host.avatar,
            followers: host.followers,
            category: host.category,
            verified: host.verified,
            podcasts: host.podcasts,
          ),
    category: category ?? this.category,
    listeners: listeners,
    pinnedMessage: pinnedMessage,
    coverUrl: coverUrl ?? this.coverUrl,
    description: description ?? this.description,
    startedAt: startedAt,
  );
}

const List<String> liveCategories = [
  'All',
  'Technology',
  'Business',
  'Music',
  'Comedy',
  'Gaming',
  'Health',
  'Science',
  'Finance',
  'News',
  'Education',
  'Sports',
];

enum NetworkQuality { unknown, excellent, good, fair, poor }

/// Returns participant IDs with a recent online presence heartbeat.
Set<String> freshLivePresenceIds(
  List<Map<String, dynamic>> rows, {
  DateTime? now,
  Duration maxAge = const Duration(seconds: 120),
}) {
  final cutoff = (now ?? DateTime.now().toUtc()).toUtc().subtract(maxAge);
  final ids = <String>{};
  for (final row in rows) {
    if (row['Status'] != 'online') continue;
    final id = row['UserId'];
    if (id is! String || id.isEmpty) continue;
    final raw = row['LastSeen'];
    final lastSeen = raw is DateTime
        ? raw.toUtc()
        : DateTime.tryParse(raw?.toString() ?? '')?.toUtc();
    if (lastSeen != null && !lastSeen.isBefore(cutoff)) ids.add(id);
  }
  return ids;
}

class LiveSpeaker {
  const LiveSpeaker({
    required this.id,
    required this.name,
    required this.avatar,
    required this.isHost,
    this.speaking = false,
    this.isMuted = false,
    this.isForceMuted = false,
    this.giftCount = 0,
  });

  final String id;
  final String name;
  final String avatar;
  final bool isHost;
  final bool speaking;
  final bool isMuted;
  final bool isForceMuted;
  final int giftCount;

  LiveSpeaker copyWith({
    bool? speaking,
    bool? isMuted,
    bool? isForceMuted,
    int? giftCount,
  }) => LiveSpeaker(
    id: id,
    name: name,
    avatar: avatar,
    isHost: isHost,
    speaking: speaking ?? this.speaking,
    isMuted: isMuted ?? this.isMuted,
    isForceMuted: isForceMuted ?? this.isForceMuted,
    giftCount: giftCount ?? this.giftCount,
  );
}

class LiveRoomStats {
  const LiveRoomStats({
    required this.listeners,
    required this.peakListeners,
    required this.online,
    required this.startedAt,
    required this.network,
    required this.hostSpeaking,
    required this.speakers,
  });
  final int listeners;
  final int peakListeners;
  final int online;
  final DateTime startedAt;
  final NetworkQuality network;
  final bool hostSpeaking;
  final List<LiveSpeaker> speakers;

  LiveRoomStats copyWith({NetworkQuality? network}) => LiveRoomStats(
    listeners: listeners,
    peakListeners: peakListeners,
    online: online,
    startedAt: startedAt,
    network: network ?? this.network,
    hostSpeaking: hostSpeaking,
    speakers: speakers,
  );
}

class LiveRoomMessage {
  const LiveRoomMessage({
    required this.id,
    required this.userId,
    required this.name,
    required this.avatar,
    required this.text,
    required this.type,
    required this.createdAt,
  });
  final String id, userId, name, avatar, text, type;
  final DateTime createdAt;
}

class LiveRoomReaction {
  const LiveRoomReaction({
    required this.userId,
    required this.type,
    required this.createdAt,
  });
  final String userId, type;
  final DateTime createdAt;
}

class LiveViewerEvent {
  const LiveViewerEvent({
    required this.id,
    required this.name,
    required this.avatar,
    required this.joined,
    required this.timestamp,
  });
  final String id, name, avatar;
  final bool joined;
  final DateTime timestamp;
}

class ListenerViewer {
  const ListenerViewer({
    required this.id,
    required this.name,
    required this.avatar,
  });
  final String id, name, avatar;
}

int parseListeners(String value) =>
    int.tryParse(value.replaceAll(',', '')) ?? 0;
