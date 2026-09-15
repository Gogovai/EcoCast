import '../home/home_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Temporary mock data for the Live screen.
//
// Reuses the React design language from `src/App.tsx` `LiveRoomScreen`
// (dark gradient room, coral waveform, listener counts, reactions) and the
// shared creator avatars. No audio or APIs are connected yet — these
// constants are replaced by real repositories when streaming lands.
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
  });

  final int id;
  final String title;
  final Creator host;
  final String category;

  /// Formatted listener count, e.g. `'1,247'`.
  final String listeners;

  final String pinnedMessage;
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
//
// Simulated until streaming lands — the mock `LiveRepository` streams these
// snapshots so the UI only ever talks to the repository interface.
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

  /// Current listener count.
  final int listeners;

  /// Highest listener count seen so far.
  final int peakListeners;

  /// Everyone currently connected (listeners + speakers).
  final int online;

  /// When the room went live (drives the duration timer).
  final DateTime startedAt;

  final NetworkQuality network;

  /// Whether the host microphone is active.
  final bool hostSpeaking;

  /// Stage: host first, then guests.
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

  /// Resolved sender display name (public `profiles` lookup).
  final String name;

  /// Resolved sender avatar (photo id or URL).
  final String avatar;

  final String text;

  /// Message kind (`'chat'`, …).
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

  /// The listener who reacted (the sender's own echoes are filtered out
  /// client-side so reactions never double-render).
  final String userId;

  /// Reaction kind (`'heart'`, …).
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
/// the first telemetry snapshot is in flight and by the mock sim as its seed.
LiveRoomStats fallbackRoomStats(LiveRoom room) {
  final base = parseListeners(room.listeners);
  final host = room.host;
  final guests = <LiveSpeaker>[];
  for (var i = 1; i <= 2; i++) {
    final c = mockCreators[(room.id + i) % mockCreators.length];
    if (c.id != host.id) {
      guests.add(LiveSpeaker(
        id: 'guest-$i',
        name: c.name,
        avatar: c.avatar,
        isHost: false,
        speaking: false,
      ));
    }
  }
  return LiveRoomStats(
    listeners: base,
    peakListeners: base + 86,
    online: base + 3,
    startedAt: DateTime.now().subtract(
      Duration(minutes: 12 + (room.id * 7) % 26),
    ),
    network: NetworkQuality.excellent,
    hostSpeaking: true,
    speakers: [
      LiveSpeaker(
        id: 'host',
        name: host.name,
        avatar: host.avatar,
        isHost: true,
        speaking: true,
      ),
      ...guests,
    ],
  );
}

/// Overlapping listener avatar ids (React live-room listeners row).
const List<String> listenerAvatars = [
  '1494790108377-be9c29b29330',
  '1507003211169-0a1dd7228f2d',
  '1500648767791-00dcc994a43e',
  '1472099645785-5658abf4ff4e',
  '1619895862022-09114b41f16f',
];

/// Mock live rooms — hosts reuse `mockCreators` from the Home data
/// (non-`const`: constant expressions cannot index another library's list).
final List<LiveRoom> mockLiveRooms = [
  LiveRoom(
    id: 1,
    title: 'Tech Founders Live',
    host: mockCreators[2], // Priya Nair
    category: 'Business',
    listeners: '1,247',
    pinnedMessage: r'"How I went from $0 to $10M ARR in 18 months — sharing every step live tonight!"',
  ),
  LiveRoom(
    id: 2,
    title: 'AI in 2026: Live Q&A',
    host: mockCreators[0], // Sarah Chen
    category: 'Technology',
    listeners: '892',
    pinnedMessage: '"Ask me anything about the models shipping this year."',
  ),
  LiveRoom(
    id: 3,
    title: 'Mindful Mornings Live',
    host: mockCreators[1], // James Wilson
    category: 'Health',
    listeners: '1,051',
    pinnedMessage: '"Tonight: breathwork + journaling for deep focus."',
  ),
  LiveRoom(
    id: 4,
    title: 'Comedy After Dark',
    host: mockCreators[4], // Kenji Tanaka
    category: 'Comedy',
    listeners: '2,384',
    pinnedMessage: '"Open mic night — drop a joke in the chat!"',
  ),
  LiveRoom(
    id: 5,
    title: 'Deep Space Live',
    host: mockCreators[3], // Marcus Reed
    category: 'Science',
    listeners: '764',
    pinnedMessage: '"Live telescope tour of the Orion Nebula"',
  ),
  LiveRoom(
    id: 6,
    title: 'Finance Hour',
    host: mockCreators[2], // Priya Nair
    category: 'Finance',
    listeners: '1,320',
    pinnedMessage: '"Markets this week — and where the smart money goes."',
  ),
];
