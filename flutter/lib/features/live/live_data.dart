import '../home/home_data.dart';

// Live-room data models. Production room data comes from Supabase.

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
  final String listeners;
  final String pinnedMessage;
  final String? coverUrl;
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

enum NetworkQuality { excellent, good, fair, poor }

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
  final int giftCount;

  LiveSpeaker copyWith({bool? speaking, int? giftCount}) => LiveSpeaker(
        id: id,
        name: name,
        avatar: avatar,
        isHost: isHost,
        speaking: speaking ?? this.speaking,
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

  final String id;
  final String userId;
  final String name;
  final String avatar;
  final String text;
  final String type;
  final DateTime createdAt;
}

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

int parseListeners(String value) => int.tryParse(value.replaceAll(',', '')) ?? 0;
