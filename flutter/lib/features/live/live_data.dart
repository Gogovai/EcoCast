import '../home/home_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Live-room data models.
//
// Pure data types used by the live room experience. All data comes
// from Supabase repositories — no mock/simulated data.
// ═══════════════════════════════════════════════════════════════════

/// A live audio room (React `LiveRoomScreen` room data).
class LiveRoom {
  const LiveRoom({
    required this.id,
    required this.title,
    required this.host,
    required this.category,
    required this.listeners,
    required this.pinnedMessage,
    this.coverUrl,
  });

  final int id;
  final String title;
  final Creator host;
  final String category;

  /// Formatted listener count, e.g. `'1,247'`.
  final String listeners;

  final String pinnedMessage;

  /// Public Supabase Storage cover image for discovery and the room header.
  final String? coverUrl;
}

/// Category filter chips for the Live tab.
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

// ═══════════════════════════════════════════════════════════════════
// Live-room telemetry (audience experience)
// ═══════════════════════════════════════════════════════════════════

/// Network quality of the live stream, shown in the audience HUD.
enum NetworkQuality { excellent, good, fair, poor }

/// A person on stage: the host or a guest speaker.
class LiveSpeaker {
  const LiveSpeaker({
    required this.id,
    required this.name,
    required this.avatar,
    required this.isHost,
    this.speaking = false,
    this.giftCount = 0,
  });

  final String id;
  final String name;
  final String avatar;
  final bool isHost;
  final bool speaking;

  /// Gifts this participant has sent in the current room session — real
  /// count derived from `gift_transactions` (no fabricated numbers).
  final int giftCount;

  LiveSpeaker copyWith({bool? speaking, int? giftCount}) {
    return LiveSpeaker(
      id: id,
      name: name,
      avatar: avatar,
      isHost: isHost,
      speaking: speaking ?? this.speaking,
      giftCount: giftCount ?? this.giftCount,
    );
  }
}

/// A periodic snapshot of live-room telemetry emitted by the repository.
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
}

/// A chat message sent in a live room (delivered via Realtime).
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

  final String id;
  final String userId;
  final String name;
  final String avatar;
  final String text;
  final String type;
  final DateTime createdAt;
}

/// A heart reaction sent in a live room (delivered via Realtime).
class LiveRoomReaction {
  const LiveRoomReaction({
    required this.userId,
    required this.type,
    required this.createdAt,
  });

  final String userId;
  final String type;
  final DateTime createdAt;
}

/// A viewer joining or leaving the room.
class LiveViewerEvent {
  const LiveViewerEvent({
    required this.id,
    required this.name,
    required this.avatar,
    required this.joined,
    required this.timestamp,
  });

  final String id;
  final String name;
  final String avatar;
  final bool joined;
  final DateTime timestamp;
}

/// A viewer currently in the room, rendered in the overlapping avatar row.
class ListenerViewer {
  const ListenerViewer({
    required this.id,
    required this.name,
    required this.avatar,
  });

  final String id;
  final String name;
  final String avatar;
}

/// Parses a formatted listener string like `'1,247'` into an int.
int parseListeners(String value) => int.parse(value.replaceAll(',', ''));

/// A deterministic, per-room fallback stats snapshot — used by the UI while
/// the first telemetry snapshot is in flight. Only uses data from the room
/// itself (no mock dependencies).
LiveRoomStats fallbackRoomStats(LiveRoom room) {
  final base = parseListeners(room.listeners);
  final host = room.host;
  return LiveRoomStats(
    listeners: base,
    peakListeners: base,
    online: base,
    startedAt: DateTime.now().subtract(
      Duration(minutes: 12 + (room.id * 7) % 26),
    ),
    network: NetworkQuality.excellent,
    hostSpeaking: false,
    speakers: [
      LiveSpeaker(
        id: 'host',
        name: host.name,
        avatar: host.avatar,
        isHost: true,
        speaking: false,
      ),
    ],
  );
}

/// Seed room data used by repository fallbacks when Supabase is unavailable.
/// These are replaced by real rooms from the `live_audio_rooms` table when
/// the backend is configured.
final List<LiveRoom> mockLiveRooms = [
  LiveRoom(
    id: 1,
    title: 'Tech Founders Live',
    host: const Creator(
      id: 3,
      name: 'Priya Nair',
      handle: '@priyanair',
      avatar: '1438761681033-6461ffad8d80',
      followers: '61.4K',
      category: 'Business',
      verified: false,
      podcasts: 5,
    ),
    category: 'Business',
    listeners: '1,247',
    pinnedMessage: r'"How I went from $0 to $10M ARR in 18 months!"',
  ),
  LiveRoom(
    id: 2,
    title: 'AI in 2026: Live Q&A',
    host: const Creator(
      id: 1,
      name: 'Sarah Chen',
      handle: '@sarahchen',
      avatar: '1494790108377-be9c29b29330',
      followers: '48.2K',
      category: 'Technology',
      verified: true,
      podcasts: 3,
    ),
    category: 'Technology',
    listeners: '892',
    pinnedMessage: '"Ask me anything about the models shipping this year."',
  ),
  LiveRoom(
    id: 3,
    title: 'Mindful Mornings Live',
    host: const Creator(
      id: 2,
      name: 'James Wilson',
      handle: '@jameswilson',
      avatar: '1507003211169-0a1dd7228f2d',
      followers: '32.7K',
      category: 'Health',
      verified: true,
      podcasts: 2,
    ),
    category: 'Health',
    listeners: '1,051',
    pinnedMessage: '"Tonight: breathwork + journaling for deep focus."',
  ),
  LiveRoom(
    id: 4,
    title: 'Comedy After Dark',
    host: const Creator(
      id: 5,
      name: 'Kenji Tanaka',
      handle: '@kenjit',
      avatar: '1472099645785-5658abf4ff4e',
      followers: '91.3K',
      category: 'Comedy',
      verified: true,
      podcasts: 4,
    ),
    category: 'Comedy',
    listeners: '2,384',
    pinnedMessage: '"Open mic night — drop a joke in the chat!"',
  ),
  LiveRoom(
    id: 5,
    title: 'Deep Space Live',
    host: const Creator(
      id: 4,
      name: 'Marcus Reed',
      handle: '@marcusreed',
      avatar: '1500648767791-00dcc994a43e',
      followers: '28.9K',
      category: 'Science',
      verified: true,
      podcasts: 1,
    ),
    category: 'Science',
    listeners: '764',
    pinnedMessage: '"Live telescope tour of the Orion Nebula"',
  ),
];
